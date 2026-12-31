#include <winsock2.h>
#include <windows.h>
#include <iphlpapi.h>
#include <ws2tcpip.h>
#include <commctrl.h>
#include <imm.h>
namespace { LRESULT CALLBACK MainResizeViewProc(HWND, UINT, WPARAM, LPARAM, UINT_PTR, DWORD_PTR); }
#include "../../packages/flutter_inappwebview_windows/windows/utils/window_resize.h"
#include "../../packages/flutter_inappwebview_windows/windows/utils/resize_trace.h"
#include "flutter_window.h"
#include "edition_identity.h"
#include "browser_graphics_device.h"

#include <algorithm>
#include <chrono>
#include <cmath>
#include <optional>
#include <mutex>
#include <thread>
#include <unordered_map>
#include <vector>
#include <shellapi.h>
#include <functional>
#include <ole2.h>
#include <shobjidl.h>
#include <dwmapi.h>
#include <uxtheme.h>
#include <windowsx.h>

#include <flutter/standard_method_codec.h>
#include <flutter/standard_message_codec.h>
#include <flutter/method_result_functions.h>
#include "../browser_runtime/browser_activation.h"
#include "resource.h"
#include "utils.h"

namespace {
constexpr UINT kTrayMessage = WM_APP + 42;
using ecjtu::browser::kBrowserActivationReply;
struct BrowserActivationReply {
  std::shared_ptr<flutter::MethodResult<flutter::EncodableValue>> result;
  flutter::EncodableValue value;
};
std::mutex browser_activation_mutex;
std::unordered_map<HWND, std::vector<BrowserActivationReply>> browser_activation_replies;
constexpr UINT_PTR kCloseTimeoutTimer = 1;
constexpr UINT_PTR kPaneAnimationFallbackTimer = 2;
constexpr double kPaneSlideMilliseconds = 180.0;

ULONGLONG PaneAnimationTime() {
  return std::chrono::duration_cast<std::chrono::milliseconds>(
      std::chrono::steady_clock::now().time_since_epoch()).count();
}

bool CanFadeBrowser(HWND window) {
  BOOL animate = FALSE;
  BOOL composed = FALSE;
  if (!IsWindowVisible(window) || IsIconic(window) ||
      !SystemParametersInfoW(SPI_GETCLIENTAREAANIMATION, 0, &animate, 0) ||
      !animate || FAILED(DwmIsCompositionEnabled(&composed)) || !composed ||
      (GetClassLongPtrW(window, GCL_STYLE) & (CS_OWNDC | CS_CLASSDC)))
    return false;
  const auto style = GetWindowLongPtrW(window, GWL_EXSTYLE);
  if (!(style & WS_EX_LAYERED))
    SetWindowLongPtrW(window, GWL_EXSTYLE, style | WS_EX_LAYERED);
  return SetLayeredWindowAttributes(window, 0, 255, LWA_ALPHA) != FALSE;
}

double PaneSlideProgress(double linear) {
  return 1.0 - std::pow(1.0 - linear, 3.0);
}
constexpr UINT_PTR kNativeBrowserResizeTimer = 3;
constexpr UINT_PTR kWebPaneResizeTimer = 4;
constexpr UINT_PTR kBrowserPaneHealthTimer = 7;
constexpr UINT kAttachNativeBrowser = WM_APP + 60;
constexpr UINT kDetachNativeBrowser = WM_APP + 61;
constexpr UINT kResizeNativeBrowser = WM_APP + 62;
constexpr UINT kResizeNativeBrowserEnd = WM_APP + 63;
constexpr UINT kMoveNativeSplitter = WM_APP + 64;
constexpr UINT kEndNativeSplitter = WM_APP + 65;
constexpr UINT kPaneFrameDrawn = WM_APP + 66;
constexpr UINT kCommitNativeDivider = WM_APP + 67;
constexpr UINT kCompositedBrowserFrameDrawn = WM_APP + 68;
constexpr UINT kPrepareDetachedBrowser = WM_APP + 69;
constexpr UINT kShowDetachedBrowser = WM_APP + 70;
constexpr UINT kConnectPreparedBrowser = WM_APP + 71;
constexpr UINT kShowPreparedBrowser = WM_APP + 72;
constexpr UINT kShowInitialFlutterWindow = WM_APP + 74;
constexpr UINT kPaneAnimationTick = WM_APP + 75;
constexpr UINT kBrowserQueryFailed = WM_APP + 76;
constexpr UINT kBrowserPopupDrawn = WM_APP + 77;
constexpr UINT kPaneLayoutPresented = WM_APP + 78;

struct BrowserQuery {
  HWND browser;
  HWND host;
  HWND pane;
  std::wstring profile;
  int id;
  bool toolbar;
  std::unique_ptr<std::vector<uint8_t>> payload;
};

void CALLBACK DispatchBrowserQuery(PTP_CALLBACK_INSTANCE, void* context) {
  const std::unique_ptr<BrowserQuery> query(static_cast<BrowserQuery*>(context));
  using namespace ecjtu::browser;
  const auto& data = *query->payload;
  if (!GetPropW(query->host, query->profile.c_str()) ||
      GetPropW(query->host, kBrowserAttachedPaneProperty) != query->pane ||
      GetPropW(query->pane, kBrowserPaneOwnerProperty) != query->browser ||
      GetPropW(query->browser, kBrowserDockProperty) != query->host ||
      !GetPropW(query->browser, query->profile.c_str()) ||
      !SendBrowserPayload(query->browser, query->host, kBrowserCompositedQuery,
          std::string_view(reinterpret_cast<const char*>(data.data()), data.size()))) {
    PostMessageW(query->host, kBrowserQueryFailed, query->id, query->toolbar);
  }
}
constexpr UINT_PTR kDetachedBrowserTimer = 9;
constexpr UINT_PTR kDetachedFollowTimer = 10;
using ecjtu::browser::kPreparedBrowserProperty;
using ecjtu::browser::kBrowserTakePreparedWindow;
using ecjtu::browser::PreparedBrowserRequest;

COLORREF NativePaneColor(HWND host, const wchar_t* key, COLORREF fallback) {
  const auto value = reinterpret_cast<uintptr_t>(GetPropW(host, key));
  return value ? static_cast<COLORREF>(value - 1) : fallback;
}

void FillNativePaneBackground(HWND host, HDC dc, const RECT& bounds) {
  COLORREF fallback = NativePaneColor(host, L"EcjtuContentColor", RGB(226, 241, 251));
  if (GetPropW(host, ecjtu::browser::kStandaloneBrowserHostProperty)) {
    BOOL dark = FALSE;
    DwmGetWindowAttribute(host, 20, &dark, sizeof(dark));
    SetDCBrushColor(dc, dark ? RGB(32, 34, 38) : RGB(255, 255, 255));
    FillRect(dc, &bounds, static_cast<HBRUSH>(GetStockObject(DC_BRUSH)));
    return;
  }
  SetDCBrushColor(dc, NativePaneColor(host, L"EcjtuBackdropColor", fallback));
  FillRect(dc, &bounds, static_cast<HBRUSH>(GetStockObject(DC_BRUSH)));
}

void PaintNativePaneBackground(HWND window, HWND theme_host, bool browser_panel = false) {
  PAINTSTRUCT paint{};
  const HDC dc = BeginPaint(window, &paint);
  if (!browser_panel && GetPropW(theme_host, ecjtu::browser::kStandaloneBrowserHostProperty)) {
    if (!IsRectEmpty(&paint.rcPaint)) {
      FillNativePaneBackground(theme_host, dc, paint.rcPaint);
    }
    EndPaint(window, &paint);
    return;
  }
  HDC buffer_dc = nullptr;
  const auto buffer = BeginBufferedPaint(dc, &paint.rcPaint, BPBF_TOPDOWNDIB,
                                         nullptr, &buffer_dc);
  const HDC target = buffer ? buffer_dc : dc;
  RECT body{};
  GetClientRect(window, &body);
  const auto brush = static_cast<HBRUSH>(GetStockObject(DC_BRUSH));
  FillNativePaneBackground(theme_host, target, body);
  if (browser_panel) {
    const UINT dpi = GetDpiForWindow(theme_host);
    const int pixel = std::max(1, MulDiv(1, dpi, 96));
    const int diameter = MulDiv(24, dpi, 96);
    const auto frame = ecjtu::browser::BrowserDockFrameBounds(body, dpi);
    if (!IsRectEmpty(&frame)) {
      if (auto outline = CreateRoundRectRgn(frame.left, frame.top,
          frame.right, frame.bottom, diameter, diameter)) {
        SetDCBrushColor(target, NativePaneColor(theme_host, L"EcjtuBorderColor",
                                               RGB(189, 210, 224)));
        FrameRgn(target, outline, brush, pixel, pixel);
        DeleteObject(outline);
      }
    }
  }
  if (buffer) {
    BufferedPaintSetAlpha(buffer, nullptr, 255);
    EndBufferedPaint(buffer, TRUE);
  }
  EndPaint(window, &paint);
}

LRESULT CALLBACK NativeSplitterProc(HWND window, UINT message, WPARAM wparam,
                                    LPARAM lparam) {
  const HWND parent = GetParent(window);
  switch (message) {
    case WM_SETCURSOR:
      SetCursor(LoadCursor(nullptr, IDC_SIZEWE));
      return TRUE;
    case WM_LBUTTONDOWN:
      SetWindowLongPtrW(window, GWLP_USERDATA, GET_X_LPARAM(lparam));
      SetCapture(window);
      return 0;
    case WM_MOUSEMOVE:
      if (GetCapture() == window && (wparam & MK_LBUTTON)) {
        POINT point{};
        if (GetCursorPos(&point) && ScreenToClient(parent, &point)) {
          SendMessage(parent, kMoveNativeSplitter,
                      static_cast<WPARAM>(point.x -
                          GetWindowLongPtrW(window, GWLP_USERDATA)), reinterpret_cast<LPARAM>(window));
        }
      }
      return 0;
    case WM_LBUTTONUP: {
      if (GetCapture() != window) return 0;
      POINT point{};
      if (GetCursorPos(&point) && ScreenToClient(parent, &point)) {
        SendMessage(parent, kMoveNativeSplitter,
                    static_cast<WPARAM>(point.x -
                        GetWindowLongPtrW(window, GWLP_USERDATA)), reinterpret_cast<LPARAM>(window));
      }
      ReleaseCapture();
      return 0;
    }
    case WM_CAPTURECHANGED:
      SendMessage(parent, kEndNativeSplitter, 0, reinterpret_cast<LPARAM>(window));
      return 0;
    case WM_ERASEBKGND:
      return 1;
    case WM_PAINT: {
      PaintNativePaneBackground(window, parent);
      return 0;
    }
  }
  return DefWindowProc(window, message, wparam, lparam);
}

LRESULT CALLBACK NativeBrowserSlotProc(HWND window, UINT message, WPARAM wparam,
                                       LPARAM lparam, UINT_PTR, DWORD_PTR) {
  if (message == WM_SIZE &&
      !GetPropW(window, ecjtu::browser::kBrowserDirectViewportProperty)) {
    RECT bounds{};
    GetClientRect(window, &bounds);
    const auto dpi = GetDpiForWindow(window);
    const auto frame = ecjtu::browser::BrowserDockFrameBounds(bounds, dpi);
    const int diameter = MulDiv(24, dpi, 96);
    if (auto shape = CreateRoundRectRgn(frame.left, frame.top, frame.right, frame.bottom,
                                        diameter, diameter)) {
      if (!SetWindowRgn(window, shape, FALSE)) DeleteObject(shape);
    }
  }
  if (message == WM_ERASEBKGND) {
    if (GetPropW(window, ecjtu::browser::kBrowserDirectViewportProperty)) {
      return 1;
    }
    const auto dc = reinterpret_cast<HDC>(wparam);
    RECT bounds{};
    if (dc && GetClientRect(window, &bounds))
      FillNativePaneBackground(GetParent(window), dc, bounds);
    return 1;
  }
  if (message == WM_PAINT) {
    if (GetPropW(window, ecjtu::browser::kBrowserDirectViewportProperty)) {
      PAINTSTRUCT paint{};
      // The direct viewport owns these pixels. Painting the host color here
      // exposes a solid rectangle between a region change and composition.
      BeginPaint(window, &paint);
      EndPaint(window, &paint);
    } else {
      PaintNativePaneBackground(window, GetParent(window), true);
    }
    return 0;
  }
  return DefSubclassProc(window, message, wparam, lparam);
}

enum class AccentState { kDisabled = 0 };

struct AccentPolicy {
  AccentState state;
  DWORD flags;
  DWORD gradient_color;
  DWORD animation_id;
};

struct WindowCompositionAttributeData {
  int attribute;
  PVOID data;
  SIZE_T size;
};

using SetWindowCompositionAttribute = BOOL(WINAPI*)(
    HWND, WindowCompositionAttributeData*);

void DisableWindowBackdrop(HWND window, bool extend_bottom) {
  const HMODULE user32 = GetModuleHandleW(L"user32.dll");
  if (user32 == nullptr) return;
  const auto set_window_composition_attribute =
      reinterpret_cast<SetWindowCompositionAttribute>(
          GetProcAddress(user32, "SetWindowCompositionAttribute"));
  if (set_window_composition_attribute != nullptr) {
    AccentPolicy disabled{AccentState::kDisabled, 0, 0, 0};
    WindowCompositionAttributeData data{19, &disabled, sizeof(disabled)};
    set_window_composition_attribute(window, &data);
  }
  int backdrop = 1;
  DwmSetWindowAttribute(window, 38, &backdrop, sizeof(backdrop));
  // The Flutter surface owns the complete custom title bar.  Extending the
  // DWM frame by one pixel leaves a white non-client strip above it on some
  // Windows scale factors.
  MARGINS margins{0, 0, 0, extend_bottom ? 1 : 0};
  DwmExtendFrameIntoClientArea(window, &margins);
}
}

bool FlutterWindow::AttachNativeBrowser(HWND browser, int requested_width) {
  const HWND window = GetHandle();
  if (exit_requested_ || !IsWindow(browser) || requested_width <= 0 ||
      GetParent(browser) != ecjtu::browser::BrowserPaneParent(window)) return false;
  if (!standalone_browser_ && GetPropW(browser, L"HuazhuWorkbenchSurface")) {
    const auto owner = static_cast<HWND>(
        GetPropW(browser, ecjtu::browser::kBrowserPaneOwnerProperty));
    if (!owner || browser_profile_claim_.empty() ||
        !GetPropW(owner, browser_profile_claim_.c_str())) return false;
  }
  if (browser == native_browser_) {
    if (native_animation_closing_) {
      native_browser_close_requested_ = nullptr;
      BeginNativeBrowserOpen(requested_width);
    }
    return true;
  }
  const bool direct_viewport =
      GetPropW(browser, ecjtu::browser::kBrowserDirectViewportProperty);
  if (standalone_browser_) {
    if (native_browser_ || !GetPropW(browser, L"HuazhuWorkbenchSurface")) return false;
    ClearCompositedBrowser();
    native_browser_ = browser;
    native_browser_backing_size_ = {};
    if (direct_viewport && native_browser_slot_) {
      SetPropW(native_browser_slot_, ecjtu::browser::kBrowserDirectViewportProperty, browser);
      SetWindowRgn(native_browser_slot_, nullptr, FALSE);
    }
    SetPropW(window, ecjtu::browser::kBrowserAttachedPaneProperty, browser);
    LayoutStandaloneBrowser();
    UpdateFlutterViewport(IsZoomed(window) ? SIZE_MAXIMIZED : SIZE_RESTORED);
    SetTimer(window, kBrowserPaneHealthTimer, 400, nullptr);
    return true;
  }
  if (native_browser_ && browser != native_browser_) {
    if (GetParent(native_browser_) != ecjtu::browser::BrowserPaneParent(window))
      DetachNativeBrowser(native_browser_);
    if (!native_animation_closing_) return false;
    StepNativeBrowserAnimation(true);
  }
  if (browser != native_browser_) {
    ClearCompositedBrowser();
    RECT connected_surface{};
    GetClientRect(browser, &connected_surface);
    native_browser_backing_size_ = {
        connected_surface.right - connected_surface.left,
        connected_surface.bottom - connected_surface.top};
  }
  SetTimer(window, kBrowserPaneHealthTimer, 400, nullptr);
  PostMessageW(browser, ecjtu::browser::kBrowserThemeChanged, window_theme_dark_,
               reinterpret_cast<LPARAM>(window));
  native_browser_ = browser;
  if (direct_viewport && native_browser_slot_) {
    SetPropW(native_browser_slot_, ecjtu::browser::kBrowserDirectViewportProperty, browser);
    SetWindowRgn(native_browser_slot_, nullptr, FALSE);
  }
  BeginNativeBrowserOpen(requested_width);
  NotifyBrowserAttached(true);
  SetPropW(window, ecjtu::browser::kBrowserAttachedPaneProperty, browser);
  return true;
}

void FlutterWindow::BeginNativeBrowserOpen(int requested_width) {
  const HWND window = GetHandle();
  RECT outer{};
  RECT client{};
  GetWindowRect(window, &outer);
  GetClientRect(window, &client);
  const int divider = std::max(1, MulDiv(1, GetDpiForWindow(window), 96));
  if (!native_animation_closing_) {
    if (web_pane_extended_ && web_pane_ai_only_ && web_pane_workspace_width_ > 0) {
      native_ai_width_ = std::max(0, static_cast<int>(client.right) -
          web_pane_workspace_width_ - divider);
      native_ai_growth_ = std::clamp(static_cast<int>(
          outer.right - outer.left - (web_pane_base_rect_.right - web_pane_base_rect_.left)),
          0, native_ai_width_);
      native_pre_ai_pane_ = 0;
      native_ai_original_left_ = web_pane_base_rect_.left;
      native_ai_expanded_left_ = outer.left;
      SetWebPaneExtended(false, 0);
    }
    native_base_outer_width_ = outer.right - outer.left;
    native_browser_open_left_ = outer.left;
    native_base_client_width_ = client.right - client.left - native_ai_width_;
    native_workspace_backing_width_ = 0;
    native_workspace_viewport_width_ = native_base_client_width_;
    native_base_was_maximized_ = IsZoomed(window);
    native_ai_before_browser_ = native_ai_width_ > 0;
  }
  if (native_splitter_ == nullptr) {
    native_splitter_ = CreateWindowEx(
        0, L"STATIC", nullptr, WS_CHILD | SS_NOTIFY,
        0, 0, 6, 100, window, nullptr, GetModuleHandle(nullptr), nullptr);
    SetWindowLongPtr(native_splitter_, GWLP_WNDPROC,
                     reinterpret_cast<LONG_PTR>(NativeSplitterProc));
  }
  if (!native_ai_splitter_) {
    native_ai_splitter_ = CreateWindowExW(
        0, L"STATIC", nullptr, WS_CHILD | SS_NOTIFY,
        0, 0, 0, 0, window, nullptr, GetModuleHandle(nullptr), nullptr);
    if (native_ai_splitter_) {
      SetWindowLongPtrW(native_ai_splitter_, GWLP_WNDPROC,
                        reinterpret_cast<LONG_PTR>(NativeSplitterProc));
    }
  }
  int target_width = native_base_outer_width_;
  if (!native_base_was_maximized_) {
    const HMONITOR monitor = MonitorFromWindow(window, MONITOR_DEFAULTTONEAREST);
    MONITORINFO monitor_info{sizeof(MONITORINFO)};
    if (GetMonitorInfo(monitor, &monitor_info)) {
      const int available = monitor_info.rcWork.right - monitor_info.rcWork.left;
      requested_width = ecjtu::PaneOpeningWidth(
          requested_width, available - native_base_outer_width_ - divider,
          MulDiv(native_ai_width_ > 0 ? 380 : 360, GetDpiForWindow(window), 96),
          native_base_was_maximized_);
      target_width = std::max(native_base_outer_width_,
          std::min(native_base_outer_width_ + requested_width + divider, available));
    }
  }
  const int minimum_workspace = MulDiv(360, GetDpiForWindow(window), 96);
  const int client_at_target = client.right + target_width -
      (outer.right - outer.left) - native_ai_width_;
  native_animation_to_outer_width_ = target_width;
  native_animation_to_pane_width_ = ecjtu::PaneClampWidth(
      requested_width, client_at_target, minimum_workspace, divider);
  if (native_browser_ && composited_browser_channel_ &&
      native_animation_to_pane_width_ > 0 &&
      !GetPropW(native_browser_, L"HuazhuWorkbenchSurface")) {
    native_browser_reveal_deadline_ = GetTickCount64() + 1000;
  }
  BeginNativeBrowserAnimation(false, target_width, native_animation_to_pane_width_);
  NotifyClientViewport();
}

void FlutterWindow::FinishNativeBrowserReveal() {
  native_browser_reveal_deadline_ = 0;
  LayoutNativeBrowser();
  if (!native_animation_running_ && native_ai_pending_width_ >= 0)
    SetNativeBrowserAiWidth(std::exchange(native_ai_pending_width_, -1),
                            native_ai_before_browser_);
}

void FlutterWindow::DetachNativeBrowser(HWND browser) {
  if (!native_browser_ ||
      (browser != nullptr && browser != native_browser_) ||
      native_animation_closing_) return;
  if (standalone_browser_) {
    // The browser has accepted the close. Keep the frame and page together
    // until then so a beforeunload prompt can still be cancelled.
    native_browser_ = nullptr;
    KillTimer(GetHandle(), kBrowserPaneHealthTimer);
    RemovePropW(GetHandle(), ecjtu::browser::kBrowserAttachedPaneProperty);
    if (!browser_close_start_) {
      ShowWindow(GetHandle(), SW_HIDE);
      PostMessageW(GetHandle(), WM_CLOSE, 0, 0);
    }
    return;
  }
  if (browser_fullscreen_ && !exit_requested_) SetBrowserFullscreen(false);
  native_browser_reveal_deadline_ = 0;
  const HWND window = GetHandle();
  StepNativeAiAnimation(true);
  RECT current{};
  GetWindowRect(window, &current);
  const int current_width = current.right - current.left;
  native_base_was_maximized_ = IsZoomed(window);
  if (!native_base_was_maximized_ && native_base_outer_width_ > 0) {
    const int divider = std::max(1, MulDiv(1, GetDpiForWindow(window), 96));
    const int minimum = MulDiv(360, GetDpiForWindow(window), 96);
    const int expanded = native_base_outer_width_ +
        native_animation_to_pane_width_ + divider;
    const int target = current_width <= expanded && !native_resize_dragging_
        ? std::min(current_width, native_base_outer_width_)
        : std::max(minimum, current_width - native_browser_width_ - divider);
    BeginNativeBrowserAnimation(true, target, 0);
  } else {
    BeginNativeBrowserAnimation(true, current_width, 0);
  }
}

void FlutterWindow::StartPaneAnimationClock() {
  if (std::exchange(pane_animation_clock_running_, true)) return;
  const HWND hwnd = GetHandle();
  if (!pane_animation_timer_) {
    pane_animation_timer_ = CreateWaitableTimerExW(
        nullptr, nullptr, CREATE_WAITABLE_TIMER_HIGH_RESOLUTION,
        TIMER_MODIFY_STATE | SYNCHRONIZE);
  }
  if (pane_animation_timer_ && !pane_animation_wait_) {
    pane_animation_wait_ = CreateThreadpoolWait(
        [](PTP_CALLBACK_INSTANCE, void* window, PTP_WAIT, TP_WAIT_RESULT) {
          PostMessageW(static_cast<HWND>(window), kPaneAnimationTick, 0, 0);
        },
        hwnd, nullptr);
  }
  if (pane_animation_wait_) {
    MONITORINFOEXW monitor{};
    monitor.cbSize = sizeof(monitor);
    DEVMODEW mode{};
    mode.dmSize = sizeof(mode);
    const bool has_refresh = GetMonitorInfoW(
            MonitorFromWindow(hwnd, MONITOR_DEFAULTTONEAREST), &monitor) &&
        EnumDisplaySettingsW(monitor.szDevice, ENUM_CURRENT_SETTINGS, &mode) &&
        mode.dmDisplayFrequency > 1;
    const auto period = static_cast<LONG>(has_refresh
        ? std::max(1L, std::lround(1000.0 / mode.dmDisplayFrequency))
        : USER_TIMER_MINIMUM);
    LARGE_INTEGER first{};
    first.QuadPart = -static_cast<LONGLONG>(period) * 10000;
    if (SetWaitableTimer(pane_animation_timer_, &first, period, nullptr,
                         nullptr, FALSE)) {
      SetThreadpoolWait(pane_animation_wait_, pane_animation_timer_, nullptr);
      return;
    }
  }
  SetTimer(hwnd, kPaneAnimationFallbackTimer, USER_TIMER_MINIMUM, nullptr);
}

void FlutterWindow::StopPaneAnimationClock() {
  if (!std::exchange(pane_animation_clock_running_, false)) return;
  KillTimer(GetHandle(), kPaneAnimationFallbackTimer);
  if (pane_animation_wait_) SetThreadpoolWait(pane_animation_wait_, nullptr, nullptr);
  if (pane_animation_timer_) CancelWaitableTimer(pane_animation_timer_);
}

void FlutterWindow::BeginNativeBrowserAnimation(bool closing,
                                                int target_outer_width,
                                                int target_pane_width) {
  RECT outer{};
  GetWindowRect(GetHandle(), &outer);
  native_animation_layout_pane_width_ = closing && native_animation_running_
      ? std::max(native_browser_width_, native_animation_layout_pane_width_)
      : std::max(native_browser_width_, target_pane_width);
  native_animation_closing_ = closing;
  native_animation_running_ = true;
  native_animation_from_left_ = outer.left;
  native_animation_to_left_ = outer.left;
  if (!native_base_was_maximized_ && target_outer_width != outer.right - outer.left) {
    MONITORINFO monitor{sizeof(monitor)};
    if (GetMonitorInfoW(MonitorFromWindow(GetHandle(), MONITOR_DEFAULTTONEAREST),
                        &monitor)) {
      const auto& work = monitor.rcWork;
      native_animation_to_left_ = std::clamp(
          closing ? native_browser_open_left_ : static_cast<int>(outer.left),
          static_cast<int>(work.left),
          std::max(static_cast<int>(work.left),
                   static_cast<int>(work.right) - target_outer_width));
    }
  }
  native_animation_from_outer_width_ = outer.right - outer.left;
  native_animation_to_outer_width_ = target_outer_width;
  native_animation_from_pane_width_ = native_browser_width_;
  native_animation_to_pane_width_ = target_pane_width;
  native_animation_started_ = PaneAnimationTime();
  StartPaneAnimationClock();
  StepNativeBrowserAnimation();
}

void FlutterWindow::StepNativeBrowserAnimation(bool finish) {
  if (!native_animation_running_) return;
  const double elapsed = static_cast<double>(PaneAnimationTime() - native_animation_started_);
  const double linear = finish ? 1.0 : std::min(1.0, elapsed / kPaneSlideMilliseconds);
  const double progress = PaneSlideProgress(linear);
  const int dpi = GetDpiForWindow(GetHandle());
  const int divider = std::max(1, MulDiv(1, dpi, 96));
  RECT current_outer{};
  GetWindowRect(GetHandle(), &current_outer);
  const int non_client = current_outer.right - current_outer.left - GetClientArea().right;
  const auto workspace = [this, divider, non_client](int outer, int pane) {
    return std::max(0, outer - non_client - native_ai_width_ - pane -
                           (pane > 0 ? divider : 0));
  };
  const int from_workspace = workspace(native_animation_from_outer_width_,
                                       native_animation_from_pane_width_);
  const int to_workspace = workspace(native_animation_to_outer_width_,
                                     native_animation_to_pane_width_);
  if (native_browser_slot_) {
    native_workspace_backing_width_ = std::max(native_animation_from_outer_width_,
        native_animation_to_outer_width_) - non_client;
  }
  native_animation_workspace_width_ = static_cast<int>(std::lround(
      from_workspace + (to_workspace - from_workspace) * progress));
  native_browser_width_ = static_cast<int>(std::round(
      native_animation_from_pane_width_ +
      (native_animation_to_pane_width_ - native_animation_from_pane_width_) * progress));
  if (!native_base_was_maximized_ &&
      native_animation_from_outer_width_ != native_animation_to_outer_width_) {
    RECT outer{};
    GetWindowRect(GetHandle(), &outer);
    const int width = static_cast<int>(std::lround(
        native_animation_from_outer_width_ +
        (native_animation_to_outer_width_ - native_animation_from_outer_width_) * progress));
    const int left = static_cast<int>(std::lround(native_animation_from_left_ +
        (native_animation_to_left_ - native_animation_from_left_) * progress));
    if (left != outer.left || width != outer.right - outer.left) {
      SetWindowPos(GetHandle(), nullptr, left, outer.top, width,
                   outer.bottom - outer.top,
                   SWP_NOZORDER | SWP_NOACTIVATE);
    }
  }
  if (native_browser_slot_) {
    native_workspace_viewport_width_ = native_animation_workspace_width_;
  }
  if (linear < 1.0) {
    LayoutNativeBrowser();
    if (native_browser_slot_) NotifyClientViewport();
    return;
  }
  native_animation_running_ = false;
  native_browser_width_ = native_animation_to_pane_width_;
  if (!native_animation_closing_ && native_browser_) {
    native_base_client_width_ = to_workspace;
    native_workspace_viewport_width_ = to_workspace;
    LayoutNativeBrowser();
    NotifyClientViewport();
  }
  if (native_animation_closing_) {
    KillTimer(GetHandle(), kBrowserPaneHealthTimer);
    const HWND pane = native_browser_;
    if (native_browser_slot_) ShowWindow(native_browser_slot_, SW_HIDE);
    if (native_splitter_ != nullptr) ShowWindow(native_splitter_, SW_HIDE);
    native_browser_ = nullptr;
    RemovePropW(GetHandle(), ecjtu::browser::kBrowserAttachedPaneProperty);
    native_animation_closing_ = false;
    ClearCompositedBrowser();
    native_browser_width_ = 0;
    native_workspace_backing_width_ = 0;
    native_workspace_viewport_width_ = 0;
    if (std::exchange(native_browser_close_requested_, nullptr) == pane && pane) {
      PostMessageW(pane, ecjtu::browser::kFinishBrowserPaneClose,
                   reinterpret_cast<WPARAM>(GetHandle()), 0);
    } else if (GetParent(pane) == ecjtu::browser::BrowserPaneParent(GetHandle())) {
      ShowWindowAsync(pane, SW_HIDE);
    }
    RECT client{};
    GetClientRect(GetHandle(), &client);
    if (native_ai_width_ > 0) LayoutNativeBrowser();
    const RECT backing = FlutterClientArea();
    SetChildContentBounds(-workspace_surface_inset_, 0,
                          std::max(backing.right, client.right + workspace_surface_inset_),
                          std::max(backing.bottom, client.bottom));
    NotifyClientViewport();
    native_base_outer_width_ = 0;
    native_base_client_width_ = native_ai_width_ > 0
        ? native_workspace_viewport_width_ : 0;
    native_base_was_maximized_ = false;
    NotifyBrowserAttached(false);
  }
  PostAfterFlutterFrame(kPaneLayoutPresented);
  if (web_pane_channel_ && native_browser_slot_)
    web_pane_channel_->InvokeMethod("browserHeaderWidthChanged", nullptr);
  if (native_ai_pending_width_ >= 0)
    SetNativeBrowserAiWidth(std::exchange(native_ai_pending_width_, -1),
                            native_ai_before_browser_);
}

void FlutterWindow::SetBrowserFullscreen(bool fullscreen) {
  if (fullscreen == browser_fullscreen_) return;
  if (browser_popup_bounds_ && composited_browser_channel_)
    composited_browser_channel_->InvokeMethod("dismissMenu", nullptr);
  const HWND window = GetHandle();
  if (fullscreen) {
    StepNativeBrowserAnimation(true);
    StepNativeAiAnimation(true);
    MONITORINFO monitor{sizeof(monitor)};
    if (!GetMonitorInfoW(MonitorFromWindow(window, MONITOR_DEFAULTTONEAREST), &monitor) ||
        !GetWindowPlacement(window, &browser_fullscreen_placement_)) return;
    browser_fullscreen_transition_ = true;
    browser_fullscreen_ = true;
    SetPropW(window, ecjtu::browser::kBrowserFullscreenProperty, reinterpret_cast<HANDLE>(1));
    browser_fullscreen_style_ = GetWindowLongPtrW(window, GWL_STYLE);
    SetWindowLongPtrW(window, GWL_STYLE,
                     browser_fullscreen_style_ & ~(WS_CAPTION | WS_THICKFRAME | WS_MAXIMIZE));
    const auto& bounds = monitor.rcMonitor;
    SetWindowPos(window, nullptr, bounds.left, bounds.top,
                 bounds.right - bounds.left, bounds.bottom - bounds.top,
                 SWP_NOZORDER | SWP_NOACTIVATE | SWP_FRAMECHANGED);
  } else {
    browser_fullscreen_transition_ = true;
    browser_fullscreen_ = false;
    RemovePropW(window, ecjtu::browser::kBrowserFullscreenProperty);
    SetWindowLongPtrW(window, GWL_STYLE, browser_fullscreen_style_);
    SetWindowPlacement(window, &browser_fullscreen_placement_);
    SetWindowPos(window, nullptr, 0, 0, 0, 0, SWP_NOMOVE | SWP_NOSIZE |
                 SWP_NOZORDER | SWP_NOACTIVATE | SWP_FRAMECHANGED);
  }
  browser_fullscreen_transition_ = false;
  FitFlutterSurfaceToClient();
  LayoutNativeBrowser();
  NotifyClientViewport();
  ITaskbarList2* taskbar = nullptr;
  if (SUCCEEDED(CoCreateInstance(CLSID_TaskbarList, nullptr, CLSCTX_INPROC_SERVER,
                                 IID_PPV_ARGS(&taskbar)))) {
    if (SUCCEEDED(taskbar->HrInit())) taskbar->MarkFullscreenWindow(window, fullscreen);
    taskbar->Release();
  }
}

void FlutterWindow::UpdateDirectBrowserPopupRegion() {
  if (!native_browser_slot_ || !native_browser_ ||
      !GetPropW(native_browser_, ecjtu::browser::kBrowserDirectViewportProperty)) {
    return;
  }
  if (!browser_popup_bounds_) {
    SetWindowRgn(native_browser_slot_, nullptr, FALSE);
    return;
  }
  RECT popup = *browser_popup_bounds_;
  MapWindowPoints(GetHandle(), native_browser_slot_,
                  reinterpret_cast<POINT*>(&popup), 2);
  RECT bounds{};
  GetClientRect(native_browser_slot_, &bounds);
  auto region = CreateRectRgnIndirect(&bounds);
  const int diameter = MulDiv(20, GetDpiForWindow(GetHandle()), 96);
  auto cutout = CreateRoundRectRgn(popup.left, popup.top, popup.right + 1,
                                   popup.bottom + 1, diameter, diameter);
  for (const auto& entry : browser_submenus_) {
    RECT submenu = entry.second;
    MapWindowPoints(GetHandle(), native_browser_slot_,
                    reinterpret_cast<POINT*>(&submenu), 2);
    if (auto extra = CreateRectRgnIndirect(&submenu)) {
      if (cutout) CombineRgn(cutout, cutout, extra, RGN_OR);
      DeleteObject(extra);
    }
  }
  if (region && cutout && CombineRgn(region, region, cutout, RGN_DIFF) != ERROR &&
      SetWindowRgn(native_browser_slot_, region, FALSE)) {
    region = nullptr;
  }
  if (region) DeleteObject(region);
  if (cutout) DeleteObject(cutout);
}

void FlutterWindow::LayoutStandaloneBrowser() {
  if (!native_browser_) return;
  const RECT area = GetClientArea();
  const SIZE size{area.right - area.left, area.bottom - area.top};
  int toolbar = 0;
  if (native_browser_slot_ &&
      GetPropW(native_browser_, ecjtu::browser::kBrowserDirectViewportProperty)) {
    toolbar = ecjtu::browser::BrowserToolbarHeightInPixels(
        GetHandle(), GetDpiForWindow(GetHandle()));
    const auto height = std::max(0L, size.cy - toolbar);
    SetWindowPos(native_browser_slot_, HWND_TOP, area.left, area.top + toolbar,
                 size.cx, height, SWP_NOACTIVATE |
                     (height > 0 ? SWP_SHOWWINDOW : SWP_HIDEWINDOW));
    if (browser_popup_bounds_) UpdateDirectBrowserPopupRegion();
  }
  if (size.cx <= 0 || size.cy <= 0 ||
      (size.cx == native_browser_backing_size_.cx &&
       size.cy == native_browser_backing_size_.cy &&
       toolbar == standalone_toolbar_pixels_)) {
    return;
  }
  if (PostMessageW(native_browser_, ecjtu::browser::kSetBrowserPaneBounds, 0,
                   ecjtu::browser::PackBrowserGeometry(size.cx, size.cy))) {
    native_browser_backing_size_ = size;
    standalone_toolbar_pixels_ = toolbar;
  }
  NotifyClientViewport();
}

void FlutterWindow::LayoutNativeBrowser(int pending_client_width) {
  if (standalone_browser_) {
    LayoutStandaloneBrowser();
    return;
  }
  if (browser_fullscreen_) {
    if (native_splitter_) ShowWindow(native_splitter_, SW_HIDE);
    if (native_ai_splitter_) ShowWindow(native_ai_splitter_, SW_HIDE);
    const RECT client = GetClientArea();
    composited_browser_frame_ = client;
    composited_browser_layout_width_ = client.right;
    FitFlutterSurfaceToClient();
    LayoutStandaloneBrowser();
    return;
  }
  const bool browser_pane = native_browser_ != nullptr;
  if (!browser_pane && !native_ai_width_ && !native_ai_splitter_) return;
  RECT client{};
  GetClientRect(GetHandle(), &client);
  UINT dpi = GetDpiForWindow(GetHandle());
  if (dpi == 0) dpi = 96;
  const int minimum_workspace = static_cast<int>(360.0 * dpi / 96.0);
  const int splitter_width = std::max(1, MulDiv(1, dpi, 96));
  const int available_width = pending_client_width > 0
      ? pending_client_width : client.right - client.left;
  const bool ai_reveal = native_ai_visual_width_ >= 0;
  const int ai_width = ai_reveal ? native_ai_visual_width_ : native_ai_width_;
  const int total = std::max(0, available_width - ai_width);
  const int planned_pane = ai_reveal && native_ai_animation_closing_ && native_ai_width_ > 0
      ? native_browser_width_ + MulDiv(native_ai_restore_pane_ - native_browser_width_,
          native_ai_width_ - ai_width, native_ai_width_)
      : ai_reveal && !native_ai_animation_closing_
      ? total - native_base_client_width_ - splitter_width
      : native_animation_running_ && native_browser_width_ > 0
          ? total - native_animation_workspace_width_ - splitter_width
          : native_browser_width_;
  const int pane = browser_pane ? ecjtu::PaneClampWidth(
      planned_pane, total, minimum_workspace, splitter_width) : 0;
  const int divider = pane > 0 ? splitter_width : 0;
  const int workspace = std::max(0, total - pane - divider);
  if (!browser_pane && native_ai_width_ > 0)
    native_workspace_viewport_width_ = std::max(0, workspace - (ai_width > 0 ? splitter_width : 0));
  const bool ai_in_middle = native_ai_before_browser_ && browser_pane;
  native_ai_left_ = ai_in_middle ? workspace : total;
  const int height = client.bottom - client.top;
  const HWND parent = ecjtu::browser::BrowserPaneParent(GetHandle());
  const HWND pane_window = GetParent(native_browser_) == parent
      ? native_browser_ : nullptr;
  DWORD pane_process = 0;
  if (pane_window) GetWindowThreadProcessId(pane_window, &pane_process);
  const bool remote_pane = pane_process && pane_process != GetCurrentProcessId();
  const bool uses_slot = native_browser_slot_ && parent == native_browser_slot_;
  const HWND pane_frame = uses_slot ? parent : remote_pane ? nullptr : pane_window;
  const RECT flutter_size = FlutterClientArea();
  const bool left_drag = native_workspace_live_resize_ &&
      native_pane_resize_edge_ == ecjtu::PaneResizeEdge::kLeft;
  // Keep the screen origin of the backing surface unchanged even between
  // WM_SIZE and the next Flutter frame. Only the host clip moves on the left.
  if (!uses_slot) {
    workspace_surface_inset_ = 0;
  } else if (left_drag) {
    workspace_surface_inset_ = std::max(0, left_resize_surface_span_ - available_width);
  }
  int view_width = workspace;
  if (uses_slot) {
    const int capacity = std::max<int>(flutter_size.right, available_width);
    view_width = capacity;
    const int span = available_width + workspace_surface_inset_;
    if (span > capacity) {
      // Growing the right edge must not move the surface under a stationary
      // middle pane. Reserve in chunks so each pixel doesn't resize the swap chain.
      const int limit = std::max(capacity, GetSystemMetrics(SM_CXVIRTUALSCREEN) +
          MulDiv(512, dpi, 96));
      view_width = std::min(limit, ((span + 255) / 256) * 256);
      workspace_surface_inset_ = std::min(workspace_surface_inset_,
                                          view_width - available_width);
    }
  }
  const int top = uses_slot ? MulDiv(44, dpi, 96) : 0;
  const int pane_height = std::max(0, height - top);
  // Keep the OSR viewport fixed while the Flutter frame reveals or clips it.
  const bool workbench_surface =
      pane_window && GetPropW(pane_window, L"HuazhuWorkbenchSurface");
  const int browser_layout_pane =
      native_ai_animation_start_ && workbench_surface
          ? (native_ai_animation_closing_ ? native_ai_restore_pane_ : native_browser_width_)
          : native_animation_running_ &&
          (workbench_surface ||
           composited_browser_visible_ || native_browser_reveal_deadline_)
          ? native_animation_layout_pane_width_ : pane;
  const auto browser_rect = uses_slot
      ? ecjtu::browser::BrowserDockContentBounds({0, 0, browser_layout_pane + splitter_width,
                                                 pane_height}, dpi)
      : RECT{workspace + divider, 0, workspace + divider + pane, pane_height};
  const int browser_width = browser_rect.right - browser_rect.left;
  const int browser_height = browser_rect.bottom - browser_rect.top;
  const auto pane_origin = ecjtu::browser::PackBrowserGeometry(browser_rect.left, browser_rect.top);
  const auto pane_size = ecjtu::browser::PackBrowserGeometry(browser_width, browser_height);
  const int frame_width = uses_slot ? pane + splitter_width : pane;
  const int browser_left = workspace + (ai_in_middle ? ai_width : 0);
  const int frame_left = browser_left + (uses_slot ? 0 : divider);
  const bool direct_viewport = pane_window &&
      GetPropW(pane_window, ecjtu::browser::kBrowserDirectViewportProperty);
  // An interior pane must clip at the moving AI boundary, not the host HWND.
  const bool browser_at_right_edge = ai_width == 0 || ai_in_middle;
  const bool reveal_direct = browser_at_right_edge && direct_viewport && native_animation_running_ &&
      !ai_reveal && native_animation_to_outer_width_ != native_animation_from_outer_width_ &&
      std::abs((native_animation_to_outer_width_ - native_animation_from_outer_width_) -
               (native_animation_to_pane_width_ - native_animation_from_pane_width_)) <= splitter_width;
  RECT native_frame{frame_left, top, frame_left + frame_width, top + pane_height};
  if (uses_slot && direct_viewport) {
    native_frame = ecjtu::browser::BrowserDockContentBounds(
        {0, 0, reveal_direct ? browser_layout_pane + splitter_width : frame_width, pane_height}, dpi);
    OffsetRect(&native_frame, frame_left, top);
    native_frame.top = std::min(
        native_frame.bottom, native_frame.top +
            ecjtu::browser::BrowserToolbarHeightInPixels(GetHandle(), dpi));
  }
  const auto native_frame_width = native_frame.right - native_frame.left;
  const auto native_frame_height = native_frame.bottom - native_frame.top;
  RECT composited_frame{};
  int layout_width = 0;
  if (uses_slot && pane_window && browser_layout_pane > 0) {
    const int outer_delta = native_animation_to_outer_width_ -
                            native_animation_from_outer_width_;
    const int pane_delta = native_animation_to_pane_width_ -
                           native_animation_from_pane_width_;
    const bool clip_at_window_edge = browser_at_right_edge && workbench_surface &&
        native_animation_running_ &&
        !ai_reveal && outer_delta != 0 &&
        std::abs(outer_delta - pane_delta) <= splitter_width;
    // The HWND clips the fixed-width content during a full-width expansion.
    const int reveal_width = clip_at_window_edge
        ? browser_layout_pane + splitter_width : frame_width;
    auto frame = ecjtu::browser::BrowserDockFrameBounds(
        {0, 0, reveal_width, pane_height}, dpi);
    const auto layout_frame = ecjtu::browser::BrowserDockFrameBounds(
        {0, 0, browser_layout_pane + splitter_width, pane_height}, dpi);
    layout_width = layout_frame.right - layout_frame.left;
    if (IsRectEmpty(&frame)) {
      frame = layout_frame;
      frame.right = frame.left;
      OffsetRect(&frame, frame_left, top);
    } else {
      OffsetRect(&frame, frame_left, top);
    }
    composited_frame = frame;
  }
  const bool composited_layout_changed =
      !EqualRect(&composited_frame, &composited_browser_frame_) ||
      layout_width != composited_browser_layout_width_;
  composited_browser_frame_ = composited_frame;
  composited_browser_layout_width_ = layout_width;
  RECT frame_rect{};
  if (pane_frame) {
    GetWindowRect(pane_frame, &frame_rect);
    MapWindowPoints(nullptr, GetHandle(), reinterpret_cast<POINT*>(&frame_rect), 2);
  }
  const bool frame_visible = pane_frame &&
      (GetWindowLongPtrW(pane_frame, GWL_STYLE) & WS_VISIBLE) != 0;
  const bool keep_chrome_widget = uses_slot && pane_window && browser_layout_pane > 0 &&
      composited_browser_uses_chrome_widget_ && !workbench_surface;
  if (uses_slot && keep_chrome_widget != native_browser_slot_clipped_) {
    const HRGN clip = keep_chrome_widget ? CreateRectRgn(0, 0, 0, 0) : nullptr;
    if ((!keep_chrome_widget || clip) && SetWindowRgn(pane_frame, clip, FALSE))
      native_browser_slot_clipped_ = keep_chrome_widget;
    else if (clip)
      DeleteObject(clip);
  }
  const bool show_frame = (direct_viewport && !IsRectEmpty(&native_frame)) ||
      (keep_chrome_widget && native_browser_slot_clipped_) ||
      (!workbench_surface && pane > 0 && pane_window && !composited_browser_visible_ &&
       (!native_browser_reveal_deadline_ || composited_browser_requires_native_));
  const HWND above_frame = uses_slot ? GetWindow(pane_frame, GW_HWNDPREV) : nullptr;
  const bool reorder_frame = above_frame && above_frame != native_splitter_ &&
      above_frame != native_ai_splitter_;
  const bool place_frame = pane_frame &&
      (!EqualRect(&frame_rect, &native_frame) ||
       reorder_frame || (uses_slot && frame_visible != show_frame));
  const UINT position_flags = SWP_NOACTIVATE | SWP_NOSENDCHANGING |
      (reorder_frame ? 0 : SWP_NOZORDER) |
      (uses_slot && frame_visible != show_frame
          ? (show_frame ? SWP_SHOWWINDOW : SWP_HIDEWINDOW) : 0);
  const HWND flutter_view = flutter_controller_ == nullptr
      ? nullptr
      : flutter_controller_->view()->GetNativeWindow();
  const int view_height = uses_slot ? std::max<int>(height, flutter_size.bottom) : height;
  POINT origin{};
  if (flutter_view) MapWindowPoints(flutter_view, GetHandle(), &origin, 1);
  const int view_x = -workspace_surface_inset_;
  const bool resize_flutter = flutter_view &&
      (origin.x != view_x || origin.y != 0 ||
       flutter_size.right != view_width || flutter_size.bottom != view_height);
  HDWP positions = BeginDeferWindowPos(4);
  if (positions != nullptr && resize_flutter) {
    positions = DeferWindowPos(positions, flutter_view, nullptr, view_x, 0,
                               view_width, view_height,
                               SWP_NOZORDER | SWP_NOACTIVATE);
  }
  if (positions != nullptr && place_frame) {
    // NOCOPYBITS on the browser pane forces a full repaint every splitter
    // tick (visible jitter); a plain move lets Windows blit the unchanged
    // WebView content instead.
    positions = DeferWindowPos(positions, pane_frame, uses_slot ? HWND_TOP : nullptr,
                               native_frame.left, native_frame.top,
                               native_frame_width, native_frame_height, position_flags);
  }
  const int splitter_hit_width = uses_slot ? MulDiv(4, dpi, 96) : splitter_width;
  const bool flutter_dividers = uses_slot && composited_browser_channel_ &&
      (!native_browser_ || direct_viewport || composited_browser_visible_);
  const bool show_browser_divider = divider && !native_animation_running_ &&
      (!ai_in_middle || !native_ai_animation_start_);
  const bool splitter_visible = show_browser_divider && !flutter_dividers;
  const int browser_divider_x = flutter_dividers && show_browser_divider ? workspace : -1;
  RECT old_splitter{};
  const RECT new_splitter{workspace, top, workspace + splitter_hit_width,
                          top + pane_height};
  const bool splitter_was_visible = native_splitter_ &&
      (GetWindowLongPtrW(native_splitter_, GWL_STYLE) & WS_VISIBLE);
  if (native_splitter_ && splitter_visible) {
    GetWindowRect(native_splitter_, &old_splitter);
    MapWindowPoints(nullptr, GetHandle(),
                    reinterpret_cast<POINT*>(&old_splitter), 2);
  }
  const bool place_splitter = native_splitter_ &&
      (splitter_was_visible != splitter_visible ||
       (splitter_visible && (reorder_frame || !EqualRect(&old_splitter, &new_splitter))));
  const UINT splitter_flags = SWP_NOACTIVATE | (splitter_visible
      ? SWP_SHOWWINDOW : SWP_HIDEWINDOW | SWP_NOSIZE | SWP_NOMOVE | SWP_NOZORDER);
  if (positions != nullptr && place_splitter) {
    positions = DeferWindowPos(positions, native_splitter_, HWND_TOP,
                               workspace, top, splitter_hit_width, pane_height,
                               splitter_flags);
  }
  const bool show_ai_divider = uses_slot && native_ai_width_ > 0 &&
      !native_animation_running_ && !native_ai_animation_start_;
  const bool show_ai_splitter = show_ai_divider && !flutter_dividers;
  RECT old_ai_splitter{};
  const int ai_boundary = ai_in_middle ? browser_left : total;
  const int ai_divider_x = flutter_dividers && show_ai_divider ? ai_boundary : -1;
  const bool dividers_moved = browser_divider_x != flutter_browser_divider_x_ ||
      ai_divider_x != flutter_ai_divider_x_;
  flutter_browser_divider_x_ = browser_divider_x;
  flutter_ai_divider_x_ = ai_divider_x;
  const RECT ai_splitter{ai_boundary - MulDiv(3, dpi, 96), top,
                         ai_boundary + MulDiv(4, dpi, 96), top + pane_height};
  const bool ai_splitter_visible = native_ai_splitter_ &&
      (GetWindowLongPtrW(native_ai_splitter_, GWL_STYLE) & WS_VISIBLE);
  if (ai_splitter_visible) {
    GetWindowRect(native_ai_splitter_, &old_ai_splitter);
    MapWindowPoints(nullptr, GetHandle(), reinterpret_cast<POINT*>(&old_ai_splitter), 2);
  }
  const bool place_ai_splitter = native_ai_splitter_ &&
      (ai_splitter_visible != show_ai_splitter ||
       (show_ai_splitter && (reorder_frame || !EqualRect(&old_ai_splitter, &ai_splitter))));
  const UINT ai_splitter_flags = SWP_NOACTIVATE | (show_ai_splitter
      ? SWP_SHOWWINDOW : SWP_HIDEWINDOW | SWP_NOSIZE | SWP_NOMOVE | SWP_NOZORDER);
  if (positions && place_ai_splitter) {
    positions = DeferWindowPos(positions, native_ai_splitter_, HWND_TOP,
        ai_splitter.left, ai_splitter.top, ai_splitter.right - ai_splitter.left,
        pane_height, ai_splitter_flags);
  }
  if (positions == nullptr || !EndDeferWindowPos(positions)) {
    if (resize_flutter) SetChildContentBounds(view_x, 0, view_width, view_height);
    if (place_frame)
      SetWindowPos(pane_frame, uses_slot ? HWND_TOP : nullptr,
                   native_frame.left, native_frame.top, native_frame_width,
                   native_frame_height, position_flags);
    if (place_splitter)
      SetWindowPos(native_splitter_, HWND_TOP, workspace, top, splitter_hit_width,
                   pane_height, splitter_flags);
    if (place_ai_splitter)
      SetWindowPos(native_ai_splitter_, HWND_TOP, ai_splitter.left, ai_splitter.top,
                   ai_splitter.right - ai_splitter.left, pane_height, ai_splitter_flags);
  }
  if (place_frame && direct_viewport && browser_popup_bounds_) {
    UpdateDirectBrowserPopupRegion();
  }
  if (remote_pane) {
    if (!uses_slot || (direct_viewport && place_frame &&
        (frame_rect.right - frame_rect.left != native_frame_width ||
         frame_rect.bottom - frame_rect.top != native_frame_height)) ||
        browser_width != native_browser_backing_size_.cx ||
        browser_height != native_browser_backing_size_.cy) {
      ecjtu::ResizeTrace::Write(31, browser_width, browser_height, available_width, height);
      if (PostMessageW(pane_window, ecjtu::browser::kSetBrowserPaneBounds,
          pane_origin, pane_size)) {
        native_browser_backing_size_ = {browser_width, browser_height};
      }
    }
  }
  if (uses_slot && place_frame && show_frame && !direct_viewport) {
    const LONG old_width = frame_rect.right - frame_rect.left;
    const LONG old_height = frame_rect.bottom - frame_rect.top;
    const int border = MulDiv(16, dpi, 96);
    if (!frame_visible || old_width != frame_width) {
      const LONG left = frame_visible
          ? std::max(0L, std::min<LONG>(old_width, frame_width) - border) : 0;
      const RECT right{left, 0, frame_width, pane_height};
      RedrawWindow(pane_frame, &right, nullptr, RDW_INVALIDATE | RDW_NOCHILDREN);
    }
    if (frame_visible && old_height != pane_height) {
      const RECT bottom{0, std::max(0L, std::min<LONG>(old_height, pane_height) - border),
                        frame_width, pane_height};
      RedrawWindow(pane_frame, &bottom, nullptr, RDW_INVALIDATE | RDW_NOCHILDREN);
    }
  }
  const int workspace_viewport = browser_pane || native_ai_width_ ? workspace : 0;
  if (uses_slot && !native_animation_running_ &&
      native_workspace_viewport_width_ != workspace_viewport) {
    native_workspace_viewport_width_ = workspace_viewport;
    if (!native_ai_resizing_) NotifyClientViewport();
  } else if (!native_animation_running_ && !native_ai_resizing_ &&
             (resize_flutter || composited_layout_changed || dividers_moved)) {
    NotifyClientViewport();
  }
}

void FlutterWindow::ApplyNativeSplitterPosition(int cursor_x) {
  if (native_browser_ == nullptr || !IsWindow(native_browser_)) return;
  if (native_ai_before_browser_ && native_ai_width_) {
    ResizeNativeAiDivider(cursor_x, true);
    return;
  }
  RECT client{};
  GetClientRect(GetHandle(), &client);
  UINT dpi = GetDpiForWindow(GetHandle());
  if (dpi == 0) dpi = 96;
  const int splitter_width = std::max(1, MulDiv(1, dpi, 96));
  const int minimum_workspace = static_cast<int>(360.0 * dpi / 96.0);
  const int minimum_browser = static_cast<int>(380.0 * dpi / 96.0);
  const int total = client.right - client.left - native_ai_width_;
  const int maximum_browser = std::max(
      minimum_browser, total - minimum_workspace - splitter_width);
  native_browser_width_ = std::clamp(
      total - cursor_x - splitter_width, minimum_browser, maximum_browser);
  native_resize_dragging_ = true;
  LayoutNativeBrowser();
}

void FlutterWindow::RememberNativeBrowserWidth() {
  if (!web_pane_channel_ || !native_browser_ || native_browser_width_ <= 0) return;
  const UINT dpi = GetDpiForWindow(GetHandle());
  if (!dpi) return;
  web_pane_channel_->InvokeMethod("browserSidebarWidthChanged",
      std::make_unique<flutter::EncodableValue>(
          static_cast<int32_t>(MulDiv(native_browser_width_, 96, dpi))));
}

void FlutterWindow::SetNativeBrowserAiWidth(double logical_width, bool ai_opened_first) {
  if (!native_browser_slot_ && !native_browser_) return;
  if (ai_opened_first && native_browser_) native_ai_before_browser_ = true;
  else if (logical_width > 0 && !native_ai_width_) native_ai_before_browser_ = false;
  if (native_animation_running_ || native_browser_reveal_deadline_) {
    native_ai_pending_width_ = logical_width;
    return;
  }
  if (logical_width > 0 && native_ai_width_ && !native_ai_animation_closing_) return;
  if (native_ai_animation_start_) StepNativeAiAnimation(true);
  if (logical_width <= 0 && native_ai_width_ == 0) return;
  const HWND window = GetHandle();
  RECT outer{};
  GetWindowRect(window, &outer);
  const int current_width = outer.right - outer.left;
  const int client_width = GetClientArea().right;
  const UINT dpi = GetDpiForWindow(window);
  const int divider = std::max(1, MulDiv(1, dpi, 96));
  const int previous_ai = native_ai_width_;
  int existing_ai = 0;
  int change = 0;
  int target_left = outer.left;
  if (logical_width > 0) {
    const int requested = static_cast<int>(std::lround(logical_width * dpi / 96.0));
    if (web_pane_extended_) {
      existing_ai = std::clamp(native_base_client_width_ - web_pane_workspace_width_,
                               0, requested);
      native_base_client_width_ -= existing_ai;
      SetWebPaneExtended(false, 0);
    }
    MONITORINFO monitor{sizeof(monitor)};
    const bool can_grow = !IsZoomed(window) && GetMonitorInfo(
        MonitorFromWindow(window, MONITOR_DEFAULTTONEAREST), &monitor);
    const int free_width = can_grow
        ? std::max(0L, monitor.rcWork.right - monitor.rcWork.left - current_width) : 0;
    const int opening_width = ecjtu::PaneOpeningWidth(
        requested, free_width + existing_ai, MulDiv(320, dpi, 96), !can_grow);
    change = std::min(std::max(0, opening_width - existing_ai), free_width);
    const int min_browser = native_browser_ ? MulDiv(380, dpi, 96) + divider : 0;
    const int min_workspace = MulDiv(360, dpi, 96);
    const int usable = client_width + change - min_browser;
    native_ai_width_ = std::clamp(opening_width, 0, std::max(0, usable - min_workspace - divider));
    change = std::min(change, std::max(0, native_ai_width_ - existing_ai));
    native_ai_growth_ = change + existing_ai;
    native_pre_ai_pane_ = native_browser_ ? native_browser_width_ : 0;
    native_ai_start_client_ = client_width + change;
    native_ai_start_width_ = native_ai_width_;
    native_ai_original_left_ = outer.left;
    if (can_grow && change > 0) {
      target_left = std::clamp(outer.left, monitor.rcWork.left,
                              monitor.rcWork.right - current_width - change);
    }
    native_ai_expanded_left_ = target_left;
    const int remaining_workspace =
        client_width + change - native_ai_width_ - min_browser - divider;
    native_base_client_width_ = native_browser_
        ? std::min(native_base_client_width_, remaining_workspace)
        : remaining_workspace;
  } else {
    if (!IsZoomed(window)) {
      change = -std::min(native_ai_width_, native_ai_growth_);
      if (outer.left == native_ai_expanded_left_) target_left = native_ai_original_left_;
    }
    native_ai_restore_pane_ = native_browser_width_;
    if (native_browser_ && native_pre_ai_pane_ > 0) {
      const int available = client_width - native_ai_width_ - divider;
      const int restored = client_width + change - divider;
      const bool resized = client_width != native_ai_start_client_ ||
          native_browser_width_ != native_ai_start_pane_ || native_ai_width_ != native_ai_start_width_;
      const int desired = resized && available > 0
          ? MulDiv(native_browser_width_, restored, available) : native_pre_ai_pane_;
      native_ai_restore_pane_ = ecjtu::PaneClampWidth(
          desired, client_width + change, MulDiv(360, dpi, 96), divider);
    }
    if (native_browser_slot_) {
      native_ai_animation_closing_ = true;
      native_ai_animation_from_ = outer;
      native_ai_animation_to_ = {target_left, outer.top,
                                target_left + current_width + change, outer.bottom};
      native_ai_visual_width_ = native_ai_width_;
      native_ai_animation_start_ = PaneAnimationTime();
      StartPaneAnimationClock();
      StepNativeAiAnimation();
      return;
    }
    native_ai_width_ = 0;
  }
  const int next_client = client_width + change;
  const bool animate_open = logical_width > 0 &&
      native_browser_slot_ && native_ai_width_ > 0;
  if (animate_open) {
    native_ai_visual_width_ = 0;
  }
  native_ai_resizing_ = true;
  if (native_browser_) {
    native_base_outer_width_ += native_ai_width_ - previous_ai - existing_ai;
    native_browser_width_ = std::max(0, next_client - native_ai_width_ -
                                            native_base_client_width_ - divider);
    if (logical_width > 0) native_ai_start_pane_ = native_browser_width_;
    else native_browser_width_ = native_ai_restore_pane_;
    if (!animate_open && change >= 0) LayoutNativeBrowser(next_client);
  }
  if (change && !animate_open) {
    SetWindowPos(window, nullptr, target_left, outer.top,
                 current_width + change, outer.bottom - outer.top,
                 SWP_NOACTIVATE | SWP_NOZORDER);
  }
  if (animate_open) {
    native_ai_animation_from_ = outer;
    native_ai_animation_to_ = {target_left, outer.top,
                              target_left + current_width + change, outer.bottom};
    native_ai_animation_start_ = PaneAnimationTime();
    StartPaneAnimationClock();
    StepNativeAiAnimation();
  }
  if (native_browser_ && change < 0) LayoutNativeBrowser();
  native_ai_resizing_ = false;
  NotifyClientViewport();
}

void FlutterWindow::StepNativeAiAnimation(bool finish) {
  if (!native_ai_animation_start_) return;
  const double elapsed = static_cast<double>(PaneAnimationTime() - native_ai_animation_start_);
  const double linear = finish ? 1.0 : std::min(1.0, elapsed / kPaneSlideMilliseconds);
  const double progress = PaneSlideProgress(linear);
  const auto& from = native_ai_animation_from_;
  const auto& to = native_ai_animation_to_;
  const int left = static_cast<int>(std::lround(from.left + (to.left - from.left) * progress));
  const int from_width = from.right - from.left;
  const int to_width = to.right - to.left;
  const int width = static_cast<int>(std::lround(from_width + (to_width - from_width) * progress));
  if (native_ai_visual_width_ >= 0) {
    native_ai_visual_width_ = static_cast<int>(std::lround(native_ai_width_ *
        (native_ai_animation_closing_ ? 1.0 - progress : progress)));
  }
  RECT current{};
  GetWindowRect(GetHandle(), &current);
  if (native_browser_slot_) {
    const int non_client = current.right - current.left - GetClientArea().right;
    native_workspace_backing_width_ = std::max(from_width, to_width) - non_client;
  }
  native_ai_resizing_ = true;
  if (current.left != left || current.right - current.left != width) {
    SetWindowPos(GetHandle(), nullptr, left, current.top, width, current.bottom - current.top,
                 SWP_NOACTIVATE | SWP_NOZORDER);
  }
  if (linear < 1.0) {
    LayoutNativeBrowser();
    native_ai_resizing_ = false;
    NotifyClientViewport();
    return;
  }
  native_ai_animation_start_ = 0;
  native_workspace_backing_width_ = 0;
  native_ai_visual_width_ = -1;
  const bool closing = std::exchange(native_ai_animation_closing_, false);
  if (closing) {
    if (native_browser_) {
      native_browser_width_ = native_ai_restore_pane_;
      const int divider = std::max(1, MulDiv(1, GetDpiForWindow(GetHandle()), 96));
      native_base_client_width_ = std::max(0, static_cast<int>(GetClientArea().right) -
                                            native_browser_width_ - divider);
      native_base_outer_width_ = width - native_browser_width_ - divider;
    }
    native_ai_width_ = 0;
    if (!native_browser_) native_workspace_viewport_width_ = 0;
  }
  LayoutNativeBrowser();
  native_ai_resizing_ = false;
  NotifyClientViewport();
  PostAfterFlutterFrame(kPaneLayoutPresented);
}

void FlutterWindow::ResizeNativeAiDivider(int cursor_x, bool move_workspace_boundary) {
  if (!native_ai_width_ || native_animation_running_ ||
      native_ai_animation_start_) return;
  const UINT dpi = GetDpiForWindow(GetHandle());
  const int client = GetClientArea().right;
  const int divider = std::max(1, MulDiv(1, dpi, 96));
  const int retained = move_workspace_boundary
      ? native_browser_width_ + divider + MulDiv(360, dpi, 96)
      : native_browser_
      ? native_base_client_width_ + divider + MulDiv(380, dpi, 96)
      : MulDiv(360, dpi, 96);
  const int maximum = client - retained;
  if (maximum < MulDiv(320, dpi, 96)) return;
  const int requested = move_workspace_boundary
      ? client - native_browser_width_ - divider - cursor_x
      : native_ai_before_browser_ && native_browser_ ? cursor_x - native_base_client_width_
                                                   : client - cursor_x;
  const int next = std::clamp(requested, MulDiv(320, dpi, 96), maximum);
  if (next == native_ai_width_) return;
  if (move_workspace_boundary) {
    native_base_client_width_ += native_ai_width_ - next;
  } else if (native_browser_) {
    native_base_outer_width_ += next - native_ai_width_;
    native_browser_width_ = client - native_base_client_width_ - divider - next;
  }
  native_ai_width_ = next;
  native_ai_resizing_ = true;
  LayoutNativeBrowser();
  native_ai_resizing_ = false;
  NotifyClientViewport();
}

void FlutterWindow::AddTrayIcon() {
  if (tray_registered_ || exit_requested_) return;
  if (!primary_) {
    if (!standalone_browser_ || standby_owner_ || !IsWindowVisible(GetHandle()) ||
        GetPropW(GetHandle(), L"HuazhuBrowserCloseAccepted")) return;
    if (!browser_tray_mutex_) {
      browser_tray_mutex_ = CreateMutexW(nullptr, FALSE,
          L"Local\\" ECJTU_RUNNER_WINDOW_CLASS L".BrowserTray");
      if (!browser_tray_mutex_) return;
    }
    const DWORD status = WaitForSingleObject(browser_tray_mutex_, 0);
    if (status != WAIT_OBJECT_0 && status != WAIT_ABANDONED) return;
  }
  NOTIFYICONDATA data{};
  data.cbSize = sizeof(data); data.hWnd = GetHandle(); data.uID = primary_ ? 1 : 2;
  data.uFlags = NIF_MESSAGE | NIF_ICON | NIF_TIP;
  data.uCallbackMessage = kTrayMessage;
  data.hIcon = LoadIcon(GetModuleHandle(nullptr),
      MAKEINTRESOURCE(primary_ ? IDI_APP_ICON : IDI_HUAZHU_BROWSER));
#if defined(ECJTU_DEV_EDITION)
  wcscpy_s(data.szTip, primary_ ? L"华助-HuaZhuPro·开发版" : L"华助浏览器·开发版");
#elif defined(ECJTU_TEST_EDITION)
  wcscpy_s(data.szTip, primary_ ? L"华助-HuaZhuPro·测试版" : L"华助浏览器·测试版");
#else
  wcscpy_s(data.szTip, primary_ ? L"华助-HuaZhu" : L"华助浏览器");
#endif
  tray_registered_ = Shell_NotifyIcon(NIM_ADD, &data) != FALSE;
  if (!tray_registered_ && browser_tray_mutex_) ReleaseMutex(browser_tray_mutex_);
}

void FlutterWindow::RemoveTrayIcon() {
  if (!std::exchange(tray_registered_, false)) return;
  NOTIFYICONDATA data{};
  data.cbSize = sizeof(data); data.hWnd = GetHandle(); data.uID = primary_ ? 1 : 2;
  Shell_NotifyIcon(NIM_DELETE, &data);
  if (browser_tray_mutex_) ReleaseMutex(browser_tray_mutex_);
}

void FlutterWindow::OpenWindow() {
  if (exit_requested_) return;
  ShowWindow(GetHandle(), IsIconic(GetHandle()) ? SW_RESTORE : SW_SHOW);
  SetForegroundWindow(GetHandle());
}

bool FlutterWindow::SetWindowTheme(bool dark, bool refresh_material) {
  const HWND window = GetHandle();
  if (window == nullptr) return false;
  const bool first_configuration = !window_theme_configured_;
  window_theme_configured_ = true;
  if (first_configuration || window_theme_dark_ != dark) {
    SetPropW(window, L"HuaZhuAppBrightness", reinterpret_cast<HANDLE>(static_cast<INT_PTR>(dark ? 2 : 1)));
    EnumWindows([](HWND target, LPARAM) -> BOOL {
      if (ecjtu::browser::IsBrowserWindow(target))
        PostMessageW(target, ecjtu::browser::kBrowserThemeChanged, 0, 0);
      return TRUE;
    }, 0);
  }
  window_theme_dark_ = dark;
  if (native_browser_) {
    PostMessageW(native_browser_, ecjtu::browser::kBrowserThemeChanged, dark,
                 reinterpret_cast<LPARAM>(window));
  }
  if (standalone_browser_ && browser_color_scheme_ == 0) {
    UpdateTheme(window);
  } else {
    BOOL dark_mode = standalone_browser_ && browser_color_scheme_ > 0
        ? browser_color_scheme_ == 2 : dark;
    DwmSetWindowAttribute(window, 20, &dark_mode, sizeof(dark_mode));
  }
  // Changing brightness does not change the DWM material. Recreating it also
  // forces a non-client layout and a Flutter surface resize on every toggle.
  if (!first_configuration && !refresh_material) return window_backdrop_applied_;
  HIGHCONTRAST high_contrast{sizeof(HIGHCONTRAST)};
  SystemParametersInfo(SPI_GETHIGHCONTRAST, sizeof(high_contrast),
                       &high_contrast, 0);
  DWORD transparency = 1;
  DWORD size = sizeof(transparency);
  RegGetValueW(HKEY_CURRENT_USER,
      L"Software\\Microsoft\\Windows\\CurrentVersion\\Themes\\Personalize",
      L"EnableTransparency", RRF_RT_REG_DWORD, nullptr, &transparency, &size);
  BOOL composition = FALSE;
  DwmIsCompositionEnabled(&composition);
  bool backdrop_applied = false;
  if (!native_browser_slot_ && composition && transparency != 0 &&
      !(high_contrast.dwFlags & HCF_HIGHCONTRASTON) &&
      !GetSystemMetrics(SM_REMOTESESSION)) {
    // System Acrylic is composed by DWM; Flutter paints the content opaque.
    const int backdrop = 3;
    if (SUCCEEDED(DwmSetWindowAttribute(window, 38, &backdrop, sizeof(backdrop)))) {
      const MARGINS glass{-1, -1, -1, -1};
      backdrop_applied = SUCCEEDED(DwmExtendFrameIntoClientArea(window, &glass));
    }
  }
  if (!backdrop_applied) DisableWindowBackdrop(window, true);
  const bool material_changed = window_backdrop_applied_ != backdrop_applied;
  window_backdrop_applied_ = backdrop_applied;
  const COLORREF border = 0xFFFFFFFE;
  DwmSetWindowAttribute(window, 34, &border, sizeof(border));
  if (first_configuration || material_changed) {
    SetWindowPos(window, nullptr, 0, 0, 0, 0,
                 SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER | SWP_FRAMECHANGED);
  }
  return backdrop_applied;
}

void FlutterWindow::NotifyBrowserAttached(bool attached) {
  if (!close_channel_) return;
  close_channel_->InvokeMethod(
      "browserAttached",
      std::make_unique<flutter::EncodableValue>(attached));
}

double FlutterWindow::SetWebPaneExtended(bool extended, double pane_width) {
  const HWND window = GetHandle();
  if (window == nullptr) return 0.0;
  UINT dpi = GetDpiForWindow(window);
  if (dpi == 0) dpi = 96;
  const double scale = dpi / 96.0;
  if (extended == web_pane_extended_) {
    RECT client{};
    GetClientRect(window, &client);
    return web_pane_extended_
        ? std::max(0.0, web_pane_base_width_ / scale)
        : (client.right - client.left) / scale;
  }

  if (!extended) {
    web_pane_extended_ = false;
    web_pane_ai_only_ = false;
    web_pane_base_width_ = 0;
    web_pane_workspace_width_ = 0;
    web_pane_pane_width_ = 0;
    web_pane_resize_pane_width_ = 0;
    web_pane_resize_left_ = false;
    web_pane_manually_resized_ = false;
    web_pane_sizing_ = false;
    web_pane_was_maximized_ = false;
    web_pane_base_rect_ = {};
    return 0.0;
  }

  web_pane_previous_placement_.length = sizeof(WINDOWPLACEMENT);
  if (!GetWindowPlacement(window, &web_pane_previous_placement_)) return 0.0;
  web_pane_was_maximized_ = IsZoomed(window);

  RECT current{};
  if (!GetWindowRect(window, &current)) return 0.0;
  web_pane_base_rect_ = web_pane_was_maximized_
      ? web_pane_previous_placement_.rcNormalPosition
      : current;
  web_pane_base_width_ = web_pane_base_rect_.right - web_pane_base_rect_.left;
  web_pane_extended_ = true;
  RECT client{};
  GetClientRect(window, &client);
  web_pane_workspace_width_ = client.right - client.left;
  web_pane_pane_width_ = 0;
  const double original_width = (client.right - client.left) / scale;
  MONITORINFO monitor{sizeof(MONITORINFO)};
  if (!GetMonitorInfo(MonitorFromWindow(window, MONITOR_DEFAULTTONEAREST), &monitor)) {
    return original_width;
  }
  const int non_client = (current.right - current.left) - (client.right - client.left);
  const double available_width = web_pane_was_maximized_ ? original_width :
      (monitor.rcWork.right - monitor.rcWork.left - non_client) / scale;
  return std::max(0.0, std::min(original_width, available_width - pane_width - 1.0));
}

void FlutterWindow::SetWebPaneWorkspaceWidth(double workspace_width) {
  const HWND window = GetHandle();
  if (window == nullptr || !web_pane_extended_) return;
  UINT dpi = GetDpiForWindow(window);
  if (dpi == 0) dpi = 96;
  const double scale = dpi / 96.0;
  RECT client{};
  GetClientRect(window, &client);
  const int divider_width =
      std::max(1, static_cast<int>(std::lround(scale)));
  const int total = client.right - client.left;
  web_pane_workspace_width_ = std::clamp(
      static_cast<int>(std::lround(workspace_width * scale)), 0, total);
  web_pane_pane_width_ =
      std::max(0, total - web_pane_workspace_width_ - divider_width);
}

RECT FlutterWindow::FlutterClientArea() {
  RECT client{};
  if (const HWND child = GetChildContent(); child != nullptr) {
    GetClientRect(child, &client);
  }
  return client;
}

static RECT BrowserSurfaceBounds(HWND window, RECT client, RECT surface,
                                 bool standalone) {
  client.right = std::max(client.right, surface.right);
  client.bottom = std::max(client.bottom, surface.bottom);
  MONITORINFO info{sizeof(info)};
  if (GetMonitorInfoW(MonitorFromWindow(window, MONITOR_DEFAULTTONEAREST), &info)) {
    const RECT& bounds = standalone ? info.rcMonitor : info.rcWork;
    // A layered Flutter child can stretch its previous frame while ANGLE
    // replaces the swap chain. Allocate the horizontal drag margin before
    // showing the workspace, including the area behind a vertical taskbar.
    const LONG margin = standalone ? 0 : MulDiv(512, GetDpiForWindow(window), 96);
    client.right = std::max(client.right,
        info.rcMonitor.right - info.rcMonitor.left + margin);
    client.bottom = std::max(client.bottom, bounds.bottom - bounds.top);
  }
  return client;
}

void FlutterWindow::UpdateFlutterViewport(WPARAM size_type) {
  const HWND window = GetHandle();
  const RECT client = GetClientArea();
  const LPARAM size = MAKELPARAM(client.right, client.bottom);
  if (native_browser_slot_) {
    RECT bounds = BrowserSurfaceBounds(window, client, FlutterClientArea(),
                                       standalone_browser_);
    if (browser_fullscreen_) workspace_surface_inset_ = 0;
    workspace_surface_inset_ = std::min<int>(workspace_surface_inset_,
                                            bounds.right - client.right);
    SetChildContentBounds(-workspace_surface_inset_, 0, bounds.right, bounds.bottom);
  } else {
    Win32Window::MessageHandler(window, WM_SIZE, size_type, size);
  }
  if (flutter_controller_) {
    flutter_controller_->HandleTopLevelWindowProc(window, WM_SIZE, size_type,
                                                   size);
  }
  NotifyClientViewport();
}

void FlutterWindow::NotifyClientViewport() {
  if (!web_pane_channel_ || IsIconic(GetHandle())) return;
  const RECT client = FlutterClientArea();
  if (client.right <= 0 || client.bottom <= 0) return;
  const UINT dpi = GetDpiForWindow(GetHandle());
  const double scale = (dpi == 0 ? 96 : dpi) / 96.0;
  const auto visible = GetClientArea();
  flutter::EncodableMap viewport{
    {flutter::EncodableValue("width"), flutter::EncodableValue((standalone_browser_ ? visible.right : client.right) / scale)},
    {flutter::EncodableValue("height"), flutter::EncodableValue(
        (native_browser_slot_ ? visible.bottom : client.bottom) / scale)}};
  const bool workbench_surface =
      native_browser_ && GetPropW(native_browser_, L"HuazhuWorkbenchSurface");
  if (browser_fullscreen_) {
    viewport[flutter::EncodableValue("browserFullscreen")] = flutter::EncodableValue(true);
  }
  if (native_browser_slot_ &&
      (workbench_surface ||
       (native_browser_ && composited_page_texture_ && composited_page_visible_)) &&
      !composited_browser_requires_native_ && composited_browser_layout_width_ > 0) {
    const auto& frame = composited_browser_frame_;
    using V = flutter::EncodableValue;
    viewport[V("compositedBrowserBounds")] = V(flutter::EncodableList{
        V(frame.left / scale), V(frame.top / scale),
        V((frame.right - frame.left) / scale), V((frame.bottom - frame.top) / scale),
        V(composited_browser_layout_width_ / scale),
        V(browser_fullscreen_ ? 0.0 : MulDiv(1, dpi, 96) / scale)});
  }
  if (native_workspace_viewport_width_ > 0) {
    viewport[flutter::EncodableValue("nativeWorkspaceWidth")] =
        flutter::EncodableValue(native_workspace_viewport_width_ / scale);
  }
  if (workspace_surface_inset_)
    viewport[flutter::EncodableValue("clientInset")] =
        flutter::EncodableValue(workspace_surface_inset_ / scale);
  const int outer_client = visible.right;
  if (native_ai_width_ > 0) {
    viewport[flutter::EncodableValue("nativeAiWidth")] =
        flutter::EncodableValue(native_ai_width_ / scale);
    const int outer_delta =
        (native_ai_animation_to_.right - native_ai_animation_to_.left) -
        (native_ai_animation_from_.right - native_ai_animation_from_.left);
    const bool clip_at_window_edge = native_ai_animation_start_ &&
        (!native_browser_ || !native_ai_before_browser_) &&
        std::abs(outer_delta) == native_ai_width_;
    const int reveal = native_ai_visual_width_ >= 0 && !clip_at_window_edge
        ? native_ai_visual_width_ : native_ai_width_;
    viewport[flutter::EncodableValue("nativeAiLeft")] =
        flutter::EncodableValue(native_ai_left_ / scale);
    viewport[flutter::EncodableValue("nativeAiRevealWidth")] =
        flutter::EncodableValue(reveal / scale);
  }
  if (flutter_browser_divider_x_ >= 0 && native_browser_ && !native_animation_running_)
    viewport[flutter::EncodableValue("browserDivider")] =
        flutter::EncodableValue(flutter_browser_divider_x_ / scale);
  if (flutter_ai_divider_x_ >= 0 && native_ai_width_ > 0 && !native_animation_running_)
    viewport[flutter::EncodableValue("aiDivider")] =
        flutter::EncodableValue(flutter_ai_divider_x_ / scale);
  if (native_workspace_live_resize_ || native_splitter_dragging_)
    viewport[flutter::EncodableValue("sizingWindow")] = flutter::EncodableValue(true);
  // The parent HWND clips the reveal. Paint ahead on the existing surface
  // without moving the caption controls outside the visible client.
  if ((native_animation_running_ || native_ai_animation_start_) &&
      native_workspace_backing_width_ > outer_client) {
    const int capacity = static_cast<int>(client.right) - workspace_surface_inset_;
    viewport[flutter::EncodableValue("paintWidth")] = flutter::EncodableValue(
        std::min(capacity, native_workspace_backing_width_) / scale);
  }
  const int visible_width = outer_client;
  if (native_browser_slot_ || visible_width < client.right) {
    viewport[flutter::EncodableValue("visibleWidth")] =
        flutter::EncodableValue(visible_width / scale);
  }
  if (web_pane_extended_ && web_pane_resize_pane_width_ > 0) {
    viewport[flutter::EncodableValue("workspaceWidth")] =
        flutter::EncodableValue(web_pane_workspace_width_ / scale);
    if (web_pane_resize_left_) {
      viewport[flutter::EncodableValue("fixedPaneWidth")] =
          flutter::EncodableValue(web_pane_resize_pane_width_ / scale);
    }
  }
  if (last_client_viewport_ == viewport) return;
  last_client_viewport_ = viewport;
  web_pane_channel_->InvokeMethod("clientViewportChanged",
    std::make_unique<flutter::EncodableValue>(std::move(viewport)));
}

void FlutterWindow::PostAfterFlutterFrame(UINT message, WPARAM value) {
  if (!flutter_controller_) return;
  for (auto& pending : after_flutter_frame_) {
    if (pending.first == message) {
      pending.second = value;
      return;
    }
  }
  const bool callback_armed = !after_flutter_frame_.empty();
  after_flutter_frame_.emplace_back(message, value);
  if (callback_armed) return;

  // Flutter exposes one callback slot for the engine. A second registration
  // can overwrite it before the platform task from the first frame runs.
  flutter_controller_->engine()->SetNextFrameCallback([this] {
    const auto pending = std::exchange(after_flutter_frame_, {});
    for (const auto& [message, value] : pending)
      PostMessageW(GetHandle(), message, value, 0);
  });
  flutter_controller_->ForceRedraw();
}

void FlutterWindow::InitializeCompositedBrowser() {
  if (!native_browser_slot_ || !flutter_controller_ ||
      !ecjtu::browser::BrowserTextureCompositionEnabled()) return;
  auto* engine = flutter_controller_->engine();
  composited_browser_registrar_ = std::make_unique<flutter::PluginRegistrar>(
      engine->GetRegistrarForPlugin("EcjtuCompositedBrowser"));
  composited_browser_channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      engine->messenger(), "ecjtu/composited_browser_chrome",
      &flutter::StandardMethodCodec::GetInstance());
  composited_browser_channel_->SetMethodCallHandler([this](const auto& call, auto result) {
    using V = flutter::EncodableValue;
    const auto& method = call.method_name();
    const auto schedule_browser_reveal = [this] {
      if (!composited_page_visible_ || !native_browser_ || composited_browser_visible_ ||
          !flutter_controller_) return;
      PostAfterFlutterFrame(kCompositedBrowserFrameDrawn,
                            reinterpret_cast<WPARAM>(native_browser_));
    };
    if (method == "ready") {
      if (native_browser_ && GetPropW(native_browser_, L"HuazhuWorkbenchSurface") &&
          !composited_page_visible_) {
        PostMessageW(native_browser_, ecjtu::browser::kBrowserPaneAttached,
                     reinterpret_cast<WPARAM>(GetHandle()), 0);
      }
      result->Success(V(last_composited_browser_state_));
    } else if (method == "pageFramePresented") {
      int64_t presented_id = -1;
      if (const auto* wide_id = std::get_if<int64_t>(call.arguments()))
        presented_id = *wide_id;
      else if (const auto* narrow_id = std::get_if<int32_t>(call.arguments()))
        presented_id = *narrow_id;
      if (composited_page_texture_ && presented_id >= 0) {
        composited_page_texture_->ConfirmPresented(presented_id);
        if (presented_id == composited_page_texture_->id() && native_browser_ &&
            GetPropW(native_browser_, L"HuazhuWorkbenchSurface")) {
          schedule_browser_reveal();
        }
      }
      result->Success();
    } else if (method == "standaloneReady") {
      if (standalone_browser_ && standalone_show_after_attach_) {
        standalone_show_after_attach_ = false;
        PostAfterFlutterFrame(kShowInitialFlutterWindow);
      }
      result->Success();
    } else if (method == "firstFrame") {
      schedule_browser_reveal();
      result->Success();
    } else if (method == "height") {
      const auto* height = std::get_if<double>(call.arguments());
      if (height && *height > 0 && *height <= 256) {
        const HWND host = GetHandle();
        const auto height_dips = static_cast<int>(std::lround(*height));
        if (SetPropW(host, ecjtu::browser::kBrowserToolbarHeightProperty,
                     reinterpret_cast<HANDLE>(static_cast<INT_PTR>(height_dips))) &&
            native_browser_ && native_browser_backing_size_.cx > 0 &&
            native_browser_backing_size_.cy > 0 &&
            GetPropW(native_browser_, L"HuazhuWorkbenchSurface")) {
          if (GetPropW(native_browser_, ecjtu::browser::kBrowserDirectViewportProperty))
            LayoutNativeBrowser();
          PostMessageW(native_browser_, ecjtu::browser::kSetBrowserPaneBounds, 0,
              ecjtu::browser::PackBrowserGeometry(native_browser_backing_size_.cx,
                                                   native_browser_backing_size_.cy));
        }
      }
      result->Success();
    } else if (method == "popup" || method == "submenu") {
      std::optional<RECT> bounds;
      int token = 0;
      if (const auto* fields =
              std::get_if<flutter::EncodableMap>(call.arguments())) {
        const auto number = [fields](const char* key) {
          const auto it = fields->find(V(key));
          return it == fields->end() ? nullptr : std::get_if<double>(&it->second);
        };
        if (const auto it = fields->find(V("token")); it != fields->end()) {
          if (const auto* id = std::get_if<int32_t>(&it->second)) token = *id;
        }
        const auto* left = number("left");
        const auto* top = number("top");
        const auto* right = number("right");
        const auto* bottom = number("bottom");
        if (left && top && right && bottom && std::isfinite(*left) &&
            std::isfinite(*top) && std::isfinite(*right) && std::isfinite(*bottom)) {
          const double dpi = GetDpiForWindow(GetHandle()) / 96.0;
          const auto to_pixels = [dpi](double value) {
            return std::clamp(value * dpi, -32767.0, 32767.0);
          };
          bounds = RECT{
              static_cast<LONG>(std::floor(to_pixels(*left))),
              static_cast<LONG>(std::floor(to_pixels(*top))),
              static_cast<LONG>(std::ceil(to_pixels(*right))),
              static_cast<LONG>(std::ceil(to_pixels(*bottom)))};
          OffsetRect(&*bounds, -workspace_surface_inset_, 0);
        }
      }
      if (method == "submenu") {
        if (bounds && browser_popup_bounds_) browser_submenus_[token] = *bounds;
        else browser_submenus_.erase(token);
      } else {
        ++popup_revision_;
        if (popup_ready_) popup_ready_->Success();
        popup_ready_.reset();
        pending_popup_bounds_ = bounds;
        if ((bounds || browser_popup_bounds_) && flutter_controller_ && native_browser_slot_ && native_browser_ &&
            GetPropW(native_browser_, ecjtu::browser::kBrowserDirectViewportProperty)) {
          popup_ready_ = std::move(result);
          PostAfterFlutterFrame(kBrowserPopupDrawn, popup_revision_);
          return;
        }
        browser_popup_bounds_ = bounds;
        if (!bounds) browser_submenus_.clear();
      }
      if (bounds) PostAfterFlutterFrame(kBrowserPopupDrawn, popup_revision_);
      else UpdateDirectBrowserPopupRegion();
      result->Success();
    } else if (method == "standaloneTabOrigin") {
      const auto* values = std::get_if<flutter::EncodableList>(call.arguments());
      if (standalone_browser_ && values && values->size() == 2) {
        const auto* x = std::get_if<double>(&(*values)[0]);
        const auto* y = std::get_if<double>(&(*values)[1]);
        if (x && y && *x >= 0 && *x < 512 && *y >= 0 && *y < 128) {
          standalone_tab_origin_ = {std::lround(*x), std::lround(*y)};
        }
      }
      result->Success();
    } else if (method == "focusAddress") {
      if (flutter_controller_ && GetForegroundWindow() == GetHandle()) {
        SetFocus(flutter_controller_->view()->GetNativeWindow());
      }
      result->Success();
    } else if (method == "pageFocus") {
      const auto* focus = std::get_if<bool>(call.arguments());
      composited_browser_input_focused_ = focus && *focus;
      if (composited_browser_window_) {
        PostMessageW(composited_browser_window_, ecjtu::browser::kBrowserCompositedPointer,
            static_cast<WPARAM>(ecjtu::browser::BrowserPointerPhase::kFocus),
            composited_browser_input_focused_);
      }
      result->Success();
    } else if (method == "action") {
      const auto* action = std::get_if<flutter::EncodableMap>(call.arguments());
      if (!action) {
        result->NotImplemented();
        return;
      }
      const auto name = action->find(V("name"));
      const auto* command = name == action->end() ? nullptr
                                                 : std::get_if<std::string>(&name->second);
      const HWND window = GetHandle();
      if (standalone_browser_ && command &&
          (*command == "dragWindow" || *command == "dragTabStrip")) {
        POINT cursor{};
        ReleaseCapture();
        if (GetCursorPos(&cursor) && (GetAsyncKeyState(VK_LBUTTON) & 0x8000)) {
          dragging_single_tab_ = *command == "dragTabStrip";
          PostMessageW(window, WM_NCLBUTTONDOWN, HTCAPTION,
                       MAKELPARAM(cursor.x, cursor.y));
        }
      } else if (standalone_browser_ && command && *command == "toggleTopmost") {
        const bool topmost = (GetWindowLongPtrW(window, GWL_EXSTYLE) & WS_EX_TOPMOST) != 0;
        SetWindowPos(window, topmost ? HWND_NOTOPMOST : HWND_TOPMOST, 0, 0, 0, 0,
                     SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE);
        PublishCompositedBrowserState();
      } else if (standalone_browser_ && command && *command == "minimize") {
        ShowWindow(window, SW_MINIMIZE);
      } else if (standalone_browser_ && command && *command == "maximize") {
        ShowWindow(window, IsZoomed(window) ? SW_RESTORE : SW_MAXIMIZE);
      } else if (standalone_browser_ && command && *command == "closeWindow") {
        PostMessageW(window, WM_CLOSE, 0, 0);
      } else {
        SendCompositedBrowserAction(*action);
      }
      result->Success();
    } else if (method == "dismissToolbarMenu") {
      SendCompositedBrowserAction({{V("name"), V("dismissToolbarMenu")}});
      result->Success();
    } else if (method == "showToolbarMenu" || method == "browserSearchEngine" || method == "browserHistory" || method == "popupBackdrop" ||
               method == "browserDownloads" || method == "browserSuggestions") {
      const int id = ++next_composited_query_;
      const auto* args = call.arguments();
      auto payload = flutter::StandardMessageCodec::GetInstance().EncodeMessage(
          V(flutter::EncodableMap{{V("id"), V(id)}, {V("method"), V(method)},
                                 {V("args"), args ? *args : V()}}));
      if (!payload || !composited_browser_window_) {
        if (method == "showToolbarMenu") result->NotImplemented();
        else result->Success();
        return;
      }
      composited_queries_.emplace(id, std::move(result));
      auto* query = new BrowserQuery{composited_browser_window_, GetHandle(),
          native_browser_, browser_profile_claim_, id, method == "showToolbarMenu",
          std::move(payload)};
      if (!TrySubmitThreadpoolCallback(DispatchBrowserQuery, query, nullptr)) {
        delete query;
        auto pending = composited_queries_.extract(id);
        if (method == "showToolbarMenu") pending.mapped()->NotImplemented();
        else pending.mapped()->Success();
      }
    } else {
      result->Success();
    }
  });
  Microsoft::WRL::ComPtr<IDXGIAdapter> browser_adapter;
  DXGI_ADAPTER_DESC browser_adapter_desc{};
  if (engine->GetGraphicsAdapter(browser_adapter.GetAddressOf()) &&
      SUCCEEDED(browser_adapter->GetDesc(&browser_adapter_desc))) {
    const LUID luid = browser_adapter_desc.AdapterLuid;
    if (standby_owner_) ecjtu::browser::BrowserGraphicsDevice(browser_adapter.Get());
    SetPropW(GetHandle(), L"HuazhuWorkbenchAdapter",
             reinterpret_cast<HANDLE>(ecjtu::browser::PackBrowserGeometry(
                 luid.HighPart, static_cast<LONG>(luid.LowPart))));
  }
  SetPropW(GetHandle(), ecjtu::browser::kBrowserTextureHostProperty,
           reinterpret_cast<HANDLE>(ecjtu::browser::kBrowserTextureHostAvailable));
}

void FlutterWindow::PrepareDetachedBrowser() {
  if (standalone_browser_ || browser_profile_claim_.empty() ||
      !composited_browser_channel_ || exit_requested_) return;
  if (standby_process_ &&
      WaitForSingleObject(standby_process_, 0) == WAIT_TIMEOUT) return;
  StopPreparingDetachedBrowser();

  wchar_t executable[32768]{};
  const DWORD length = GetModuleFileNameW(nullptr, executable, ARRAYSIZE(executable));
  if (!length || length >= ARRAYSIZE(executable)) return;
  const std::wstring path(executable, length);
  const std::wstring directory = path.substr(0, path.find_last_of(L"\\"));
  if (GetFileAttributesW((directory + L"\\browser\\HuazhuBrowser.exe").c_str()) ==
      INVALID_FILE_ATTRIBUTES) return;
  const auto owner = reinterpret_cast<uintptr_t>(GetHandle());
  const std::wstring token = browser_profile_claim_.substr(
      std::wstring_view(L"EcjtuBrowserProfile.").size());
  std::wstring arguments = L"\"" + path +
      L"\" --huazhu-browser-window --huazhu-standby=" + std::to_wstring(owner) +
      L" " + token;
  STARTUPINFOW startup{sizeof(startup)};
  PROCESS_INFORMATION process{};
  if (CreateProcessW(executable, &arguments[0], nullptr, nullptr, FALSE, 0,
                     nullptr, directory.c_str(), &startup, &process)) {
    CloseHandle(process.hThread);
    standby_process_ = process.hProcess;
  }
}

void FlutterWindow::StopPreparingDetachedBrowser() {
  if (!standby_process_) return;
  CloseHandle(std::exchange(standby_process_, nullptr));
}

void FlutterWindow::RevealDraggedBrowser(POINT grip, HWND source) {
  const HWND window = GetHandle();
  POINT cursor{};
  if (!GetCursorPos(&cursor)) {
    Show();
    FinishDetachedDrag();
    return;
  }
  const bool pressed = GetAsyncKeyState(VK_LBUTTON) < 0;
  if (!source) {
    const HWND foreground = GetForegroundWindow();
    if (ecjtu::browser::IsDevelopmentBrowserHost(foreground) &&
        GetPropW(foreground, browser_profile_claim_.c_str())) {
      source = foreground;
    }
  }
  const DWORD thread = GetCurrentThreadId();
  const DWORD source_thread = source ? GetWindowThreadProcessId(source, nullptr) : 0;
  if (pressed && source_thread && source_thread != thread &&
      AttachThreadInput(thread, source_thread, TRUE)) {
    detached_input_thread_ = source_thread;
  }
  SetCursor(LoadCursorW(nullptr, IDC_ARROW));
  detached_drag_raised_ = pressed && source &&
      !(GetWindowLongPtrW(window, GWL_EXSTYLE) & WS_EX_TOPMOST);
  const HWND order = detached_drag_raised_ ? HWND_TOPMOST : HWND_TOP;
  SIZE logical{1024, 740};
  if (source) {
    const auto source_dpi = GetDpiForWindow(source);
    const bool standalone = GetPropW(source, ecjtu::browser::kStandaloneBrowserHostProperty);
    RECT bounds{};
    bool has_bounds = false;
    if (standalone && IsZoomed(source)) {
      WINDOWPLACEMENT placement{sizeof(placement)};
      has_bounds = GetWindowPlacement(source, &placement);
      bounds = placement.rcNormalPosition;
    } else if (standalone || !IsZoomed(source)) {
      const HWND pane = reinterpret_cast<HWND>(
          GetPropW(source, ecjtu::browser::kBrowserAttachedPaneProperty));
      has_bounds = GetWindowRect(standalone ? source : pane, &bounds);
    }
    if (source_dpi && has_bounds &&
        bounds.right > bounds.left && bounds.bottom > bounds.top) {
      logical = {MulDiv(bounds.right - bounds.left, 96, source_dpi),
                 MulDiv(bounds.bottom - bounds.top, 96, source_dpi)};
    }
  }

  const auto anchor = [&](UINT dpi) {
    return POINT{
        cursor.x - MulDiv(grip.x + standalone_tab_origin_.x, dpi, 96),
        cursor.y - MulDiv(grip.y + standalone_tab_origin_.y, dpi, 96)};
  };
  const POINT initial = anchor(GetDpiForWindow(window));
  SetWindowPos(window, order, initial.x, initial.y, 0, 0,
               SWP_NOSIZE | SWP_NOACTIVATE);
  const UINT dpi = GetDpiForWindow(window);
  POINT origin = anchor(dpi);
  int width = MulDiv(logical.cx, dpi, 96);
  int height = MulDiv(logical.cy, dpi, 96);
  MONITORINFO monitor{sizeof(monitor)};
  if (GetMonitorInfoW(MonitorFromPoint(cursor, MONITOR_DEFAULTTONEAREST), &monitor)) {
    const auto& area = monitor.rcWork;
    const int min_size = MulDiv(360, dpi, 96);
    const int avail_width = area.right - area.left;
    const int avail_height = area.bottom - area.top;
    width = std::clamp(width, std::min(min_size, avail_width), avail_width);
    height = std::clamp(height, std::min(min_size, avail_height), avail_height);
    if (!pressed) {
      origin.x = std::clamp(origin.x, area.left, area.right - width);
      origin.y = std::clamp(origin.y, area.top, area.bottom - height);
    }
  }
  SetWindowPos(window, order, origin.x, origin.y, width, height,
               SWP_NOACTIVATE | SWP_SHOWWINDOW);
  BringWindowToTop(window);
  SetForegroundWindow(window);
  RECT bounds{};
  if (pressed && GetAsyncKeyState(VK_LBUTTON) < 0 && GetWindowRect(window, &bounds)) {
    SetCapture(window);
    detached_move_offset_ = POINT{cursor.x - bounds.left, cursor.y - bounds.top};
    SetTimer(window, kDetachedFollowTimer, 10, nullptr);
    return;
  }
  FinishDetachedDrag();
}

void FlutterWindow::FinishDetachedDrag() {
  const HWND window = GetHandle();
  KillTimer(window, kDetachedFollowTimer);
  detached_move_offset_.reset();
  if (GetCapture() == window) ReleaseCapture();
  if (std::exchange(detached_drag_raised_, false)) {
    SetWindowPos(window, HWND_NOTOPMOST, 0, 0, 0, 0,
                 SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE);
  }
  PublishCompositedBrowserState();
  if (const DWORD thread = std::exchange(detached_input_thread_, 0)) {
    AttachThreadInput(GetCurrentThreadId(), thread, FALSE);
  }
  if (const HWND owner = std::exchange(detached_standby_parent_, nullptr)) {
    PostMessageW(owner, kPrepareDetachedBrowser, GetCurrentProcessId(), 0);
  }
}

bool FlutterWindow::SendCompositedBrowserAction(const flutter::EncodableMap& action) {
  if (!composited_browser_window_) return false;
  const auto name = action.find(flutter::EncodableValue("name"));
  const auto* command = name == action.end() ? nullptr : std::get_if<std::string>(&name->second);
  using ecjtu::browser::kBrowserTabCommands;
  if (command && native_browser_ && GetPropW(native_browser_, L"HuazhuWorkbenchSurface")) {
    const auto it = action.find(flutter::EncodableValue("tab"));
    const auto* tab = it == action.end() ? nullptr : std::get_if<int32_t>(&it->second);
    if (action.size() == (it == action.end() ? 1u : 2u) &&
        (it == action.end() || tab || it->second.IsNull())) {
      for (size_t i = 0; i < std::size(kBrowserTabCommands); ++i) {
        if (*command != kBrowserTabCommands[i]) continue;
        if ((*command == "selectTab" || *command == "closeTab") && (!tab || *tab <= 0))
          return false;
        return PostMessageW(composited_browser_window_, ecjtu::browser::kBrowserTabAction,
            ecjtu::browser::PackBrowserGeometry(HandleToLong(GetHandle()),
                                               static_cast<LONG>(i)),
            tab ? *tab : 0) != FALSE;
      }
    }
  }
  if (command && *command == "pagePointer") {
    using Phase = ecjtu::browser::BrowserPointerPhase;
    using V = flutter::EncodableValue;
    const auto read = [&action](const char* key) -> const V& {
      static const V missing;
      const auto value = action.find(V(key));
      return value == action.end() ? missing : value->second;
    };
    const auto* phase = std::get_if<std::string>(&read("phase"));
    const auto* x = std::get_if<double>(&read("x"));
    const auto* y = std::get_if<double>(&read("y"));
    if (!phase || !x || !y) return false;
    const auto kind = *phase == "move" ? Phase::kMove : *phase == "leave" ? Phase::kLeave :
        *phase == "down" ? Phase::kDown : *phase == "up" ? Phase::kUp : Phase::kScroll;
    const auto* buttons = std::get_if<int32_t>(&read("buttons"));
    const auto* changed = std::get_if<int32_t>(&read("changed"));
    const WORD state = (buttons ? *buttons & 7 : 0) |
        ((changed ? *changed & 7 : 0) << 3) |
        (GetKeyState(VK_SHIFT) < 0 ? 0x40 : 0) |
        (GetKeyState(VK_CONTROL) < 0 ? 0x80 : 0) |
        (GetKeyState(VK_MENU) < 0 ? 0x100 : 0);
    const auto* dx = std::get_if<double>(&read("dx"));
    const auto* dy = std::get_if<double>(&read("dy"));
    const auto coords = MAKELPARAM(std::lround(*x), std::lround(*y));
    int wheel_x = 0;
    int wheel_y = 0;
    if (kind == Phase::kScroll) {
      UINT lines = 3;
      SystemParametersInfoW(SPI_GETWHEELSCROLLLINES, 0, &lines, 0);
      if (lines == 0) return true;
      const double dpi_scale = GetDpiForWindow(GetHandle()) / 96.0;
      // Flutter reports logical pixels. CEF's Win32 wheel input expects native deltas.
      const double units_per_pixel = WHEEL_DELTA * dpi_scale / (lines * (100.0 / 3.0));
      const auto wheel_delta = [units_per_pixel](const double* delta) {
        return delta ? static_cast<int>(std::lround(std::clamp(
            *delta * units_per_pixel, -32768.0, 32767.0))) : 0;
      };
      wheel_x = wheel_delta(dx);
      wheel_y = wheel_delta(dy);
    }
    const auto deltas = MAKELPARAM(wheel_x, wheel_y);
    const WPARAM header = ecjtu::browser::PackBrowserGeometry(
        static_cast<LONG>(deltas), MAKELONG(static_cast<WORD>(kind), state));
    return PostMessageW(composited_browser_window_, ecjtu::browser::kBrowserCompositedPointer,
                        header, coords) != FALSE;
  }
  if (name != action.end() &&
      (name->second == flutter::EncodableValue("dragTab") ||
       name->second == flutter::EncodableValue("transfer") ||
       name->second == flutter::EncodableValue("extensionAction"))) {
    DWORD browser_process = 0;
    GetWindowThreadProcessId(composited_browser_window_, &browser_process);
    if (browser_process) AllowSetForegroundWindow(browser_process);
    if (name->second == flutter::EncodableValue("dragTab")) {
      using V = flutter::EncodableValue;
      const auto tab = action.find(V("tab"));
      const auto grip_x = action.find(V("gripX"));
      const auto grip_y = action.find(V("gripY"));
      const auto* id = tab == action.end() ? nullptr : std::get_if<int32_t>(&tab->second);
      const auto* x = grip_x == action.end() ? nullptr : std::get_if<double>(&grip_x->second);
      const auto* y = grip_y == action.end() ? nullptr : std::get_if<double>(&grip_y->second);
      if (!id) return false;
      if (x && y && std::isfinite(*x) && std::isfinite(*y)) {
        const POINT grip{std::lround(*x), std::lround(*y)};
        ReleaseCapture();
        return PostMessageW(composited_browser_window_, ecjtu::browser::kBrowserDragTab,
            ecjtu::browser::PackBrowserGeometry(HandleToLong(GetHandle()), *id),
            MAKELPARAM(grip.x, grip.y)) != FALSE;
      }
    }
  }
  const auto encoded = flutter::StandardMessageCodec::GetInstance().EncodeMessage(
      flutter::EncodableValue(action));
  if (!encoded) return false;
  const std::string_view bytes(reinterpret_cast<const char*>(encoded->data()), encoded->size());
  return ecjtu::browser::SendBrowserPayload(composited_browser_window_, GetHandle(),
      ecjtu::browser::kBrowserCompositedAction, bytes);
}

std::optional<LRESULT> FlutterWindow::ForwardCompositedBrowserInput(
    HWND view, UINT message, WPARAM wparam, LPARAM lparam) {
  if (!composited_browser_window_ || !composited_browser_input_focused_) return std::nullopt;
  using V = flutter::EncodableValue;
  switch (message) {
    case WM_KEYDOWN:
    case WM_KEYUP:
    case WM_CHAR:
    case WM_SYSKEYDOWN:
    case WM_SYSKEYUP:
    case WM_SYSCHAR:
      if (PostMessageW(composited_browser_window_, ecjtu::browser::kBrowserCompositedInput,
                       MAKEWPARAM(wparam, message), lparam)) return 0;
      return std::nullopt;
    case WM_IME_SETCONTEXT:
      return DefWindowProcW(view, message, wparam, lparam & ~ISC_SHOWUICOMPOSITIONWINDOW);
    case WM_IME_STARTCOMPOSITION:
      return 0;
    case WM_IME_ENDCOMPOSITION:
      SendCompositedBrowserAction({{V("name"), V("pageIme")}, {V("ended"), V(true)}});
      return 0;
    case WM_IME_COMPOSITION: {
      const HIMC context = ImmGetContext(view);
      if (!context) return std::nullopt;
      const auto text = [context](DWORD flag) {
        const LONG bytes = ImmGetCompositionStringW(context, flag, nullptr, 0);
        if (bytes <= 0) return std::string();
        std::wstring result(bytes / sizeof(wchar_t), L'\0');
        const LONG read = ImmGetCompositionStringW(context, flag, result.data(), bytes);
        return read == bytes ? Utf8FromUtf16(result.c_str()) : std::string();
      };
      flutter::EncodableMap action{{V("name"), V("pageIme")}};
      if (lparam & GCS_RESULTSTR) action[V("committed")] = V(text(GCS_RESULTSTR));
      if (lparam & GCS_COMPSTR) {
        action[V("composition")] = V(text(GCS_COMPSTR));
        action[V("caret")] = V(static_cast<int32_t>(
            std::max(0L, ImmGetCompositionStringW(context, GCS_CURSORPOS, nullptr, 0))));
      }
      ImmReleaseContext(view, context);
      SendCompositedBrowserAction(action);
      return 0;
    }
  }
  return std::nullopt;
}

void FlutterWindow::ReceiveCompositedFrame(bool popup, HANDLE handle, int tab,
                                          bool publish) {
  if (!composited_browser_registrar_ || !flutter_controller_) return;
  auto& texture = popup ? composited_popup_texture_ : composited_page_texture_;
  if (!handle) {
    if (popup && composited_popup_tab_ == tab &&
        std::exchange(composited_popup_visible_, false) && publish)
      PublishCompositedBrowserState();
    return;
  }
  if (!texture) {
    Microsoft::WRL::ComPtr<IDXGIAdapter> adapter;
    if (!flutter_controller_->engine()->GetGraphicsAdapter(adapter.GetAddressOf())) return;
    texture = std::make_unique<ecjtu::browser::BrowserGpuTexture>(
        composited_browser_registrar_->texture_registrar(), adapter.Get(), !popup);
  }
  const int expected_width = !popup && native_browser_reveal_deadline_
      ? native_browser_backing_size_.cx : 0;
  const auto previous_texture = texture->id();
  const bool changed_tab = !popup && composited_page_tab_ != tab;
  if (!texture->Present(handle, expected_width, changed_tab)) return;
  const bool was_visible = popup ? composited_popup_visible_ : composited_page_visible_;
  if (popup) {
    composited_popup_visible_ = true;
    composited_popup_tab_ = tab;
  }
  else {
    composited_page_visible_ = true;
    composited_page_tab_ = tab;
  }
  if (publish && (!was_visible || changed_tab || previous_texture != texture->id()))
    PublishCompositedBrowserState();

}

void FlutterWindow::PublishCompositedBrowserState() {
  if (!composited_browser_channel_ || composited_browser_state_.empty()) return;
  const bool has_workbench_state =
      native_browser_ && GetPropW(native_browser_, L"HuazhuWorkbenchSurface");
  if (!composited_page_visible_ && !has_workbench_state) return;
  using V = flutter::EncodableValue;
  auto state = composited_browser_state_;
  if (standalone_browser_) {
    const auto title = state.find(V("windowTitle"));
    const auto previous = last_composited_browser_state_.find(V("windowTitle"));
    if (title != state.end() && (previous == last_composited_browser_state_.end() ||
                                 previous->second != title->second)) {
      const auto* text = std::get_if<std::string>(&title->second);
      std::wstring caption;
      if (text && !text->empty()) {
        const int count = MultiByteToWideChar(CP_UTF8, 0, text->c_str(), -1, nullptr, 0);
        if (count > 1) {
          caption.resize(count);
          MultiByteToWideChar(CP_UTF8, 0, text->c_str(), -1, caption.data(), count);
          caption.resize(count - 1);
          caption += L" - ";
        }
      }
      caption += L"华助浏览器";
      SetWindowTextW(GetHandle(), caption.c_str());
    }
    const auto scheme = state.find(V("colorScheme"));
    if (scheme != state.end()) {
      const auto* mode = std::get_if<int32_t>(&scheme->second);
      if (mode && *mode != browser_color_scheme_) {
        browser_color_scheme_ = *mode;
        if (*mode == 0) {
          UpdateTheme(GetHandle());
        } else {
          BOOL dark = *mode == 2;
          DwmSetWindowAttribute(GetHandle(), 20, &dark, sizeof(dark));
        }
      }
    }
    state[V("docked")] = V(false);
    state[V("dark")] = V(window_theme_dark_);
    state[V("maximized")] = V(IsZoomed(GetHandle()) != FALSE);
    state[V("topmost")] = V(
        !detached_drag_raised_ && (GetWindowLongPtrW(GetHandle(), GWL_EXSTYLE) & WS_EX_TOPMOST) != 0);
  }
  const auto presented = state.find(V("compositedTab"));
  const V tab(composited_page_tab_);
  state.erase(V("pageTexture"));
  if (composited_page_visible_ && composited_page_texture_ &&
      presented != state.end() && presented->second == tab &&
      state.contains(V("active")) && state.at(V("active")) == tab) {
    state[V("pageTexture")] = V(composited_page_texture_->id());
    const auto size = composited_page_texture_->size();
    state[V("pageTexturePixels")] = V(flutter::EncodableList{
        V(static_cast<int32_t>(size.cx)), V(static_cast<int32_t>(size.cy))});
  } else {
    state.erase(V("pageTexturePixels"));
    state.erase(V("pagePopup"));
  }
  if (auto popup = state.find(V("pagePopup")); popup != state.end()) {
    const auto active = state.find(V("active"));
    if (composited_popup_visible_ && composited_popup_texture_ &&
        active != state.end() && active->second == V(composited_popup_tab_)) {
      if (auto bounds = std::get_if<flutter::EncodableMap>(&popup->second))
        (*bounds)[V("texture")] = V(composited_popup_texture_->id());
    } else {
      state.erase(popup);
    }
  }
  if (state == last_composited_browser_state_) return;
  const V texture("pageTexture");
  const V pixels("pageTexturePixels");
  const bool only_frame_changed = std::equal(
      last_composited_browser_state_.begin(), last_composited_browser_state_.end(),
      state.begin(), state.end(), [&](const auto& before, const auto& after) {
        return before.first == after.first &&
            (after.first == texture || after.first == pixels || before.second == after.second);
      });
  last_composited_browser_state_ = state;
  if (only_frame_changed && state.contains(texture) && state.contains(pixels)) {
    composited_browser_channel_->InvokeMethod("pageFrame",
        std::make_unique<V>(flutter::EncodableList{state.at(texture), state.at(pixels), tab}));
    return;
  }
  composited_browser_channel_->InvokeMethod("state", std::make_unique<V>(std::move(state)));
  NotifyClientViewport();
}

void FlutterWindow::ClearCompositedBrowser() {
  if (composited_browser_channel_ && GetHandle()) {
    SetPropW(GetHandle(), ecjtu::browser::kBrowserTextureHostProperty,
             reinterpret_cast<HANDLE>(ecjtu::browser::kBrowserTextureHostAvailable));
  }
  if (browser_previous_display_affinity_) {
    SetWindowDisplayAffinity(GetHandle(), *browser_previous_display_affinity_);
    browser_previous_display_affinity_.reset();
  }
  composited_browser_visible_ = false;
  composited_browser_uses_chrome_widget_ = false;
  if (native_browser_slot_clipped_ && native_browser_slot_) {
    ShowWindow(native_browser_slot_, SW_HIDE);
    if (SetWindowRgn(native_browser_slot_, nullptr, FALSE))
      native_browser_slot_clipped_ = false;
  }
  composited_browser_frame_ = {};
  composited_browser_layout_width_ = 0;
  native_browser_reveal_deadline_ = 0;
  composited_popup_visible_ = false;
  composited_page_visible_ = false;
  composited_page_tab_ = 0;
  composited_popup_tab_ = 0;
  composited_browser_requires_native_ = false;
  ++popup_revision_;
  pending_popup_bounds_.reset();
  if (auto ready = std::move(popup_ready_)) ready->Success();
  browser_popup_bounds_.reset();
  if (native_browser_slot_ &&
      RemovePropW(native_browser_slot_, ecjtu::browser::kBrowserDirectViewportProperty)) {
    ShowWindow(native_browser_slot_, SW_HIDE);
  }
  composited_browser_input_focused_ = false;
  composited_browser_window_ = nullptr;
  composited_browser_state_.clear();
  last_composited_browser_state_.clear();
  auto pending = std::exchange(composited_queries_, {});
  for (auto& [id, result] : pending) result->Success();
  composited_popup_texture_.reset();
  composited_page_texture_.reset();
}


void FlutterWindow::NotifyWebPaneWorkspaceWidth(int workspace_width) {
  if (!web_pane_channel_) return;
  UINT dpi = GetDpiForWindow(GetHandle());
  if (dpi == 0) dpi = 96;
  web_pane_channel_->InvokeMethod(
      "workspaceWidthChanged",
      std::make_unique<flutter::EncodableValue>(
          workspace_width * 96.0 / static_cast<double>(dpi)));
}

void FlutterWindow::ResizeWebPane(
    double pane_width, bool animate, bool prepare_only, bool allow_growth,
    double retained_workspace,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  const HWND window = GetHandle();
  if (!window || IsZoomed(window) || IsIconic(window) ||
      !web_pane_extended_ || web_pane_base_width_ <= 0) {
    result->Success();
    return;
  }
  if (web_pane_resize_timer_) FinishWebPaneResize();
  if (pane_width > 0) web_pane_surface_to_retire_ = 0;

  RECT current{};
  GetWindowRect(window, &current);
  MONITORINFO monitor{sizeof(MONITORINFO)};
  if (!GetMonitorInfo(MonitorFromWindow(window, MONITOR_DEFAULTTONEAREST),
                      &monitor)) {
    result->Success();
    return;
  }
  const UINT dpi = GetDpiForWindow(window);
  const double scale = (dpi == 0 ? 96 : dpi) / 96.0;
  const int pane = pane_width > 0
      ? static_cast<int>(std::ceil((pane_width + 1.0) * scale))
      : 0;
  const RECT work = monitor.rcWork;
  const int current_width = current.right - current.left;
  const RECT client = GetClientArea();
  const int non_client = current_width - client.right;
  const int base = retained_workspace > 0
      ? static_cast<int>(std::lround(retained_workspace * scale)) + non_client
      : web_pane_base_width_;
  const int requested_width = ecjtu::BrowserPaneOuterWidth(current_width, base,
      pane, work.right - work.left, web_pane_manually_resized_ && retained_workspace <= 0,
      web_pane_manually_resized_
          ? std::max(static_cast<int>(std::lround(360 * scale)), web_pane_workspace_width_) + non_client
          : 0);
  const int width = allow_growth ? requested_width : std::min(requested_width, current_width);
  const RECT surface = FlutterClientArea();
  const bool growing = width > current_width;
  const int target_surface_width = client.right - client.left + width - current_width;
  const int target_surface_height = client.bottom - client.top;
  const bool has_target_surface = native_browser_slot_
      ? surface.right >= target_surface_width && surface.bottom >= target_surface_height
      : surface.right == target_surface_width && surface.bottom == target_surface_height;
  if (prepare_only) {
    if (!growing || native_browser_ != nullptr) {
      result->Success();
      return;
    }
    if (!has_target_surface) {
      SetChildContentBounds(0, 0,
          native_browser_slot_ ? std::max<int>(surface.right, target_surface_width) : target_surface_width,
          native_browser_slot_ ? std::max<int>(surface.bottom, target_surface_height) : target_surface_height);
    }
    NotifyClientViewport();
    result->Success(flutter::EncodableValue(target_surface_width / scale));
    return;
  }
  if (width == current_width) {
    if (pane_width <= 0 && surface.right > client.right) {
      web_pane_surface_to_retire_ = ++web_pane_surface_sequence_;
      NotifyClientViewport();
      result->Success(flutter::EncodableValue(web_pane_surface_to_retire_));
    } else {
      FitFlutterSurfaceToClient();
      result->Success();
    }
    return;
  }
  if (width < current_width && native_browser_ == nullptr) {
    web_pane_surface_to_retire_ = ++web_pane_surface_sequence_;
  }
  if (growing && pane_width > 0 && !native_browser_ && !has_target_surface) {
    if (animate) {
      result->Error("paneViewportChanged", "Pane viewport changed while preparing");
      return;
    }
    SetChildContentBounds(0, 0,
        native_browser_slot_ ? std::max<int>(surface.right, target_surface_width) : target_surface_width,
        native_browser_slot_ ? std::max<int>(surface.bottom, target_surface_height) : target_surface_height);
  }
  // Raster completion and the desktop compositor run on separate queues.
  if (growing && pane_width > 0 && IsWindowVisible(window)) DwmFlush();
  const int left = std::clamp(static_cast<int>(current.left),
                              static_cast<int>(work.left),
                              static_cast<int>(work.right) - width);
  if (animate && native_browser_ == nullptr) {
    web_pane_resize_from_ = current;
    web_pane_resize_to_ = {left, current.top, left + width, current.bottom};
    web_pane_resize_started_ = GetTickCount64();
    web_pane_resize_timer_ = SetTimer(window, kWebPaneResizeTimer, 15, nullptr);
    if (web_pane_resize_timer_) {
      web_pane_resize_result_ = std::move(result);
      web_pane_resize_started_ = GetTickCount64();
      return;
    }
  }
  web_pane_applying_resize_ = true;
  SetWindowPos(window, nullptr, left, current.top, width,
               current.bottom - current.top, SWP_NOZORDER | SWP_NOACTIVATE);
  web_pane_applying_resize_ = false;
  if (web_pane_surface_to_retire_) {
    NotifyClientViewport();
    result->Success(flutter::EncodableValue(web_pane_surface_to_retire_));
  } else {
    if (flutter_controller_) flutter_controller_->ForceRedraw();
    result->Success();
  }
}

void FlutterWindow::StepWebPaneResize() {
  if (!web_pane_resize_timer_) return;
  HWND window = GetHandle();
  if (IsIconic(window) || IsZoomed(window)) {
    FinishWebPaneResize();
    return;
  }
  const double progress = std::min(1.0,
      (GetTickCount64() - web_pane_resize_started_) / kPaneSlideMilliseconds);
  const double t = PaneSlideProgress(progress);
  const auto at = [t](LONG from, LONG to) {
    return static_cast<int>(std::lround(from + (to - from) * t));
  };
  const int left = at(web_pane_resize_from_.left, web_pane_resize_to_.left);
  const int right = at(web_pane_resize_from_.right, web_pane_resize_to_.right);
  web_pane_applying_resize_ = true;
  SetWindowPos(window, nullptr, left, web_pane_resize_to_.top, right - left,
               web_pane_resize_to_.bottom - web_pane_resize_to_.top,
               SWP_NOZORDER | SWP_NOACTIVATE);
  web_pane_applying_resize_ = false;
  if (progress >= 1.0) {
    FinishWebPaneResize();
  } else {
    NotifyClientViewport();
  }
}

void FlutterWindow::FinishWebPaneResize() {
  if (!web_pane_resize_timer_) return;
  const HWND window = GetHandle();
  KillTimer(window, web_pane_resize_timer_);
  web_pane_resize_timer_ = 0;
  auto result = std::move(web_pane_resize_result_);
  // The last drawable frame can still contain the off-window pane. Keep
  // the backing surface clipped until Flutter rasterizes its replacement.
  if (web_pane_surface_to_retire_) {
    NotifyClientViewport();
    if (result) result->Success(flutter::EncodableValue(web_pane_surface_to_retire_));
  } else {
    FitFlutterSurfaceToClient();
    if (result) result->Success();
  }
}

void FlutterWindow::FitFlutterSurfaceToClient() {
  if (IsIconic(GetHandle())) return;
  if (native_browser_slot_) {
    UpdateFlutterViewport(SIZE_RESTORED);
    if (flutter_controller_) flutter_controller_->ForceRedraw();
    return;
  }
  const RECT parent = GetClientArea();
  const RECT child = FlutterClientArea();
  if (parent.right != child.right || parent.bottom != child.bottom) {
    SetChildContentBounds(0, 0, parent.right, parent.bottom);
  }
  NotifyClientViewport();
  if (flutter_controller_) flutter_controller_->ForceRedraw();
}

flutter::EncodableMap FlutterWindow::GetDetachedWebPaneFrame(
    double workspace_width) {
  flutter::EncodableMap result;
  const HWND window = GetHandle();
  if (window == nullptr) return result;
  UINT dpi = GetDpiForWindow(window);
  if (dpi == 0) dpi = 96;
  const double scale = dpi / 96.0;
  RECT client{};
  if (!GetClientRect(window, &client)) return result;
  POINT origin{0, 0};
  if (!ClientToScreen(window, &origin)) return result;
  const int workspace_pixels = static_cast<int>(workspace_width * scale);
  const int client_width = client.right - client.left;
  const int client_height = client.bottom - client.top;
  const int pane_left = std::clamp(workspace_pixels, 0, client_width);
  result[flutter::EncodableValue("x")] =
      flutter::EncodableValue((origin.x + pane_left) / scale);
  result[flutter::EncodableValue("y")] =
      flutter::EncodableValue(origin.y / scale);
  result[flutter::EncodableValue("width")] =
      flutter::EncodableValue(std::max(360, client_width - pane_left) / scale);
  result[flutter::EncodableValue("height")] =
      flutter::EncodableValue(client_height / scale);
  return result;
}

#include "flutter/generated_plugin_registrant.h"

FlutterWindow::FlutterWindow(const flutter::DartProject& project,
                             bool standalone_browser,
                             std::optional<POINT> tab_drag_grip,
                             HWND standby_owner, bool primary, HWND workbench_owner,
                             bool activate_browser)
    : primary_(primary),
      workbench_owner_(workbench_owner),
      standalone_browser_(standalone_browser),
      tab_drag_grip_(tab_drag_grip),
      standalone_show_activated_(activate_browser),
      standby_owner_(standby_owner),
      project_(project) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::WorkbenchClosed() {
  if (!workbench_owner_) return false;
  DWORD pid = 0;
  GetWindowThreadProcessId(workbench_owner_, &pid);
  return !pid || !GetPropW(workbench_owner_, kPrimaryWindowProperty) ||
      GetPropW(workbench_owner_, L"EcjtuExiting") ||
      reinterpret_cast<ULONG_PTR>(GetPropW(GetHandle(), L"HuazhuLaunchPid")) != pid;
}

namespace {
class AddressDropTarget final : public IDropTarget {
 public:
  using Handler = std::function<bool(POINTL, IDataObject*)>;
  explicit AddressDropTarget(Handler handler) : handler_(std::move(handler)) {}
  HRESULT STDMETHODCALLTYPE QueryInterface(REFIID iid, void** result) override {
    if (!result) return E_POINTER;
    *result = nullptr;
    if (iid != IID_IUnknown && iid != IID_IDropTarget) return E_NOINTERFACE;
    *result = static_cast<IDropTarget*>(this);
    AddRef();
    return S_OK;
  }
  ULONG STDMETHODCALLTYPE AddRef() override { return ++refs_; }
  ULONG STDMETHODCALLTYPE Release() override {
    const auto count = --refs_;
    if (!count) delete this;
    return count;
  }
  HRESULT STDMETHODCALLTYPE DragEnter(IDataObject* data, DWORD, POINTL pt, DWORD* effect) override {
    supported_ = false;
    for (auto format : Formats()) {
      if (data->QueryGetData(&format) == S_OK) { supported_ = true; break; }
    }
    return DragOver(0, pt, effect);
  }
  HRESULT STDMETHODCALLTYPE DragOver(DWORD, POINTL pt, DWORD* effect) override {
    *effect = supported_ && handler_(pt, nullptr) ? Allowed(*effect) : DROPEFFECT_NONE;
    return S_OK;
  }
  HRESULT STDMETHODCALLTYPE DragLeave() override { supported_ = false; return S_OK; }
  HRESULT STDMETHODCALLTYPE Drop(IDataObject* data, DWORD, POINTL pt, DWORD* effect) override {
    *effect = supported_ && Allowed(*effect) && handler_(pt, data)
        ? Allowed(*effect) : DROPEFFECT_NONE;
    supported_ = false;
    return S_OK;
  }
  static std::vector<FORMATETC> Formats() {
    return {{static_cast<CLIPFORMAT>(RegisterClipboardFormatW(L"HTML Format")), nullptr, DVASPECT_CONTENT, -1, TYMED_HGLOBAL},
            {static_cast<CLIPFORMAT>(RegisterClipboardFormatW(L"UniformResourceLocatorW")), nullptr, DVASPECT_CONTENT, -1, TYMED_HGLOBAL},
            {CF_UNICODETEXT, nullptr, DVASPECT_CONTENT, -1, TYMED_HGLOBAL}};
  }
 private:
  static DWORD Allowed(DWORD mask) {
    return mask & DROPEFFECT_COPY ? DROPEFFECT_COPY : mask & DROPEFFECT_LINK;
  }
  ULONG refs_ = 1;
  bool supported_ = false;
  Handler handler_;
};
}  // namespace

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  RECT frame = GetClientArea();
  if (standalone_browser_) {
    if (workbench_owner_) {
      DWORD pid = 0;
      GetWindowThreadProcessId(workbench_owner_, &pid);
      if (!SetPropW(GetHandle(), L"HuazhuLaunchPid",
                    reinterpret_cast<HANDLE>(static_cast<uintptr_t>(pid))) ||
          WorkbenchClosed()) return false;
    }
    if (!SetPropW(GetHandle(), ecjtu::browser::kStandaloneBrowserHostProperty,
                  reinterpret_cast<HANDLE>(1))) {
      return false;
    }
  }
  wchar_t executable[32768]{};
  const DWORD length =
      GetModuleFileNameW(nullptr, executable, ARRAYSIZE(executable));
  const std::wstring path(executable, length < ARRAYSIZE(executable) ? length : 0);
  const auto separator = path.find_last_of(L'\\');
  const DWORD browser_attributes = separator == std::wstring::npos
      ? INVALID_FILE_ATTRIBUTES
      : GetFileAttributesW((path.substr(0, separator) +
                            L"\\browser\\HuazhuBrowser.exe").c_str());
  if (ecjtu::browser::IsDevelopmentBrowserHost(GetHandle()) ||
      (browser_attributes != INVALID_FILE_ATTRIBUTES &&
       !(browser_attributes & FILE_ATTRIBUTE_DIRECTORY))) {
    native_browser_slot_ = CreateWindowExW(0, L"STATIC", nullptr,
        WS_CHILD | WS_CLIPCHILDREN | WS_CLIPSIBLINGS, 0, 0, 0, 0,
        GetHandle(), nullptr, GetModuleHandleW(nullptr), nullptr);
    if (native_browser_slot_) {
      DisableWindowBackdrop(GetHandle(), true);
      const auto corner = DWMWCP_ROUND;
      DwmSetWindowAttribute(GetHandle(), DWMWA_WINDOW_CORNER_PREFERENCE, &corner, sizeof(corner));
      SetPropW(GetHandle(), ecjtu::browser::kBrowserDockSlotProperty, native_browser_slot_);
      SetWindowSubclass(native_browser_slot_, NativeBrowserSlotProc, 1, 0);
    }
  }

  if (standalone_browser_ && native_browser_slot_) {
    frame = BrowserSurfaceBounds(GetHandle(), frame, {}, true);
  }
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  // Ensure that basic setup of the controller was successful.
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());
  ai_chat_window_ = std::make_unique<AiChatWindow>(
      GetHandle(), project_, flutter_controller_->engine()->messenger());
  close_channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      flutter_controller_->engine()->messenger(), "ecjtu/windows_close",
      &flutter::StandardMethodCodec::GetInstance());
  close_channel_->SetMethodCallHandler([this](const auto& call, auto result) {
    if (close_timeout_) {
      KillTimer(GetHandle(), close_timeout_);
      close_timeout_ = 0;
    }
    if (call.method_name() == "cancelClose") {
      result->Success();
    } else if (call.method_name() == "minimizeWindow") {
      ShowWindow(GetHandle(), SW_MINIMIZE);
      result->Success();
    } else if (call.method_name() == "toggleMaximizeWindow") {
      const HWND window = GetHandle();
      PostMessageW(window, WM_SYSCOMMAND, IsZoomed(window) ? SC_RESTORE : SC_MAXIMIZE, 0);
      result->Success();
    } else if (call.method_name() == "requestCloseWindow") {
      result->Success();
      PostMessage(GetHandle(), WM_CLOSE, 0, 0);
    } else if (call.method_name() == "hide") {
      ShowWindow(GetHandle(), SW_HIDE);
      result->Success();
    } else if (call.method_name() == "exit") {
      result->Success();
      PostMessage(GetHandle(), WM_APP + 43, 0, 0);
    } else if (call.method_name() == "getVersion") {
#if defined(_M_ARM64)
      const std::string architecture = "arm64";
#else
      const std::string architecture = "x64";
#endif
      const bool test_edition =
#if defined(ECJTU_TEST_EDITION)
          true;
#else
          false;
#endif
      const std::string edition =
#if defined(ECJTU_DEV_EDITION)
          "dev";
#elif defined(ECJTU_TEST_EDITION)
          "test";
#else
          "pro";
#endif
      result->Success(flutter::EncodableMap{
          {flutter::EncodableValue("version"), flutter::EncodableValue(
              std::to_string(FLUTTER_VERSION_MAJOR) + "." +
              std::to_string(FLUTTER_VERSION_MINOR) + "." +
              std::to_string(FLUTTER_VERSION_PATCH))},
          {flutter::EncodableValue("build"), flutter::EncodableValue(FLUTTER_VERSION_BUILD)},
          {flutter::EncodableValue("architecture"), flutter::EncodableValue(architecture)},
          {flutter::EncodableValue("edition"), flutter::EncodableValue(edition)},
          {flutter::EncodableValue("testEdition"), flutter::EncodableValue(test_edition)}});
    } else if (call.method_name() == "setTheme") {
      bool dark = false;
      if (const auto* arguments =
              std::get_if<flutter::EncodableMap>(call.arguments())) {
        const auto value = arguments->find(flutter::EncodableValue("dark"));
        if (value != arguments->end()) {
          if (const auto* parsed = std::get_if<bool>(&value->second))
            dark = *parsed;
        }
        auto set_color = [this, arguments](const char* field, const wchar_t* key) {
          const auto entry = arguments->find(flutter::EncodableValue(field));
          if (entry == arguments->end()) return;
          int64_t value = 0;
          if (const auto* wide_number = std::get_if<int64_t>(&entry->second)) value = *wide_number;
          else if (const auto* narrow_number = std::get_if<int32_t>(&entry->second)) value = *narrow_number;
          else return;
          const COLORREF rgb = RGB((value >> 16) & 255, (value >> 8) & 255, value & 255);
          SetPropW(GetHandle(), key, reinterpret_cast<HANDLE>(static_cast<uintptr_t>(rgb) + 1));
        };
        set_color("backdropColor", L"EcjtuBackdropColor");
        set_color("contentColor", L"EcjtuContentColor");
        set_color("borderColor", L"EcjtuBorderColor");
        if (native_splitter_) InvalidateRect(native_splitter_, nullptr, TRUE);
        if (native_browser_slot_) InvalidateRect(native_browser_slot_, nullptr, FALSE);
      }
      result->Success(flutter::EncodableValue(SetWindowTheme(dark)));
    } else { result->NotImplemented(); }
  });
  web_pane_channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      flutter_controller_->engine()->messenger(), "ecjtu/windows_web_pane",
      &flutter::StandardMethodCodec::GetInstance());
  web_pane_channel_->SetMethodCallHandler([this](const auto& call, auto result) {
    if (call.method_name() == "refreshDevelopmentBrowserProxy") {
      EnumWindows([](HWND window, LPARAM) -> BOOL {
        if (ecjtu::browser::IsBrowserWindow(window))
          PostMessageW(window, ecjtu::browser::kBrowserProxyChanged, 0, 0);
        return TRUE;
      }, 0);
      result->Success();
      return;
    }
    if (call.method_name() == "setNativeBrowserAiWidth") {
      if (const auto* width = std::get_if<double>(call.arguments()))
        SetNativeBrowserAiWidth(*width);
      else if (const auto* args = std::get_if<flutter::EncodableMap>(call.arguments())) {
        const auto entry = args->find(flutter::EncodableValue("width"));
        if (entry != args->end()) {
          if (const auto* value = std::get_if<double>(&entry->second))
            SetNativeBrowserAiWidth(*value, true);
        }
      }
      result->Success();
      return;
    }
    if (call.method_name() == "movePaneDivider" || call.method_name() == "endPaneDivider") {
      using V = flutter::EncodableValue;
      const auto* args = std::get_if<flutter::EncodableMap>(call.arguments());
      if (!args) { result->NotImplemented(); return; }
      const auto field = [args](const char* key) -> const V* {
        const auto found = args->find(V(key));
        return found == args->end() ? nullptr : &found->second;
      };
      const auto* ai = std::get_if<bool>(field("ai"));
      const auto* x = std::get_if<double>(field("x"));
      const HWND splitter = ai && *ai ? native_ai_splitter_ : native_splitter_;
      if (splitter && call.method_name() == "endPaneDivider") {
        SendMessageW(GetHandle(), kEndNativeSplitter, 0, reinterpret_cast<LPARAM>(splitter));
      } else if (splitter && x && std::isfinite(*x)) {
        const auto cursor = static_cast<int>(std::lround(*x * GetDpiForWindow(GetHandle()) / 96.0));
        SendMessageW(GetHandle(), kMoveNativeSplitter, cursor, reinterpret_cast<LPARAM>(splitter));
      }
      result->Success();
      return;
    }
    if (call.method_name() == "replyToDevelopmentBrowser") {
      const auto* args = std::get_if<flutter::EncodableMap>(call.arguments());
      if (!args) { result->NotImplemented(); return; }
      const auto browser = args->find(flutter::EncodableValue("browser"));
      const auto payload = args->find(flutter::EncodableValue("payload"));
      if (browser == args->end() || payload == args->end()) {
        result->Error("invalid_browser_request");
        return;
      }
      const auto* handle = std::get_if<int64_t>(&browser->second);
      const auto* small_handle = std::get_if<int32_t>(&browser->second);
      const auto* body = std::get_if<std::string>(&payload->second);
      const HWND target = reinterpret_cast<HWND>(handle ? *handle :
                                                  small_handle ? *small_handle : 0);
      if (!body || !ecjtu::browser::IsBrowserWindow(target) || browser_profile_claim_.empty() ||
          !GetPropW(target, browser_profile_claim_.c_str())) {
        result->Success();
        return;
      }
      const auto sender = GetHandle();
      try {
        std::thread([target, sender, body = *body] {
          ecjtu::browser::SendBrowserPayload(target, sender,
              ecjtu::browser::kBrowserShortcutReply, body);
        }).detach();
      } catch (const std::system_error&) {
        result->Error("browser_request_unavailable");
        return;
      }
      result->Success();
      return;
    }
    if (call.method_name() == "activateDevelopmentBrowser" ||
        call.method_name() == "claimDevelopmentBrowser") {
      using Value = flutter::EncodableValue;
      const auto* args = std::get_if<flutter::EncodableMap>(call.arguments());
      if (!args) { result->NotImplemented(); return; }
      const auto field = [&](const char* key) -> const Value* {
        const auto found = args->find(Value(key));
        return found == args->end() ? nullptr : &found->second;
      };
      const auto* url = field("url");
      const auto* profile = field("profile");
      const auto* address = url ? std::get_if<std::string>(url) : nullptr;
      const auto* token = profile ? std::get_if<std::string>(profile) : nullptr;
      if (!address || !token || (token->size() != 64 && *token != "default") ||
          (*token != "default" && token->find_first_not_of("0123456789abcdef") != std::string::npos)) {
        result->Error("invalid_browser_request");
        return;
      }
      const auto* docked = field("docked");
      const auto* dock = docked ? std::get_if<bool>(docked) : nullptr;
      const HWND window = GetHandle();
      const HWND target = dock && *dock ? window : nullptr;
      const std::wstring property = L"EcjtuBrowserProfile." +
          std::wstring(token->begin(), token->end());
      if (browser_profile_claim_ != property) {
        StopPreparingDetachedBrowser();
        if (!browser_profile_claim_.empty()) RemovePropW(window, browser_profile_claim_.c_str());
        if (!SetPropW(window, property.c_str(), reinterpret_cast<HANDLE>(1))) {
          browser_profile_claim_.clear();
          result->Error("browser_profile_unavailable");
          return;
        }
        browser_profile_claim_ = property;
        if (!standalone_browser_) {
          EnumWindows([](HWND target, LPARAM prop) -> BOOL {
            if (GetPropW(target, reinterpret_cast<LPCWSTR>(prop)) &&
                ecjtu::browser::IsBrowserWindow(target))
              PostMessageW(target, ecjtu::browser::kBrowserThemeChanged, 0, 0);
            return TRUE;
          }, reinterpret_cast<LPARAM>(property.c_str()));
        }
      }
      if (call.method_name() == "claimDevelopmentBrowser") {
        if (!standalone_browser_ && !standby_process_)
          PostMessageW(window, kPrepareDetachedBrowser, 0, 0);
        result->Success();
        return;
      }
      {
        const std::lock_guard lock(browser_activation_mutex);
        browser_activation_replies.try_emplace(window);
      }
      auto completion = std::shared_ptr(std::move(result));
      try {
        std::thread([window, target, address = *address, property, completion] {
          const auto status = ecjtu::browser::ActivateRunningBrowser(address, target, property);
          const std::lock_guard lock(browser_activation_mutex);
          const auto queue = browser_activation_replies.find(window);
          if (queue == browser_activation_replies.end()) return;
          queue->second.push_back({completion, Value(static_cast<int32_t>(status))});
          PostMessageW(window, kBrowserActivationReply, 0, 0);
        }).detach();
      } catch (const std::system_error&) {
        completion->Success(Value(static_cast<int32_t>(ecjtu::browser::Activation::unavailable)));
      }
      return;
    }
    if (call.method_name() == "developmentBrowserAutomation") {
      using Value = flutter::EncodableValue;
      const auto* payload = std::get_if<std::string>(call.arguments());
      const auto host = GetHandle();
      const auto property = browser_profile_claim_;
      const auto target = property.empty() ? nullptr
          : ecjtu::browser::FindBrowserForProfile(property, host);
      if (!payload || !target || payload->size() > 1024 * 1024) {
        result->Success(Value(static_cast<int32_t>(ecjtu::browser::Activation::no_instance)));
        return;
      }
      {
        const std::lock_guard lock(browser_activation_mutex);
        browser_activation_replies.try_emplace(host);
      }
      auto completion = std::shared_ptr(std::move(result));
      try {
        std::thread([host, target, property, body = *payload, completion] {
          const bool owns_profile = GetPropW(host, property.c_str()) != nullptr;
          const bool sent = owns_profile && GetPropW(target, property.c_str()) &&
              ecjtu::browser::SendBrowserPayload(target, host,
                  ecjtu::browser::kBrowserAutomationRequest, body);
          const auto status = sent ? ecjtu::browser::Activation::accepted
              : owns_profile && !ecjtu::browser::FindBrowserForProfile(property, host)
                  ? ecjtu::browser::Activation::no_instance
                  : ecjtu::browser::Activation::unavailable;
          const std::lock_guard lock(browser_activation_mutex);
          const auto queue = browser_activation_replies.find(host);
          if (queue == browser_activation_replies.end()) return;
          queue->second.push_back({completion, Value(static_cast<int32_t>(status))});
          PostMessageW(host, kBrowserActivationReply, 0, 0);
        }).detach();
      } catch (const std::system_error&) {
        completion->Success(Value(static_cast<int32_t>(ecjtu::browser::Activation::unavailable)));
      }
      return;
    }
    if (call.method_name() == "beginBrowserSidebarOpen") {
      using V = flutter::EncodableValue;
      const auto* args = std::get_if<flutter::EncodableMap>(call.arguments());
      const auto read = [args](const char* key) -> int {
        if (!args) return 0;
        const auto item = args->find(V(key));
        const auto* value = item == args->end() ? nullptr : std::get_if<int32_t>(&item->second);
        return value ? *value : 0;
      };
      const int width = read("width");
      const int attempt = read("attempt");
      if (attempt > 0 && width > 0 && width <= 8192 && !standalone_browser_ &&
          native_browser_slot_ && !exit_requested_) {
        browser_sidebar_attempt_ = attempt;
      }
      result->Success();
      return;
    }
    if (call.method_name() == "cancelBrowserSidebarOpen") {
      const auto* attempt = std::get_if<int32_t>(call.arguments());
      if (attempt && browser_sidebar_attempt_ == *attempt) {
        browser_sidebar_attempt_ = 0;
      }
      result->Success();
      return;
    }
    if (call.method_name() == "browserPaneConnected") {
      result->Success(flutter::EncodableValue(
          native_browser_ && GetParent(native_browser_) ==
                                 ecjtu::browser::BrowserPaneParent(GetHandle()) &&
          !composited_browser_state_.empty()));
      return;
    }
    if (call.method_name() == "connectStandaloneBrowser") {
      const auto* request = std::get_if<std::string>(call.arguments());
      const auto host = GetHandle();
      const auto browser = standalone_browser_ && !browser_profile_claim_.empty()
          ? ecjtu::browser::FindBrowserForProfile(browser_profile_claim_, host)
          : nullptr;
      using Value = flutter::EncodableValue;
      if (!request || !browser) {
        result->Success(Value(false));
        return;
      }
      {
        const std::lock_guard lock(browser_activation_mutex);
        browser_activation_replies.try_emplace(host);
      }
      auto completion = std::shared_ptr(std::move(result));
      try {
        std::thread([host, browser, property = browser_profile_claim_,
                     body = *request, completion] {
          const bool accepted = GetPropW(host, property.c_str()) &&
              GetPropW(browser, property.c_str()) &&
              ecjtu::browser::SendBrowserPayload(browser, host,
                  ecjtu::browser::kBrowserStandaloneConnect, body);
          const std::lock_guard lock(browser_activation_mutex);
          const auto queue = browser_activation_replies.find(host);
          if (queue == browser_activation_replies.end()) return;
          queue->second.push_back({completion, Value(accepted)});
          PostMessageW(host, kBrowserActivationReply, 0, 0);
        }).detach();
      } catch (const std::system_error&) {
        completion->Success(Value(false));
      }
      return;
    }
    if (call.method_name() == "browserDockHost") {
      result->Success(flutter::EncodableValue(
          static_cast<int64_t>(reinterpret_cast<intptr_t>(GetHandle()))));
      return;
    }
    if (call.method_name() == "releaseDevelopmentBrowser") {
      StopPreparingDetachedBrowser();
      browser_sidebar_attempt_ = 0;
      if (!browser_profile_claim_.empty()) {
        if (!standalone_browser_) {
          EnumWindows([](HWND window, LPARAM data) -> BOOL {
            const auto* profile = reinterpret_cast<const wchar_t*>(data);
            if (ecjtu::browser::IsDevelopmentBrowserHost(window) &&
                GetPropW(window, ecjtu::browser::kStandaloneBrowserHostProperty) &&
                GetPropW(window, profile)) {
              PostMessageW(window, WM_CLOSE, 0, 0);
            }
            return TRUE;
          }, reinterpret_cast<LPARAM>(browser_profile_claim_.c_str()));
        }
        RemovePropW(GetHandle(), browser_profile_claim_.c_str());
        browser_profile_claim_.clear();
      }
      if (native_browser_) {
        ShowWindowAsync(native_browser_, SW_HIDE);
        if (!standalone_browser_) {
          DetachNativeBrowser(native_browser_);
          StepNativeBrowserAnimation(true);
        }
      }
      ecjtu::browser::NotifyBrowsers(GetHandle(), ecjtu::browser::kBrowserHostAccountChanged);
      result->Success();
      return;
    }
    if (call.method_name() != "setExtended" &&
        call.method_name() != "resizeExtended" &&
        call.method_name() != "preparePaneExpansion" &&
        call.method_name() != "watchPaneFrame" &&
        call.method_name() != "retirePaneSurface" &&
        call.method_name() != "planExtended" &&
        call.method_name() != "getClientViewport" &&
        call.method_name() != "setWorkspaceWidth" &&
        call.method_name() != "getDetachedFrame" &&
        call.method_name() != "getCursorPosition" &&
        call.method_name() != "getDetachedBrowserRects" &&
        call.method_name() != "isMaximized") {
      result->NotImplemented();
      return;
    }
    const auto* arguments = std::get_if<flutter::EncodableMap>(call.arguments());
    bool extended = false;
    double pane_width = 800.0;
    if (arguments != nullptr) {
      const auto extended_value = arguments->find(flutter::EncodableValue("extended"));
      if (extended_value != arguments->end()) {
        if (const auto* value = std::get_if<bool>(&extended_value->second)) extended = *value;
      }
      const auto width_value = arguments->find(flutter::EncodableValue("paneWidth"));
      if (width_value != arguments->end()) {
        if (const auto* value = std::get_if<double>(&width_value->second)) pane_width = *value;
      }

    }
    if (call.method_name() == "getDetachedFrame") {
      double workspace_width = 0.0;
      if (arguments != nullptr) {
        const auto value = arguments->find(
            flutter::EncodableValue("workspaceWidth"));
        if (value != arguments->end()) {
          if (const auto* number = std::get_if<double>(&value->second)) {
            workspace_width = *number;
          }
        }
      }
      result->Success(flutter::EncodableValue(
          GetDetachedWebPaneFrame(workspace_width)));
      return;
    }
    if (call.method_name() == "getCursorPosition") {
      POINT cursor{};
      flutter::EncodableMap position;
      if (GetCursorPos(&cursor)) {
        UINT dpi = GetDpiForWindow(GetHandle());
        if (dpi == 0) dpi = 96;
        const double scale = dpi / 96.0;
        POINT clientCursor = cursor;
        if (ScreenToClient(GetHandle(), &clientCursor)) {
          position[flutter::EncodableValue("clientX")] =
              flutter::EncodableValue(clientCursor.x / scale);
          position[flutter::EncodableValue("clientY")] =
              flutter::EncodableValue(clientCursor.y / scale);
        }
        position[flutter::EncodableValue("x")] =
            flutter::EncodableValue(cursor.x / scale);
        position[flutter::EncodableValue("y")] =
            flutter::EncodableValue(cursor.y / scale);
        position[flutter::EncodableValue("leftButtonDown")] =
            flutter::EncodableValue(
                (GetAsyncKeyState(VK_LBUTTON) & 0x8000) != 0 ? 1.0 : 0.0);
        // Screen work area (logical px) so Dart can clamp detached window
        // frames against the actual desktop, not the app client rect.
        MONITORINFO monitor{sizeof(MONITORINFO)};
        if (GetMonitorInfo(
                MonitorFromPoint(cursor, MONITOR_DEFAULTTONEAREST),
                &monitor)) {
          position[flutter::EncodableValue("workLeft")] =
              flutter::EncodableValue(monitor.rcWork.left / scale);
          position[flutter::EncodableValue("workTop")] =
              flutter::EncodableValue(monitor.rcWork.top / scale);
          position[flutter::EncodableValue("workRight")] =
              flutter::EncodableValue(monitor.rcWork.right / scale);
          position[flutter::EncodableValue("workBottom")] =
              flutter::EncodableValue(monitor.rcWork.bottom / scale);
        }
      }
      result->Success(flutter::EncodableValue(position));
      return;
    }
    if (call.method_name() == "getDetachedBrowserRects") {
      // Enumerate detached browser windows (vendored InAppBrowser class) so
      // the Dart side can detect "drop a sidebar tab onto a floating window".
      struct EnumPayload {
        UINT dpi;
        flutter::EncodableList rects;
      } payload{GetDpiForWindow(GetHandle()), {}};
      if (payload.dpi == 0) payload.dpi = 96;
      EnumWindows(
          [](HWND hwnd, LPARAM lparam) -> BOOL {
            auto* data = reinterpret_cast<EnumPayload*>(lparam);
            wchar_t className[64]{};
            if (!GetClassNameW(hwnd, className, 64)) return TRUE;
            if (wcscmp(className, L"InAppBrowser") != 0) return TRUE;
            if (!IsWindowVisible(hwnd)) return TRUE;
            RECT rect{};
            if (!GetWindowRect(hwnd, &rect)) return TRUE;
            const double scale = data->dpi / 96.0;
            data->rects.push_back(flutter::EncodableMap{
                {flutter::EncodableValue("x"),
                 flutter::EncodableValue(rect.left / scale)},
                {flutter::EncodableValue("y"),
                 flutter::EncodableValue(rect.top / scale)},
                {flutter::EncodableValue("width"),
                 flutter::EncodableValue((rect.right - rect.left) / scale)},
                {flutter::EncodableValue("height"),
                 flutter::EncodableValue((rect.bottom - rect.top) / scale)},
            });
            return TRUE;
          },
          reinterpret_cast<LPARAM>(&payload));
      result->Success(flutter::EncodableValue(payload.rects));
      return;
    }
    if (call.method_name() == "setWorkspaceWidth") {
      double workspace_width = 0.0;
      bool user_resized = false;
      if (arguments != nullptr) {
        const auto value = arguments->find(
            flutter::EncodableValue("workspaceWidth"));
        if (value != arguments->end()) {
          if (const auto* number = std::get_if<double>(&value->second)) {
            workspace_width = *number;
          }
        }
        const auto resize = arguments->find(flutter::EncodableValue("userResized"));
        if (resize != arguments->end()) {
          if (const auto* manual = std::get_if<bool>(&resize->second)) {
            user_resized = *manual;
          }
        }
      }
      if (web_pane_extended_ && workspace_width > 0) {
        const UINT dpi = GetDpiForWindow(GetHandle());
        const double scale = (dpi == 0 ? 96 : dpi) / 96.0;
        const int requested = static_cast<int>(std::lround(workspace_width * scale));
        web_pane_manually_resized_ |= user_resized;
        if (requested != web_pane_workspace_width_) {
          SetWebPaneWorkspaceWidth(workspace_width);
        }
      }
      result->Success();
      return;
    }
    if (call.method_name() == "isMaximized") {
      result->Success(flutter::EncodableValue(IsZoomed(GetHandle()) != FALSE));
      return;
    }
    if (call.method_name() == "watchPaneFrame") {
      int64_t token = 0;
      if (const auto* token64 = std::get_if<int64_t>(call.arguments())) {
        token = *token64;
      } else if (const auto* token32 = std::get_if<int32_t>(call.arguments())) {
        token = *token32;
      }
      if (token != 0)
        PostAfterFlutterFrame(kPaneFrameDrawn, static_cast<WPARAM>(token));
      result->Success();
      return;
    }
    if (call.method_name() == "retirePaneSurface") {
      int64_t token = 0;
      if (const auto* token64 = std::get_if<int64_t>(call.arguments())) {
        token = *token64;
      } else if (const auto* token32 = std::get_if<int32_t>(call.arguments())) {
        token = *token32;
      }
      if (token != 0 && token == web_pane_surface_to_retire_) {
        if (IsWindowVisible(GetHandle()) && !IsIconic(GetHandle())) DwmFlush();
        web_pane_surface_to_retire_ = 0;
        FitFlutterSurfaceToClient();
      }
      result->Success();
      return;
    }
    if (call.method_name() == "getClientViewport") {
      const RECT client = FlutterClientArea();
      const RECT visible = GetClientArea();
      const UINT dpi = GetDpiForWindow(GetHandle());
      const double scale = (dpi == 0 ? 96 : dpi) / 96.0;
      result->Success(flutter::EncodableValue(flutter::EncodableMap{
        {flutter::EncodableValue("width"), flutter::EncodableValue((standalone_browser_ ? visible.right : client.right) / scale)},
        {flutter::EncodableValue("height"), flutter::EncodableValue(
            (native_browser_slot_ ? visible.bottom : client.bottom) / scale)}
      }));
      return;
    }
    bool allow_growth = true;
    double retained_workspace = 0;
    if (arguments) {
      const auto option = arguments->find(flutter::EncodableValue("allowGrowth"));
      if (option != arguments->end()) {
        if (const auto* value = std::get_if<bool>(&option->second)) allow_growth = *value;
      }
      const auto workspace = arguments->find(flutter::EncodableValue("retainedWorkspace"));
      if (workspace != arguments->end())
        if (const auto* value = std::get_if<double>(&workspace->second))
          if (std::isfinite(*value) && *value > 0) retained_workspace = *value;
    }
    if (call.method_name() == "planExtended") {
      RECT outer{}, client{};
      GetWindowRect(GetHandle(), &outer);
      GetClientRect(GetHandle(), &client);
      MONITORINFO monitor{sizeof(monitor)};
      GetMonitorInfo(MonitorFromWindow(GetHandle(), MONITOR_DEFAULTTONEAREST), &monitor);
      const UINT dpi = GetDpiForWindow(GetHandle());
      const double scale = (dpi == 0 ? 96 : dpi) / 96.0;
      const int non_client = (outer.right - outer.left) - client.right;
      const int base = retained_workspace > 0
          ? static_cast<int>(std::lround(retained_workspace * scale)) + non_client
          : web_pane_extended_ ? web_pane_base_width_ : outer.right - outer.left;
      const bool maximized = IsZoomed(GetHandle()) != FALSE;
      const int outer_width = outer.right - outer.left;
      const int work_width = monitor.rcWork.right > monitor.rcWork.left
          ? monitor.rcWork.right - monitor.rcWork.left : outer_width;
      const int extra = pane_width > 0
          ? static_cast<int>(std::ceil((pane_width + 1.0) * scale)) : 0;
      const int requested_outer = ecjtu::BrowserPaneOuterWidth(
          outer_width, base, extra, work_width,
          maximized || (web_pane_manually_resized_ && retained_workspace <= 0),
          !maximized && web_pane_manually_resized_
              ? std::max(static_cast<int>(std::lround(360 * scale)), web_pane_workspace_width_) + non_client
              : 0);
      const int target_outer = allow_growth ? requested_outer : std::min(requested_outer, outer_width);
      const double total = std::max(0, target_outer - non_client) / scale;
      const double original = std::max(0, base - non_client) / scale;
      const double workspace = std::max(0.0, std::min(original, total - pane_width - 1.0));
      const double minimum = std::min(360.0, std::max(0.0, total - 1.0));
      const double resolved_workspace = pane_width <= 0 ? total :
          std::clamp(workspace, minimum, std::max(minimum, total - 1.0));
      result->Success(flutter::EncodableValue(flutter::EncodableMap{
        {flutter::EncodableValue("viewportWidth"), flutter::EncodableValue(total)},
        {flutter::EncodableValue("workspaceWidth"), flutter::EncodableValue(resolved_workspace)},
        {flutter::EncodableValue("paneWidth"), flutter::EncodableValue(std::max(0.0, total - resolved_workspace - 1.0))},
        {flutter::EncodableValue("resizeWindow"), flutter::EncodableValue(!maximized && std::abs(target_outer - (outer.right - outer.left)) > 1)}
      }));
      return;
    }
    if (call.method_name() == "resizeExtended" ||
        call.method_name() == "preparePaneExpansion") {
      bool animate = false;
      if (arguments) {
        const auto value = arguments->find(flutter::EncodableValue("animate"));
        if (value != arguments->end()) {
          if (const auto* flag = std::get_if<bool>(&value->second)) animate = *flag;
        }
      }
      ResizeWebPane(pane_width, animate,
                    call.method_name() == "preparePaneExpansion",
                    allow_growth,
                    retained_workspace,
                    std::move(result));
    } else {
      const double width = SetWebPaneExtended(extended, pane_width);
      if (extended && arguments) {
        const auto value = arguments->find(flutter::EncodableValue("aiOnly"));
        const auto* ai_only = value == arguments->end()
            ? nullptr : std::get_if<bool>(&value->second);
        web_pane_ai_only_ = web_pane_extended_ && ai_only && *ai_only;
      }
      result->Success(flutter::EncodableValue(width));
    }
  });
  InitializeCompositedBrowser();
  if (primary_) {
    if (!SetPropW(GetHandle(), kPrimaryWindowProperty, reinterpret_cast<HANDLE>(1)))
      return false;
    AddTrayIcon();
  }
  const HWND workspace = flutter_controller_->view()->GetNativeWindow();
  // The Flutter back buffer must include pixels behind the page before
  // SetWindowRgn exposes a menu. The native slot itself still clips siblings.
  if (native_browser_slot_)
    SetWindowLongPtrW(workspace, GWL_STYLE,
                     GetWindowLongPtrW(workspace, GWL_STYLE) & ~WS_CLIPSIBLINGS);
  if (native_browser_slot_ && SUCCEEDED(OleInitialize(nullptr))) {
    auto* drop = new AddressDropTarget([this, workspace](POINTL where, IDataObject* data) {
      if (!native_browser_ || !composited_browser_channel_ || browser_fullscreen_) return false;
      POINT pt{where.x, where.y};
      ScreenToClient(workspace, &pt);
      const auto dpi = GetDpiForWindow(workspace);
      const RECT frame = standalone_browser_ ? GetClientArea() : composited_browser_frame_;
      if (!PtInRect(&frame, pt) || pt.y >= frame.top +
          ecjtu::browser::BrowserToolbarHeightInPixels(GetHandle(), dpi)) return false;
      if (!data) return true;
      using V = flutter::EncodableValue;
      flutter::EncodableList args{V(pt.x * 96.0 / dpi), V(pt.y * 96.0 / dpi)};
      for (auto format : AddressDropTarget::Formats()) {
        STGMEDIUM medium{};
        std::string value;
        if (SUCCEEDED(data->GetData(&format, &medium))) {
          if (medium.tymed == TYMED_HGLOBAL) {
            auto bytes = GlobalSize(medium.hGlobal);
            if (bytes && bytes <= 1024 * 1024) {
              if (auto* raw = GlobalLock(medium.hGlobal)) {
                if (format.cfFormat == RegisterClipboardFormatW(L"HTML Format")) {
                  const auto* html = static_cast<const char*>(raw);
                  value.assign(html, strnlen(html, bytes));
                } else {
                  const auto* url = static_cast<const wchar_t*>(raw);
                  value = Utf8FromUtf16(std::wstring(url, wcsnlen(url, bytes / sizeof(wchar_t))).c_str());
                }
                GlobalUnlock(medium.hGlobal);
              }
            }
          }
          ReleaseStgMedium(&medium);
        }
        args.emplace_back(value);
      }
      composited_browser_channel_->InvokeMethod("addressDrop", std::make_unique<V>(args));
      return true;
    });
    if (SUCCEEDED(RegisterDragDrop(workspace, drop))) address_drop_window_ = workspace;
    else OleUninitialize();
    drop->Release();
  }
  SetChildContent(workspace, standalone_browser_ && native_browser_slot_ ? &frame : nullptr);
  // Flutter caches DPI before SetParent and publishes it with WM_SIZE.
  SendMessageW(workspace, WM_DPICHANGED_BEFOREPARENT, 0, 0);
  const RECT initial_view = FlutterClientArea();
  SendMessageW(workspace, WM_SIZE, SIZE_RESTORED,
               MAKELPARAM(initial_view.right, initial_view.bottom));
  if (native_browser_slot_) UpdateFlutterViewport(SIZE_RESTORED);
  SetWindowSubclass(workspace, MainResizeViewProc,
    1, reinterpret_cast<DWORD_PTR>(this));

  if (tab_drag_grip_) {
    pending_detached_grip_ = tab_drag_grip_;
    standalone_show_after_attach_ = true;
    flutter_controller_->ForceRedraw();
  } else if (standby_owner_) {
    const HWND window = GetHandle();
    PostAfterFlutterFrame(kPrepareDetachedBrowser);
    SetTimer(window, kDetachedBrowserTimer, 300, nullptr);
  } else if (standalone_browser_) {
    standalone_show_after_attach_ = true;
    flutter_controller_->ForceRedraw();
  } else {
    PostAfterFlutterFrame(kShowInitialFlutterWindow);
  }

  return true;
}

void FlutterWindow::RequestExit() {
  if (exit_requested_) return;
  if (exit_prepared_) { DestroyWindow(GetHandle()); return; }
  if (!close_channel_) return;
  exit_requested_ = true;
  const HWND window = GetHandle();
  SetPropW(window, L"EcjtuExiting", reinterpret_cast<HANDLE>(1));
  std::vector<HWND> windows{window};
  EnumThreadWindows(GetCurrentThreadId(), [](HWND target, LPARAM data) -> BOOL {
    if (GetPropW(target, L"EcjtuSecondaryWindow") && IsWindowVisible(target))
      reinterpret_cast<std::vector<HWND>*>(data)->push_back(target);
    return TRUE;
  }, reinterpret_cast<LPARAM>(&windows));
  HDWP batch = BeginDeferWindowPos(static_cast<int>(windows.size()));
  for (HWND target : windows) {
    if (!batch) break;
    batch = DeferWindowPos(batch, target, nullptr, 0, 0, 0, 0,
        SWP_HIDEWINDOW | SWP_NOACTIVATE | SWP_NOZORDER | SWP_NOSIZE | SWP_NOMOVE);
  }
  if (!batch || !EndDeferWindowPos(batch)) {
    for (HWND target : windows) ShowWindow(target, SW_HIDE);
  }
  if (!standalone_browser_) {
    EnumWindows([](HWND target, LPARAM) -> BOOL {
      if (!GetPropW(target, ecjtu::browser::kStandaloneBrowserHostProperty) ||
          reinterpret_cast<ULONG_PTR>(GetPropW(target, L"HuazhuLaunchPid")) !=
              GetCurrentProcessId()) return TRUE;
      PostMessageW(target, WM_CLOSE, 0, 0);
      return TRUE;
    }, 0);
  }
  ecjtu::browser::NotifyBrowsers(window, ecjtu::browser::kBrowserHostClosing);
  SetTimer(window, WM_APP + 46, 6500, nullptr);
  close_channel_->InvokeMethod("prepareExit", nullptr,
      std::make_unique<flutter::MethodResultFunctions<flutter::EncodableValue>>(
          [window](const flutter::EncodableValue* value) {
            const auto* ready = value ? std::get_if<bool>(value) : nullptr;
            PostMessage(window, WM_APP + (ready && *ready ? 44 : 45), 0, 0);
          },
          [window](const std::string&, const std::string&,
                   const flutter::EncodableValue*) { PostMessage(window, WM_APP + 45, 0, 0); },
          [window]() { PostMessage(window, WM_APP + 45, 0, 0); }));
}

void FlutterWindow::OnDestroy() {
  RemoveTrayIcon();
  if (browser_tray_mutex_) CloseHandle(std::exchange(browser_tray_mutex_, nullptr));
  if (primary_) RemovePropW(GetHandle(), kPrimaryWindowProperty);
  if (address_drop_window_) {
    RevokeDragDrop(address_drop_window_);
    address_drop_window_ = nullptr;
    OleUninitialize();
  }
  StopPreparingDetachedBrowser();
  RemovePropW(GetHandle(), kPreparedBrowserProperty);
  KillTimer(GetHandle(), kDetachedBrowserTimer);
  if (standalone_browser_) {
    FinishDetachedDrag();
    ecjtu::browser::NotifyBrowsers(GetHandle(), ecjtu::browser::kBrowserHostClosing);
    RemovePropW(GetHandle(), ecjtu::browser::kStandaloneBrowserHostProperty);
  }
  ClearCompositedBrowser();
  RemovePropW(GetHandle(), ecjtu::browser::kBrowserAttachedPaneProperty);
  RemovePropW(GetHandle(), ecjtu::browser::kBrowserTextureHostProperty);
  composited_browser_channel_.reset();
  composited_browser_registrar_.reset();
  RemovePropW(GetHandle(), ecjtu::browser::kBrowserDockSlotProperty);
  native_browser_slot_ = nullptr;
  KillTimer(GetHandle(), kBrowserPaneHealthTimer);
  if (!browser_profile_claim_.empty()) {
    RemovePropW(GetHandle(), browser_profile_claim_.c_str());
    browser_profile_claim_.clear();
  }
  {
    const std::lock_guard lock(browser_activation_mutex);
    browser_activation_replies.erase(GetHandle());
  }
  if (web_pane_resize_timer_) {
    KillTimer(GetHandle(), web_pane_resize_timer_);
    web_pane_resize_timer_ = 0;
  }
  web_pane_resize_result_.reset();

  ai_chat_window_.reset();
  if (close_timeout_) {
    KillTimer(GetHandle(), close_timeout_);
    close_timeout_ = 0;
  }
  StopPaneAnimationClock();
  if (pane_animation_wait_) {
    WaitForThreadpoolWaitCallbacks(pane_animation_wait_, TRUE);
    CloseThreadpoolWait(std::exchange(pane_animation_wait_, nullptr));
  }
  if (pane_animation_timer_)
    CloseHandle(std::exchange(pane_animation_timer_, nullptr));
  if (native_resize_pending_) {
    KillTimer(GetHandle(), kNativeBrowserResizeTimer);
    native_resize_pending_ = false;
  }
  native_splitter_pending_ = false;
  web_pane_channel_.reset();
  close_channel_.reset();
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

namespace {
LRESULT CALLBACK MainResizeViewProc(HWND view, UINT message, WPARAM wparam,
    LPARAM lparam, UINT_PTR id, DWORD_PTR data) {
  auto* owner = reinterpret_cast<FlutterWindow*>(data);
  if (message == WM_DPICHANGED_AFTERPARENT) {
    // The backing surface can keep its size across a monitor transition.
    RECT bounds{};
    if (GetClientRect(view, &bounds) && !IsRectEmpty(&bounds)) {
      SendMessageW(view, WM_DPICHANGED_BEFOREPARENT, 0, 0);
      SendMessageW(view, WM_SIZE, SIZE_RESTORED, MAKELPARAM(bounds.right, bounds.bottom));
    }
  }
  if (message == WM_NCHITTEST && ecjtu::ResizeHitTest(GetParent(view), lparam) != HTCLIENT) {
    return HTTRANSPARENT;
  }
  if (const auto input = owner->ForwardCompositedBrowserInput(view, message, wparam, lparam)) return *input;
  if (message == WM_NCDESTROY) RemoveWindowSubclass(view, MainResizeViewProc, id);
  return DefSubclassProc(view, message, wparam, lparam);
}
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  if (message == RegisterWindowMessageW(L"ECJTU.Tools.Maintenance.Exit.v1")) {
    RequestExit();
    return 0;
  }
  if (window_theme_configured_ &&
      (message == WM_SETTINGCHANGE || message == WM_DWMCOLORIZATIONCOLORCHANGED)) {
    const auto result = Win32Window::MessageHandler(hwnd, message, wparam, lparam);
    const bool applied = SetWindowTheme(window_theme_dark_, true);
    if (close_channel_) close_channel_->InvokeMethod(
        "navigationBackdrop", std::make_unique<flutter::EncodableValue>(applied));
    return result;
  }
  if (ai_chat_window_ && ai_chat_window_->HandleMessage(message)) return 0;
  if (message == WM_ERASEBKGND && native_browser_slot_) {
    if (standalone_browser_) return TRUE;
    if (const auto dc = reinterpret_cast<HDC>(wparam)) {
      const auto client = GetClientArea();
      FillNativePaneBackground(hwnd, dc, client);
    }
    return TRUE;
  }
  if (message == WM_PAINT && native_browser_slot_) {
    // WS_CLIPCHILDREN limits this paint to the exposed host surface.
    PaintNativePaneBackground(hwnd, hwnd);
    return 0;
  }
  if (message == WM_SETCURSOR && !IsZoomed(hwnd)) {
    const int hit = LOWORD(lparam);
    if (hit >= HTLEFT && hit <= HTBOTTOMRIGHT) {
      SetCursor(LoadCursorW(nullptr, hit == HTLEFT || hit == HTRIGHT ? IDC_SIZEWE :
          hit == HTTOP || hit == HTBOTTOM ? IDC_SIZENS :
          hit == HTTOPLEFT || hit == HTBOTTOMRIGHT ? IDC_SIZENWSE : IDC_SIZENESW));
      return TRUE;
    }
  }
  if (message == WM_NCCALCSIZE && wparam != FALSE) {
    auto* metrics = reinterpret_cast<NCCALCSIZE_PARAMS*>(lparam);
    if (native_workspace_live_resize_ && native_browser_slot_ &&
        native_pane_resize_edge_ == ecjtu::PaneResizeEdge::kLeft &&
        metrics->rgrc[0].right == metrics->rgrc[1].right && !IsZoomed(hwnd)) {
      return WVR_ALIGNRIGHT | WVR_ALIGNTOP;
    }
    if (IsZoomed(hwnd)) {
      MONITORINFO info{sizeof(info)};
      if (GetMonitorInfo(MonitorFromWindow(hwnd, MONITOR_DEFAULTTONEAREST), &info)) {
        metrics->rgrc[0] = info.rcWork;
      }
    }
    return 0;
  }
  if (message == WM_ENTERSIZEMOVE &&
      (web_pane_resize_timer_ || web_pane_surface_to_retire_)) {
    web_pane_surface_to_retire_ = 0;
    if (web_pane_resize_timer_) FinishWebPaneResize();
    else FitFlutterSurfaceToClient();
  }
  if (message == WM_WINDOWPOSCHANGING && web_pane_extended_ &&
      !web_pane_applying_resize_ && !IsIconic(hwnd) && !IsZoomed(hwnd)) {
    const auto* next = reinterpret_cast<WINDOWPOS*>(lparam);
    RECT current{};
    if (!(next->flags & SWP_NOSIZE) && GetWindowRect(hwnd, &current) &&
        next->cx != current.right - current.left) {
      web_pane_manually_resized_ = true;
    }
  }
  if (message == WM_ENTERSIZEMOVE && native_ai_animation_start_) StepNativeAiAnimation(true);
  if (message == WM_ENTERSIZEMOVE && !standalone_browser_ &&
      (native_browser_ || native_ai_width_) &&
      !native_animation_running_) {
    GetWindowRect(hwnd, &native_live_resize_anchor_);
    left_resize_surface_span_ = GetClientArea().right + workspace_surface_inset_;
    native_workspace_live_resize_ = true;
    native_workspace_backing_width_ = FlutterClientArea().right;
    if (!native_browser_)
      native_base_client_width_ = std::max(0, static_cast<int>(GetClientArea().right) - native_ai_width_);
    NotifyClientViewport();
  }
  if (message == WM_CANCELMODE || message == WM_CLOSE) {
    dragging_single_tab_ = false;
  }
  if (message == WM_EXITSIZEMOVE && std::exchange(dragging_single_tab_, false)) {
    POINT cursor{};
    if (standalone_browser_ && composited_browser_window_ &&
        GetAsyncKeyState(VK_LBUTTON) >= 0 && GetAsyncKeyState(VK_ESCAPE) >= 0 &&
        GetCursorPos(&cursor)) {
      PostMessageW(composited_browser_window_, ecjtu::browser::kBrowserDropTab,
                   reinterpret_cast<WPARAM>(hwnd), MAKELPARAM(cursor.x, cursor.y));
    }
  }
  if (message == WM_EXITSIZEMOVE && native_workspace_live_resize_) {
    native_workspace_live_resize_ = false;
    native_workspace_backing_width_ = 0;
    native_browser_backing_size_ = {};
    if (native_pane_resize_edge_ != ecjtu::PaneResizeEdge::kNone) {
      native_base_outer_width_ += native_workspace_viewport_width_ - native_base_client_width_;
      native_base_client_width_ = native_workspace_viewport_width_;
    }
    if (native_pane_resize_edge_ == ecjtu::PaneResizeEdge::kRight &&
        (!native_ai_width_ || native_ai_before_browser_)) RememberNativeBrowserWidth();
    native_pane_resize_edge_ = ecjtu::PaneResizeEdge::kNone;
    if (native_browser_ != nullptr) {
      LayoutNativeBrowser();
      if (ecjtu::ResizeTrace::Enabled()) {
        PostMessageW(native_browser_, ecjtu::browser::kFlushBrowserResizeTrace, 0, 0);
        ecjtu::ResizeTrace::Flush();
      }
    } else if (native_ai_width_) {
      LayoutNativeBrowser();
    }
    NotifyClientViewport();
    PostAfterFlutterFrame(kPaneLayoutPresented);
  }
  if ((message == WM_MOVE || message == WM_DISPLAYCHANGE) && native_browser_ &&
      GetPropW(native_browser_, L"HuazhuWorkbenchSurface")) {
    const HMONITOR monitor = MonitorFromWindow(hwnd, MONITOR_DEFAULTTONEAREST);
    if (message == WM_DISPLAYCHANGE || monitor != browser_monitor_) {
      browser_monitor_ = monitor;
      if (native_browser_backing_size_.cx > 0 && native_browser_backing_size_.cy > 0) {
        PostMessageW(native_browser_, ecjtu::browser::kSetBrowserPaneBounds, 0,
                     ecjtu::browser::PackBrowserGeometry(native_browser_backing_size_.cx,
                                                         native_browser_backing_size_.cy));
      }
    }
  }
  if (message == WM_MOVE && native_browser_ && !native_animation_running_ &&
      !IsZoomed(hwnd) && !IsIconic(hwnd)) {
    RECT bounds{};
    if (GetWindowRect(hwnd, &bounds)) native_browser_open_left_ = bounds.left;
  }
  if (message == WM_NCHITTEST) {
    const auto hit = ecjtu::ResizeHitTest(hwnd, lparam);
    if (hit != HTCLIENT) return hit;
  }
  if (message == WM_WINDOWPOSCHANGING && native_workspace_live_resize_ &&
      native_pane_resize_edge_ != ecjtu::PaneResizeEdge::kNone) {
    auto& next = *reinterpret_cast<WINDOWPOS*>(lparam);
    if (!(next.flags & SWP_NOSIZE)) {
      if (native_pane_resize_edge_ == ecjtu::PaneResizeEdge::kLeft &&
          native_browser_slot_ && !(next.flags & SWP_NOMOVE)) {
        next.cx = native_live_resize_anchor_.right - next.x;
      }
      if (!(next.flags & SWP_NOMOVE) &&
          native_pane_resize_edge_ == ecjtu::PaneResizeEdge::kRight) {
        next.cx += next.x - native_live_resize_anchor_.left;
        next.x = native_live_resize_anchor_.left;
      }
    }
  }
  if (message == WM_SIZING) {
    const auto cursor = wparam == WMSZ_LEFT || wparam == WMSZ_RIGHT ? IDC_SIZEWE :
        wparam == WMSZ_TOP || wparam == WMSZ_BOTTOM ? IDC_SIZENS :
        wparam == WMSZ_TOPLEFT || wparam == WMSZ_BOTTOMRIGHT ? IDC_SIZENWSE : IDC_SIZENESW;
    SetCursor(LoadCursorW(nullptr, cursor));
  }
  if (message == WM_SIZING && native_workspace_live_resize_ &&
      !native_animation_running_) {
    native_pane_resize_edge_ = ecjtu::PaneResizeEdgeForSizingEdge(wparam);

    if (native_pane_resize_edge_ != ecjtu::PaneResizeEdge::kNone) {
      auto& proposed = *reinterpret_cast<RECT*>(lparam);
      RECT outer{};
      GetWindowRect(hwnd, &outer);
      const int frame = outer.right - outer.left - GetClientArea().right;
      const UINT dpi = GetDpiForWindow(hwnd);
      const int left = native_pane_resize_edge_ == ecjtu::PaneResizeEdge::kRight
          ? native_live_resize_anchor_.left : proposed.left;
      const int client = proposed.right - left - frame - native_ai_width_;
      const int minimum_browser = MulDiv(380, dpi, 96);
      const int divider = std::max(1, MulDiv(1, dpi, 96));
      if (!native_browser_) {
        if (native_pane_resize_edge_ == ecjtu::PaneResizeEdge::kRight) {
          proposed.left = left;
          proposed.right = std::max(proposed.right, static_cast<LONG>(
              left + frame + native_base_client_width_ + MulDiv(320, dpi, 96)));
        } else {
          proposed.left = std::min(proposed.left, static_cast<LONG>(
              proposed.right - frame - native_ai_width_ - MulDiv(360, dpi, 96)));
        }
        return TRUE;
      }
      if (native_pane_resize_edge_ == ecjtu::PaneResizeEdge::kRight &&
          native_ai_width_ > 0 && !native_ai_before_browser_) {
        proposed.left = left;
        proposed.right = std::max(proposed.right,
            static_cast<LONG>(left + frame + native_base_client_width_ + divider +
                              native_browser_width_ + MulDiv(320, dpi, 96)));
        return TRUE;
      }
      const auto layout = ecjtu::ResolvePaneResize(native_pane_resize_edge_,
          client, native_browser_width_, native_base_client_width_, MulDiv(360, dpi, 96),
          minimum_browser, divider);
      const int next_client = layout.client_width + native_ai_width_;
      if (native_pane_resize_edge_ == ecjtu::PaneResizeEdge::kLeft) {
        proposed.left = proposed.right - next_client - frame;
      } else {
        proposed.left = native_live_resize_anchor_.left;
        proposed.right = proposed.left + next_client + frame;
      }
      return TRUE;
    }
  }
  if (message == WM_GETMINMAXINFO) {
    auto info = reinterpret_cast<MINMAXINFO*>(lparam);
    ecjtu::ApplyMaximizedWorkArea(hwnd, info);
    UINT dpi = GetDpiForWindow(hwnd);
    if (dpi == 0) dpi = 96;
    const double scale = dpi / 96.0;
    if (standalone_browser_) {
      info->ptMinTrackSize.x = MulDiv(360, dpi, 96);
      info->ptMinTrackSize.y = GetSystemMetricsForDpi(SM_CYMINTRACK, dpi) +
          ecjtu::browser::BrowserToolbarHeightInPixels(hwnd, dpi);
      return 0;
    }
    LONG minimum_width = static_cast<LONG>(360.0 * scale);
    if (native_browser_ != nullptr && !native_animation_running_) {
      minimum_width = static_cast<LONG>(746.0 * scale) + native_ai_width_;
    } else if (web_pane_extended_ && !web_pane_applying_resize_) {
      RECT outer{}, client{};
      GetWindowRect(hwnd, &outer);
      GetClientRect(hwnd, &client);
      const int non_client_width = (outer.right - outer.left) -
          (client.right - client.left);
      const int original_client_width = std::max(
          0, web_pane_base_width_ - non_client_width);
      const int workspace_minimum = std::min(
          static_cast<int>(std::lround(360.0 * scale)),
          original_client_width);
      minimum_width = std::max(
          minimum_width,
          static_cast<LONG>(workspace_minimum +
                            std::lround(361.0 * scale) + non_client_width));
    }
    MONITORINFO monitor{sizeof(MONITORINFO)};
    if (GetMonitorInfo(MonitorFromWindow(hwnd, MONITOR_DEFAULTTONEAREST), &monitor)) {
      minimum_width = std::min(minimum_width, monitor.rcWork.right - monitor.rcWork.left);
      RECT outer{};
      if (native_browser_ && !IsZoomed(hwnd) && GetWindowRect(hwnd, &outer)) {
        info->ptMaxTrackSize.x = std::max({
            info->ptMaxTrackSize.x,
            monitor.rcWork.right - outer.left,
            outer.right - monitor.rcWork.left,
        });
      }
    }
    info->ptMinTrackSize.x = minimum_width;
    info->ptMinTrackSize.y = static_cast<LONG>(640.0 * scale);
    return 0;
  }
  if (message == WM_ENTERSIZEMOVE && web_pane_extended_) {
    RECT outer{};
    GetWindowRect(hwnd, &outer);
    web_pane_sizing_ = false;
    web_pane_size_before_drag_ = {
        outer.right - outer.left, outer.bottom - outer.top};
    RECT client{};
    GetClientRect(hwnd, &client);
    UINT dpi = GetDpiForWindow(hwnd);
    if (dpi == 0) dpi = 96;
    const int divider_width =
        std::max(1, static_cast<int>(std::lround(dpi / 96.0)));
    const int total = client.right - client.left;
    if (web_pane_workspace_width_ <= 0 ||
        web_pane_workspace_width_ >= total) {
      web_pane_workspace_width_ = std::max(
          0, total - web_pane_pane_width_ - divider_width);
    }
    web_pane_pane_width_ = std::max(
        0, total - web_pane_workspace_width_ - divider_width);
    web_pane_resize_pane_width_ = web_pane_pane_width_;
    web_pane_resize_left_ = false;
    RemovePropW(hwnd, L"EcjtuFixedLeftResizePaneWidth");
  }
  if (message == WM_SIZING && web_pane_extended_) {
    web_pane_sizing_ = true;
    const UINT edge = static_cast<UINT>(wparam);
    const bool sizing_left = edge == WMSZ_LEFT || edge == WMSZ_TOPLEFT ||
                             edge == WMSZ_BOTTOMLEFT;
    const bool sizing_right = edge == WMSZ_RIGHT || edge == WMSZ_TOPRIGHT ||
                              edge == WMSZ_BOTTOMRIGHT;
    if (sizing_left || sizing_right) {
      web_pane_resize_left_ = sizing_left;
      auto proposed = reinterpret_cast<RECT*>(lparam);
      RECT outer{}, client{};
      GetWindowRect(hwnd, &outer);
      GetClientRect(hwnd, &client);
      UINT dpi = GetDpiForWindow(hwnd);
      if (dpi == 0) dpi = 96;
      const double scale = dpi / 96.0;
      const int non_client_width =
          (outer.right - outer.left) - (client.right - client.left);
      const int minimum_workspace = std::min(
          static_cast<int>(std::lround(360.0 * scale)),
          std::max(0, web_pane_base_width_ - non_client_width));
      const int minimum_pane =
          static_cast<int>(std::lround(360.0 * scale));
      const int divider_width =
          std::max(1, static_cast<int>(std::lround(scale)));
      int client_width = std::max(
          0, static_cast<int>(proposed->right - proposed->left) -
                 non_client_width);

      if (sizing_left) {
        const int fixed_pane = std::max(
            minimum_pane, web_pane_resize_pane_width_ > 0
                              ? web_pane_resize_pane_width_
                              : web_pane_pane_width_);
        SetPropW(hwnd, L"EcjtuFixedLeftResizePaneWidth",
                 reinterpret_cast<HANDLE>(static_cast<INT_PTR>(fixed_pane)));
        client_width = std::max(
            client_width, minimum_workspace + divider_width + fixed_pane);
        proposed->left = proposed->right - client_width - non_client_width;
        const int workspace_width =
            client_width - divider_width - fixed_pane;
        if (workspace_width != web_pane_workspace_width_) {
          web_pane_workspace_width_ = workspace_width;
          web_pane_pane_width_ = fixed_pane;
        }
      } else {
        RemovePropW(hwnd, L"EcjtuFixedLeftResizePaneWidth");
        const int fixed_workspace = std::max(
            minimum_workspace, web_pane_workspace_width_);
        client_width = std::max(
            client_width, fixed_workspace + divider_width + minimum_pane);
        proposed->right = proposed->left + client_width + non_client_width;
        web_pane_workspace_width_ = fixed_workspace;
        web_pane_pane_width_ =
            client_width - fixed_workspace - divider_width;
      }
      return TRUE;
    }
  }
  if (message == WM_EXITSIZEMOVE && web_pane_extended_) {
    if (web_pane_sizing_) {
      RECT outer{};
      if (GetWindowRect(hwnd, &outer) &&
          outer.right - outer.left != web_pane_size_before_drag_.cx) {
        web_pane_manually_resized_ = true;
      }
      web_pane_sizing_ = false;
    }
    RemovePropW(hwnd, L"EcjtuFixedLeftResizePaneWidth");
    RECT client{};
    GetClientRect(hwnd, &client);
    UINT dpi = GetDpiForWindow(hwnd);
    if (dpi == 0) dpi = 96;
    const int divider_width =
        std::max(1, static_cast<int>(std::lround(dpi / 96.0)));
    const int total = client.right - client.left;
    web_pane_workspace_width_ =
        std::clamp(web_pane_workspace_width_, 0, total);
    web_pane_pane_width_ = std::max(
        0, total - web_pane_workspace_width_ - divider_width);
    NotifyWebPaneWorkspaceWidth(web_pane_workspace_width_);
    web_pane_resize_pane_width_ = 0;
    web_pane_resize_left_ = false;
    NotifyClientViewport();
  }
  if (standalone_browser_ &&
      (message == kShowInitialFlutterWindow || message == kShowPreparedBrowser ||
       message == kShowDetachedBrowser || message == kConnectPreparedBrowser) &&
      GetPropW(hwnd, L"HuazhuBrowserCloseAccepted")) return 0;
  if (message == kShowInitialFlutterWindow) {
    if (exit_requested_) return 0;
    if (!standalone_browser_) {
      const HWND workspace = GetChildContent();
      // A redirected child keeps the Flutter swap chain out of the parent's
      // resize blit. Toggling WS_EX_LAYERED during a drag loses the previous frame.
      if (workspace && native_browser_slot_ &&
          !(GetClassLongPtrW(workspace, GCL_STYLE) & (CS_OWNDC | CS_CLASSDC))) {
        const LONG_PTR styles = GetWindowLongPtrW(workspace, GWL_EXSTYLE);
        if (!(styles & WS_EX_LAYERED)) {
          SetWindowLongPtrW(workspace, GWL_EXSTYLE, styles | WS_EX_LAYERED);
          if (SetLayeredWindowAttributes(workspace, 0, 255, LWA_ALPHA)) {
            SetWindowPos(workspace, nullptr, 0, 0, 0, 0,
                         SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE | SWP_NOZORDER |
                             SWP_FRAMECHANGED);
          } else
            SetWindowLongPtrW(workspace, GWL_EXSTYLE, styles);
        }
      }
      Show();
    } else if (!composited_browser_state_.empty()) {
      standalone_show_after_attach_ = false;
      if (const auto grip = std::exchange(pending_detached_grip_, {})) {
        RevealDraggedBrowser(*grip, detached_standby_parent_);
      } else {
        if (standalone_show_activated_) {
          ShowWindow(hwnd, SW_SHOW);
          SetForegroundWindow(hwnd);
        } else {
          SetWindowPos(hwnd, HWND_BOTTOM, 0, 0, 0, 0,
                       SWP_SHOWWINDOW | SWP_NOACTIVATE | SWP_NOMOVE | SWP_NOSIZE);
        }
      }
    } else {
      standalone_show_after_attach_ = true;
    }
    return 0;
  }
  if (message == kAttachNativeBrowser) {
    const HWND pane = reinterpret_cast<HWND>(wparam);
    const int attempt = ecjtu::browser::BrowserGeometryFirst(lparam);
    if (attempt && attempt != browser_sidebar_attempt_) return 1;
    if (AttachNativeBrowser(pane, ecjtu::browser::BrowserGeometrySecond(lparam)))
      PostMessageW(pane, ecjtu::browser::kBrowserPaneAttached,
                   reinterpret_cast<WPARAM>(hwnd), 0);
    return 1;
  }
  if (message == ecjtu::browser::kBrowserCloseAccepted) {
    if (standalone_browser_ && native_browser_ &&
        reinterpret_cast<HWND>(wparam) == native_browser_) {
      SetPropW(hwnd, L"HuazhuBrowserCloseAccepted", reinterpret_cast<HANDLE>(1));
      standalone_show_after_attach_ = false;
      pending_detached_grip_.reset();
      if (browser_close_start_) return 2;
      if (CanFadeBrowser(hwnd)) {
        browser_close_start_ = PaneAnimationTime();
        StartPaneAnimationClock();
        return 2;
      }
      ShowWindow(hwnd, SW_HIDE);
      return 1;
    }
    return 0;
  }
  if (message == ecjtu::browser::kRequestBrowserPaneClose) {
    const HWND pane = reinterpret_cast<HWND>(wparam);
    if (pane == native_browser_) {
      if (web_pane_channel_) {
        web_pane_channel_->InvokeMethod("browserPlacementChanged",
            std::make_unique<flutter::EncodableValue>(lparam == 1));
      }
      native_browser_close_requested_ = pane;
      if (!native_animation_closing_) DetachNativeBrowser(pane);
    } else if (GetParent(pane) == ecjtu::browser::BrowserPaneParent(hwnd)) {
      PostMessageW(pane, ecjtu::browser::kFinishBrowserPaneClose,
                   reinterpret_cast<WPARAM>(hwnd), 0);
    }
    return 0;
  }
  if (message == WM_TIMER && wparam == kBrowserPaneHealthTimer) {
    if (standalone_browser_) {
      if (!owner_close_requested_ && WorkbenchClosed()) {
        owner_close_requested_ = true;
        PostMessageW(hwnd, WM_CLOSE, 0, 0);
        return 0;
      }
      if (!tray_registered_) AddTrayIcon();
    }
    if (native_browser_ && GetParent(native_browser_) != ecjtu::browser::BrowserPaneParent(hwnd) &&
        !native_animation_closing_) {
      DetachNativeBrowser(native_browser_);
    } else if (native_browser_ && composited_browser_state_.empty() &&
               GetPropW(native_browser_, L"HuazhuWorkbenchSurface")) {
      PostMessageW(native_browser_, ecjtu::browser::kBrowserPaneAttached,
                   reinterpret_cast<WPARAM>(hwnd), 0);
    } else if (native_browser_reveal_deadline_ &&
               GetTickCount64() >= native_browser_reveal_deadline_) {
      FinishNativeBrowserReveal();
    } else if (native_browser_ && !composited_page_visible_ &&
               !GetPropW(native_browser_, ecjtu::browser::kBrowserDirectViewportProperty) &&
               !native_animation_closing_ &&
               GetPropW(native_browser_, L"HuazhuWorkbenchSurface")) {
      PostMessageW(native_browser_, ecjtu::browser::kBrowserPaneAttached,
                   reinterpret_cast<WPARAM>(hwnd), 0);
      PostMessageW(native_browser_, ecjtu::browser::kSetBrowserPaneBounds, 0,
                   ecjtu::browser::PackBrowserGeometry(native_browser_backing_size_.cx,
                                                        native_browser_backing_size_.cy));
    }
    return 0;
  }
  if (message == kPaneLayoutPresented) {
    if (IsIconic(hwnd) || !native_browser_slot_ || native_animation_running_ ||
        native_ai_animation_start_ || native_workspace_live_resize_ ||
        native_splitter_dragging_ || browser_fullscreen_) return 0;
    LayoutNativeBrowser();
    NotifyClientViewport();
    // A posted resize records the requested size, not the size adopted
    // by the remote HWND. Check the latter once the reveal has presented.
    if (native_browser_ && GetParent(native_browser_) == native_browser_slot_ &&
        GetPropW(native_browser_, ecjtu::browser::kBrowserDirectViewportProperty)) {
      RECT frame{}, page{};
      POINT origin{};
      MapWindowPoints(native_browser_, native_browser_slot_, &origin, 1);
      if (GetClientRect(native_browser_slot_, &frame) &&
          GetClientRect(native_browser_, &page) && !IsRectEmpty(&frame) &&
          (origin.x || origin.y || !EqualRect(&frame, &page))) {
        native_browser_backing_size_ = {};
        LayoutNativeBrowser();
      }
    }
    RedrawWindow(hwnd, nullptr, nullptr,
                 RDW_INVALIDATE | RDW_ALLCHILDREN | RDW_NOERASE);
    if (flutter_controller_) flutter_controller_->ForceRedraw();
    return 0;
  }
  if (message == kBrowserPopupDrawn) {
    if (wparam != popup_revision_) return 0;
    if (popup_ready_) {
      // The GPU may have submitted the backing frame before DWM presents it.
      if (pending_popup_bounds_ && !browser_popup_bounds_ && IsWindowVisible(hwnd))
        DwmFlush();
      browser_popup_bounds_ = pending_popup_bounds_;
      if (!browser_popup_bounds_) browser_submenus_.clear();
    }
    UpdateDirectBrowserPopupRegion();
    if (auto ready = std::move(popup_ready_)) ready->Success();
    return 0;
  }
  if (message == kBrowserQueryFailed) {
    auto pending = composited_queries_.extract(static_cast<int>(wparam));
    if (!pending.empty()) {
      if (lparam) pending.mapped()->NotImplemented();
      else pending.mapped()->Success();
    }
    return 0;
  }
  if (message == kBrowserActivationReply) {
    std::vector<BrowserActivationReply> replies;
    {
      const std::lock_guard lock(browser_activation_mutex);
      const auto queue = browser_activation_replies.find(hwnd);
      if (queue != browser_activation_replies.end()) replies.swap(queue->second);
    }
    for (auto& reply : replies) reply.result->Success(reply.value);
    return 0;
  }
  if (message == ecjtu::browser::kBrowserCompositedPageFrame ||
      message == ecjtu::browser::kBrowserCompositedPopupFrame) {
    const auto pane = LongToHandle(ecjtu::browser::BrowserGeometryFirst(wparam));
    using V = flutter::EncodableValue;
    const auto active = composited_browser_state_.find(V("active"));
    const auto tab = static_cast<int32_t>(ecjtu::browser::BrowserGeometrySecond(wparam));
    if (native_browser_ && native_browser_ == pane && !native_animation_closing_ &&
        active != composited_browser_state_.end() && active->second == V(tab)) {
      ReceiveCompositedFrame(message == ecjtu::browser::kBrowserCompositedPopupFrame,
                              reinterpret_cast<HANDLE>(lparam), tab);
    }
    return 0;
  }
  if (message == kCompositedBrowserFrameDrawn) {
    if (native_browser_ && native_browser_ == reinterpret_cast<HWND>(wparam) &&
        composited_page_visible_ && !composited_browser_visible_ && !composited_browser_requires_native_) {
      composited_browser_visible_ = true;
      SetPropW(hwnd, ecjtu::browser::kBrowserTextureHostProperty,
               reinterpret_cast<HANDLE>(ecjtu::browser::kBrowserTextureHostPresenting));
      if (native_browser_reveal_deadline_) FinishNativeBrowserReveal();
      else LayoutNativeBrowser();
    }
    return 0;
  }
  if (message == kPrepareDetachedBrowser) {
    if (standby_owner_) {
      if (!browser_profile_claim_.empty() &&
          GetPropW(standby_owner_, browser_profile_claim_.c_str())) {
        SetPropW(hwnd, kPreparedBrowserProperty, standby_owner_);
      }
    } else if (!standalone_browser_) {
      if (wparam && standby_process_ && GetProcessId(standby_process_) ==
              static_cast<DWORD>(wparam)) {
        StopPreparingDetachedBrowser();
      }
      PrepareDetachedBrowser();
    }
    return 0;
  }
  if (message == kShowDetachedBrowser && standalone_browser_) {
    const POINT grip{GET_X_LPARAM(lparam), GET_Y_LPARAM(lparam)};
    pending_detached_grip_ = grip;
    standalone_show_after_attach_ = true;
    PostMessageW(hwnd, kConnectPreparedBrowser, wparam, 0);
    return 0;
  }
  if (detached_move_offset_) {
    const bool tick = message == WM_TIMER && wparam == kDetachedFollowTimer;
    const bool cancel = message == WM_CANCELMODE ||
        (message == WM_KEYDOWN && wparam == VK_ESCAPE) ||
        (tick && GetAsyncKeyState(VK_ESCAPE) < 0);
    if (cancel || tick || message == WM_MOUSEMOVE || message == WM_NCMOUSEMOVE ||
        message == WM_LBUTTONUP || message == WM_NCLBUTTONUP) {
      POINT cursor{};
      if (cancel || !GetCursorPos(&cursor)) {
        FinishDetachedDrag();
        return 0;
      }
      const auto offset = *detached_move_offset_;
      const int x = cursor.x - offset.x;
      const int y = cursor.y - offset.y;
      RECT current{};
      if (!GetWindowRect(hwnd, &current) || current.left != x || current.top != y) {
        SetWindowPos(hwnd, nullptr, x, y, 0, 0,
                     SWP_NOSIZE | SWP_NOZORDER | SWP_NOACTIVATE);
      }
      if (message == WM_LBUTTONUP || message == WM_NCLBUTTONUP ||
          GetAsyncKeyState(VK_LBUTTON) >= 0) {
        FinishDetachedDrag();
        if (composited_browser_window_) {
          PostMessageW(composited_browser_window_, ecjtu::browser::kBrowserDropTab,
                       reinterpret_cast<WPARAM>(hwnd), MAKELPARAM(cursor.x, cursor.y));
        }
      }
      return 0;
    }
  }
  if (message == kShowPreparedBrowser && standalone_browser_) {
    const bool popup = (lparam & 1) != 0;
    const bool activate = (lparam & 2) != 0;
    RECT bounds{};
    if (GetWindowRect(hwnd, &bounds)) {
      const UINT dpi = GetDpiForWindow(hwnd);
      const int width = MulDiv(popup ? 840 : 900, dpi, 96);
      const int height = MulDiv(popup ? 720 : 680, dpi, 96);
      MONITORINFO monitor{sizeof(monitor)};
      if (GetMonitorInfoW(MonitorFromWindow(hwnd, MONITOR_DEFAULTTONEAREST), &monitor)) {
        const auto& work = monitor.rcWork;
        const int fit_width = std::min(width, static_cast<int>(work.right - work.left));
        const int fit_height = std::min(height, static_cast<int>(work.bottom - work.top));
        SetWindowPos(hwnd, activate ? HWND_TOP : HWND_BOTTOM,
                     work.left + (work.right - work.left - fit_width) / 2,
                     work.top + (work.bottom - work.top - fit_height) / 2,
                     fit_width, fit_height, SWP_NOACTIVATE);
      }
    }
    standalone_show_activated_ = activate;
    standalone_show_after_attach_ = true;
    PostMessageW(hwnd, kConnectPreparedBrowser, wparam, 0);
    return 0;
  }
  if (message == kConnectPreparedBrowser && standalone_browser_) {
    const int tab = std::exchange(pending_detached_tab_, 0);
    const int adopt = std::exchange(pending_browser_window_, 0);
    if (tab > 0 || adopt > 0) {
      const HWND source = reinterpret_cast<HWND>(wparam);
      const auto browser = adopt > 0 ? source
          : ecjtu::browser::FindBrowserForProfile(browser_profile_claim_, source);
      const auto request = adopt > 0 ? "{\"window\":" + std::to_string(adopt) + "}"
                                     : "{\"tab\":" + std::to_string(tab) + "}";
      try {
        std::thread([browser, hwnd, request, property = browser_profile_claim_] {
          if (browser && GetPropW(hwnd, property.c_str()) &&
              GetPropW(browser, property.c_str())) {
            ecjtu::browser::SendBrowserPayload(
                browser, hwnd, ecjtu::browser::kBrowserStandaloneConnect, request);
          }
        }).detach();
      } catch (const std::system_error&) {
        PostMessageW(hwnd, WM_CLOSE, 0, 0);
      }
    }
    return 0;
  }
  if (message == WM_TIMER && wparam == kDetachedBrowserTimer) {
    if (standby_owner_) {
      if (!IsWindow(standby_owner_) ||
          (!browser_profile_claim_.empty() &&
           !GetPropW(standby_owner_, browser_profile_claim_.c_str()))) {
        PostMessageW(hwnd, WM_CLOSE, 0, 0);
      }
    } else if (native_browser_ || GetTickCount64() >= detached_browser_connect_deadline_) {
      KillTimer(hwnd, kDetachedBrowserTimer);
      if (!native_browser_) PostMessageW(hwnd, WM_CLOSE, 0, 0);
    }
    return 0;
  }
  if (message == WM_COPYDATA) {
    const auto* request = reinterpret_cast<const COPYDATASTRUCT*>(lparam);
    const auto browser = reinterpret_cast<HWND>(wparam);
    if (request && request->dwData == kBrowserTakePreparedWindow) {
      if (!standby_owner_ || !GetPropW(hwnd, kPreparedBrowserProperty) ||
          !request->lpData || request->cbData != sizeof(PreparedBrowserRequest) ||
          !GetPropW(browser, browser_profile_claim_.c_str())) return FALSE;
      const auto& next = *static_cast<const PreparedBrowserRequest*>(request->lpData);
      const bool adopt = next.window > 0 && !next.tab && ecjtu::browser::IsBrowserWindow(browser);
      const bool drag = next.tab > 0 && !next.window &&
          ecjtu::browser::IsDevelopmentBrowserHost(browser);
      if (!adopt && !drag) return FALSE;
      RemovePropW(hwnd, kPreparedBrowserProperty);
      const HWND owner = std::exchange(standby_owner_, nullptr);
      if (drag) {
        detached_standby_parent_ = owner;
      } else {
        PostMessageW(owner, kPrepareDetachedBrowser, GetCurrentProcessId(), 0);
      }
      pending_detached_tab_ = next.tab;
      pending_browser_window_ = next.window;
      detached_browser_connect_deadline_ = GetTickCount64() + 6000;
      if (drag) {
        PostMessageW(hwnd, kShowDetachedBrowser, wparam,
                     MAKELPARAM(next.grip.x, next.grip.y));
      } else {
        PostMessageW(hwnd, kShowPreparedBrowser, wparam,
                     (next.popup ? 1 : 0) | (next.activate ? 2 : 0));
      }
      return TRUE;
    }
    if (request && (request->dwData == ecjtu::browser::kBrowserCompositedChrome ||
                    request->dwData == ecjtu::browser::kBrowserCompositedReply ||
                    request->dwData == ecjtu::browser::kBrowserCompositedContextMenu ||
                    request->dwData == ecjtu::browser::kBrowserToolbarMenu)) {
      if (!composited_browser_channel_ || !native_browser_ || !request->lpData ||
          request->cbData > 1024 * 1024 || browser_profile_claim_.empty() ||
          !ecjtu::browser::IsBrowserWindow(browser) ||
          GetPropW(native_browser_, ecjtu::browser::kBrowserPaneOwnerProperty) != browser ||
          !GetPropW(browser, browser_profile_claim_.c_str()) ||
          GetPropW(browser, ecjtu::browser::kBrowserDockProperty) != hwnd) return FALSE;
      DWORD browser_process = 0;
      DWORD pane_process = 0;
      GetWindowThreadProcessId(browser, &browser_process);
      GetWindowThreadProcessId(native_browser_, &pane_process);
      if (!browser_process || browser_process != pane_process) return FALSE;
      auto decoded = flutter::StandardMessageCodec::GetInstance().DecodeMessage(
          static_cast<const uint8_t*>(request->lpData), request->cbData);
      if (request->dwData == ecjtu::browser::kBrowserCompositedContextMenu) {
        if (!decoded || !std::holds_alternative<flutter::EncodableMap>(*decoded))
          return FALSE;
        composited_browser_channel_->InvokeMethod("pageContextMenu", std::move(decoded));
        return TRUE;
      }
      if (request->dwData == ecjtu::browser::kBrowserToolbarMenu) {
        if (!decoded || !std::holds_alternative<flutter::EncodableMap>(*decoded))
          return FALSE;
        composited_browser_channel_->InvokeMethod("toolbarMenu", std::move(decoded));
        return TRUE;
      }
      const auto* state = decoded ? std::get_if<flutter::EncodableMap>(decoded.get()) : nullptr;
      if (!state) return FALSE;
      if (request->dwData == ecjtu::browser::kBrowserCompositedReply) {
        if (browser != composited_browser_window_) return FALSE;
        using V = flutter::EncodableValue;
        const auto id = state->find(V("id"));
        const auto value = state->find(V("value"));
        const auto supported = state->find(V("supported"));
        const auto* key = id == state->end() ? nullptr : std::get_if<int32_t>(&id->second);
        if (!key || value == state->end()) return FALSE;
        auto pending = composited_queries_.extract(*key);
        if (!pending.empty()) {
          if (supported != state->end() && supported->second == V(false))
            pending.mapped()->NotImplemented();
          else pending.mapped()->Success(value->second);
        }
        return TRUE;
      }
      using V = flutter::EncodableValue;
      const auto tabs = state->find(V("tabs"));
      const auto* rows = tabs == state->end() ? nullptr : std::get_if<flutter::EncodableList>(&tabs->second);
      if (rows && rows->empty() && browser == composited_browser_window_) {
        if (!native_animation_closing_) DetachNativeBrowser(native_browser_);
        return TRUE;
      }
      composited_browser_window_ = browser;
      const auto previous_tab = composited_browser_state_.find(V("active"));
      const auto next_tab = state->find(V("active"));
      if (previous_tab != composited_browser_state_.end() &&
          (next_tab == state->end() || next_tab->second != previous_tab->second) &&
          (browser_popup_bounds_ || pending_popup_bounds_)) {
        ++popup_revision_;
        pending_popup_bounds_.reset();
        browser_popup_bounds_.reset();
        browser_submenus_.clear();
        UpdateDirectBrowserPopupRegion();
        if (auto ready = std::move(popup_ready_)) ready->Success();
      }
      composited_browser_state_ = *state;
      const auto take_frame = [this](const char* key) -> HANDLE {
        const auto entry = composited_browser_state_.extract(V(key));
        if (entry.empty()) return nullptr;
        const auto* handle = std::get_if<int64_t>(&entry.mapped());
        return handle ? reinterpret_cast<HANDLE>(*handle) : nullptr;
      };
      const auto page = take_frame("compositedPageHandle");
      const auto popup = take_frame("compositedPopupHandle");
      if (!native_animation_closing_) {
        const auto entry = state->find(V("active"));
        const auto* tab = entry == state->end() ? nullptr : std::get_if<int32_t>(&entry->second);
        if (tab) {
          if (page) ReceiveCompositedFrame(false, page, *tab, false);
          ReceiveCompositedFrame(true, popup, *tab, false);
        }
      }
      const auto uses_native_surface = [&state](const char* key) {
        const auto flag = state->find(V(key));
        return flag != state->end() && flag->second == V(true);
      };
      if (uses_native_surface("directViewport") &&
          !uses_native_surface("allowScreenshots")) {
        DWORD affinity = WDA_NONE;
        if (!browser_previous_display_affinity_ &&
            GetWindowDisplayAffinity(hwnd, &affinity) &&
            SetWindowDisplayAffinity(hwnd, WDA_MONITOR)) {
          browser_previous_display_affinity_ = affinity;
        }
      } else if (browser_previous_display_affinity_) {
        SetWindowDisplayAffinity(hwnd, *browser_previous_display_affinity_);
        browser_previous_display_affinity_.reset();
      }
      SetBrowserFullscreen(uses_native_surface("textureFullscreen"));
      const bool uses_chrome_widget = uses_native_surface("nativeChromeCapture");
      const bool widget_mode_changed =
          std::exchange(composited_browser_uses_chrome_widget_, uses_chrome_widget) != uses_chrome_widget;
      const bool required_native = std::exchange(composited_browser_requires_native_,
          !uses_chrome_widget && (uses_native_surface("inspecting") || uses_native_surface("nativePage")));
      if (composited_browser_requires_native_ && composited_browser_visible_) {
        composited_browser_visible_ = false;
        SetPropW(hwnd, ecjtu::browser::kBrowserTextureHostProperty,
                 reinterpret_cast<HANDLE>(ecjtu::browser::kBrowserTextureHostAvailable));
        LayoutNativeBrowser();
      } else if (widget_mode_changed) {
        LayoutNativeBrowser();
      }
      if (required_native != composited_browser_requires_native_) NotifyClientViewport();
      PublishCompositedBrowserState();
      return TRUE;
    }
    if (request && request->dwData >= ecjtu::browser::kBrowserAutomationChunk &&
        request->dwData <= ecjtu::browser::kBrowserAutomationEnd &&
        web_pane_channel_ && request->lpData && request->cbData && request->cbData <= 128 * 1024 &&
        !browser_profile_claim_.empty() && ecjtu::browser::IsBrowserWindow(browser) &&
        GetPropW(browser, browser_profile_claim_.c_str())) {
      DWORD process = 0;
      GetWindowThreadProcessId(browser, &process);
      using Value = flutter::EncodableValue;
      const auto* data = static_cast<const uint8_t*>(request->lpData);
      flutter::EncodableMap arguments{
          {Value("source"), Value(static_cast<int64_t>(process))},
          {Value("kind"), Value(static_cast<int32_t>(
              request->dwData - ecjtu::browser::kBrowserAutomationChunk))},
          {Value("payload"), Value(std::vector<uint8_t>(data, data + request->cbData))}};
      web_pane_channel_->InvokeMethod("developmentBrowserAutomationReply",
          std::make_unique<Value>(std::move(arguments)));
      return TRUE;
    }
    if (request && request->dwData == ecjtu::browser::kBrowserShortcutRequest &&
        web_pane_channel_ && request->lpData && request->cbData && request->cbData <= 2048 &&
        !browser_profile_claim_.empty() && ecjtu::browser::IsBrowserWindow(browser) &&
        GetPropW(browser, browser_profile_claim_.c_str())) {
      using Value = flutter::EncodableValue;
      flutter::EncodableMap arguments{
          {Value("browser"), Value(static_cast<int64_t>(reinterpret_cast<intptr_t>(browser)))},
          {Value("payload"), Value(std::string(static_cast<const char*>(request->lpData),
                                              request->cbData))}};
      web_pane_channel_->InvokeMethod("developmentBrowserShortcut",
          std::make_unique<Value>(std::move(arguments)));
      return TRUE;
    }
  }
  if (message == kDetachNativeBrowser) {
    DetachNativeBrowser(reinterpret_cast<HWND>(wparam));
    return 1;
  }
  if (message == kMoveNativeSplitter &&
      (native_browser_ || native_ai_width_) && !native_animation_running_) {
    if (!std::exchange(native_splitter_dragging_, true)) NotifyClientViewport();
    const HWND splitter = reinterpret_cast<HWND>(lparam);
    const bool needs_timer = !native_splitter_pending_;
    native_splitter_pending_x_ = static_cast<int>(wparam);
    native_splitter_pending_ = true;
    native_splitter_pending_ai_ = splitter && splitter == native_ai_splitter_;
    if (needs_timer && !PostMessageW(hwnd, kCommitNativeDivider, 0, 0))
      SendMessageW(hwnd, kCommitNativeDivider, 0, 0);
    return 1;
  }
  if (message == kEndNativeSplitter) {
    const HWND splitter = reinterpret_cast<HWND>(lparam);
    if (std::exchange(native_splitter_pending_, false)) {
      if (native_splitter_pending_ai_) ResizeNativeAiDivider(native_splitter_pending_x_);
      else ApplyNativeSplitterPosition(native_splitter_pending_x_);
    }
    if (std::exchange(native_splitter_dragging_, false)) NotifyClientViewport();
    const bool changes_browser = splitter == native_ai_splitter_ ? native_ai_width_ > 0
        : splitter == native_splitter_ && !native_ai_before_browser_;
    if (changes_browser) RememberNativeBrowserWidth();
    if (!native_browser_ || splitter == native_ai_splitter_) return 1;
    native_resize_dragging_ = false;
    RECT client{};
    GetClientRect(hwnd, &client);
    native_base_client_width_ =
        static_cast<int>(client.right - client.left) - native_ai_width_ - native_browser_width_ -
        std::max(1, MulDiv(1, GetDpiForWindow(hwnd), 96));
    RECT outer{};
    GetWindowRect(hwnd, &outer);
    native_base_outer_width_ = native_base_client_width_ + native_ai_width_ +
        (outer.right - outer.left) - (client.right - client.left);
    LayoutNativeBrowser();
    return 1;
  }
  if (message == kResizeNativeBrowser) {
    if (!native_resize_dragging_) {
      if (native_animation_running_) {
        native_animation_running_ = false;
      }
      native_resize_dragging_ = true;
      GetWindowRect(hwnd, &native_resize_drag_outer_rect_);
      RECT client{};
      GetClientRect(hwnd, &client);
      UINT dpi = GetDpiForWindow(hwnd);
      if (dpi == 0) dpi = 96;
      const int total = client.right - client.left;
      const int minimum_workspace =
          static_cast<int>(360.0 * dpi / 96.0);
      const int minimum_browser =
          static_cast<int>(380.0 * dpi / 96.0);
      native_resize_drag_browser_width_ =
          std::max(native_browser_width_, total - minimum_workspace);
      native_resize_drag_workspace_width_ =
          std::max(0, total - minimum_browser);
      native_resize_drag_surfaces_prepared_ = false;
    }
    native_resize_pending_width_ = std::max(0, static_cast<int>(lparam));
    if (!native_resize_pending_) {
      native_resize_pending_ = true;
      SetTimer(hwnd, kNativeBrowserResizeTimer, 16, nullptr);
    }
    return 1;
  }
  if (message == kResizeNativeBrowserEnd) {
    native_resize_dragging_ = false;
    native_resize_drag_browser_width_ = 0;
    native_resize_drag_workspace_width_ = 0;
    native_resize_drag_surfaces_prepared_ = false;
    RECT outer{};
    if (GetWindowRect(hwnd, &outer) &&
        (outer.left != native_resize_drag_outer_rect_.left ||
         outer.top != native_resize_drag_outer_rect_.top ||
         outer.right != native_resize_drag_outer_rect_.right ||
         outer.bottom != native_resize_drag_outer_rect_.bottom)) {
      SetWindowPos(hwnd, nullptr, native_resize_drag_outer_rect_.left,
                   native_resize_drag_outer_rect_.top,
                   native_resize_drag_outer_rect_.right -
                       native_resize_drag_outer_rect_.left,
                   native_resize_drag_outer_rect_.bottom -
                       native_resize_drag_outer_rect_.top,
                   SWP_NOZORDER | SWP_NOACTIVATE);
    }
    if (native_resize_pending_) {
      native_resize_pending_ = false;
      native_browser_width_ = native_resize_pending_width_;
    }
    RECT client{};
    GetClientRect(hwnd, &client);
    native_base_client_width_ = client.right - native_ai_width_ - native_browser_width_ -
        std::max(1, MulDiv(1, GetDpiForWindow(hwnd), 96));
    LayoutNativeBrowser();
    return 1;
  }
  if (browser_popup_bounds_ && composited_browser_channel_) {
    bool dismiss = (message == WM_ACTIVATEAPP && !wparam) ||
        message == WM_ENTERSIZEMOVE || message == WM_SIZE || message == WM_DPICHANGED;
    if (message == WM_PARENTNOTIFY && native_browser_slot_ &&
        (LOWORD(wparam) == WM_LBUTTONDOWN || LOWORD(wparam) == WM_MBUTTONDOWN ||
         LOWORD(wparam) == WM_RBUTTONDOWN)) {
      POINT point{GET_X_LPARAM(lparam), GET_Y_LPARAM(lparam)};
      ClientToScreen(hwnd, &point);
      const HWND target = WindowFromPoint(point);
      dismiss = target == native_browser_slot_ || IsChild(native_browser_slot_, target);
    }
    if (dismiss) composited_browser_channel_->InvokeMethod("dismissMenu", nullptr);
  }
  if (message == WM_SIZE) {
    if (wparam == SIZE_MINIMIZED || browser_fullscreen_transition_) return 0;
    if (browser_fullscreen_ && !standalone_browser_) {
      LayoutNativeBrowser();
      NotifyClientViewport();
      return 0;
    }
    if (standalone_browser_) {
      LayoutStandaloneBrowser();
      UpdateFlutterViewport(wparam);
      using V = flutter::EncodableValue;
      const auto maximized = last_composited_browser_state_.find(V("maximized"));
      if (maximized == last_composited_browser_state_.end() ||
          maximized->second != V(IsZoomed(hwnd) != FALSE)) {
        PublishCompositedBrowserState();
      }
      return 0;
    }
    if (native_ai_resizing_) return 0;
    if (web_pane_applying_resize_ &&
        (web_pane_resize_timer_ || web_pane_surface_to_retire_)) return 0;
    // A user resize or maximize supersedes the pane animation's backing size.
    web_pane_surface_to_retire_ = 0;
    if (web_pane_resize_timer_) FinishWebPaneResize();
    if (!native_browser_) {
      if (native_ai_width_ > 0) {
        if (native_workspace_live_resize_ &&
            native_pane_resize_edge_ == ecjtu::PaneResizeEdge::kRight)
          native_ai_width_ = std::max(0, static_cast<int>(GetClientArea().right) - native_base_client_width_);
        LayoutNativeBrowser();
      }
      UpdateFlutterViewport(wparam);
      return 0;
    }
    if (!native_animation_running_ &&
        !native_browser_reveal_deadline_ &&
        native_base_client_width_ > 0) {
      native_workspace_backing_width_ = native_workspace_live_resize_
          ? FlutterClientArea().right : 0;
      RECT client{};
      GetClientRect(hwnd, &client);
      UINT dpi = GetDpiForWindow(hwnd);
      if (dpi == 0) dpi = 96;
      const int minimum_pane = MulDiv(native_ai_width_ > 0 ? 380 : 360, dpi, 96);
      const int available = std::max(
          0, static_cast<int>(client.right - client.left) - native_ai_width_ -
                 native_base_client_width_ - std::max(1, MulDiv(1, dpi, 96)));
      if (native_pane_resize_edge_ == ecjtu::PaneResizeEdge::kLeft) {
        native_base_client_width_ = client.right - native_ai_width_ - native_browser_width_ -
            std::max(1, MulDiv(1, dpi, 96));
        RECT outer{};
        GetWindowRect(hwnd, &outer);
        native_base_outer_width_ = native_base_client_width_ + native_ai_width_ +
            outer.right - outer.left - client.right;
      } else if (native_pane_resize_edge_ == ecjtu::PaneResizeEdge::kRight &&
                 native_ai_width_ > 0 && !native_ai_before_browser_) {
        const int next_ai = client.right - native_base_client_width_ -
            native_browser_width_ - std::max(1, MulDiv(1, dpi, 96));
        native_base_outer_width_ += next_ai - native_ai_width_;
        native_ai_width_ = next_ai;
      } else {
        native_browser_width_ = std::max(available, minimum_pane);
      }
    }
    if (!native_animation_running_) {
      LayoutNativeBrowser();
      NotifyClientViewport();
    }
    return 0;
  }
  if (message == WM_CLOSE) {
    if (standalone_browser_) {
      if (browser_close_start_) return 0;
      if (native_browser_ && GetParent(native_browser_) ==
              ecjtu::browser::BrowserPaneParent(hwnd)) {
        PostMessageW(native_browser_, ecjtu::browser::kFinishBrowserPaneClose,
                     reinterpret_cast<WPARAM>(hwnd), 0);
        return 0;
      }
      return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
    }
    if (exit_requested_) return 0;
    if (close_timeout_ == 0) {
      close_timeout_ = SetTimer(hwnd, kCloseTimeoutTimer, 1500, nullptr);
    }
    if (close_channel_) close_channel_->InvokeMethod("requestClose", nullptr);
    return 0;
  }
  if (message == WM_TIMER && wparam == kCloseTimeoutTimer) {
    if (close_timeout_) {
      KillTimer(hwnd, close_timeout_);
      close_timeout_ = 0;
    }
    return 0;
  }
  if (message == kPaneFrameDrawn) {
    if (web_pane_channel_) {
      web_pane_channel_->InvokeMethod("paneFrameDrawn",
          std::make_unique<flutter::EncodableValue>(static_cast<int64_t>(wparam)));
    }
    return 0;
  }
  if (message == WM_TIMER && wparam == kWebPaneResizeTimer) {
    StepWebPaneResize();
    return 0;
  }
  if (message == kPaneAnimationTick ||
      (message == WM_TIMER && wparam == kPaneAnimationFallbackTimer)) {
    if (!pane_animation_clock_running_) return 0;
    if (browser_close_start_) {
      const double t = std::min(1.0, (PaneAnimationTime() - browser_close_start_) / 112.0);
      const auto alpha = static_cast<BYTE>(255.0 * (1.0 - t * t * (3.0 - 2.0 * t)));
      if (t >= 1.0 || !SetLayeredWindowAttributes(hwnd, 0, alpha, LWA_ALPHA)) {
        browser_close_start_ = 0;
        ShowWindow(hwnd, SW_HIDE);
        // Chromium may detach before the last frame of the close animation.
        if (!native_browser_) PostMessageW(hwnd, WM_CLOSE, 0, 0);
      }
    } else {
      StepNativeBrowserAnimation();
      StepNativeAiAnimation();
    }
    if (!browser_close_start_ && !native_animation_running_ && !native_ai_animation_start_) {
      StopPaneAnimationClock();
    } else if (message == kPaneAnimationTick) {
      SetThreadpoolWait(pane_animation_wait_, pane_animation_timer_, nullptr);
    }
    return 0;
  }
  if (message == WM_TIMER && wparam == kNativeBrowserResizeTimer) {
    KillTimer(hwnd, kNativeBrowserResizeTimer);
    if (native_resize_pending_) {
      native_resize_pending_ = false;
      native_browser_width_ = native_resize_pending_width_;
      RECT outer{};
      if (GetWindowRect(hwnd, &outer) &&
          (outer.left != native_resize_drag_outer_rect_.left ||
           outer.top != native_resize_drag_outer_rect_.top ||
           outer.right != native_resize_drag_outer_rect_.right ||
           outer.bottom != native_resize_drag_outer_rect_.bottom)) {
        SetWindowPos(hwnd, nullptr, native_resize_drag_outer_rect_.left,
                     native_resize_drag_outer_rect_.top,
                     native_resize_drag_outer_rect_.right -
                         native_resize_drag_outer_rect_.left,
                     native_resize_drag_outer_rect_.bottom -
                         native_resize_drag_outer_rect_.top,
                     SWP_NOZORDER | SWP_NOACTIVATE);
      }
      RECT client{};
      GetClientRect(hwnd, &client);
      native_base_client_width_ = client.right - native_ai_width_ - native_browser_width_ -
          std::max(1, MulDiv(1, GetDpiForWindow(hwnd), 96));
      LayoutNativeBrowser();
    }
    return 0;
  }

  if (message == kCommitNativeDivider) {
    if (std::exchange(native_splitter_pending_, false)) {
      if (native_splitter_pending_ai_) ResizeNativeAiDivider(native_splitter_pending_x_);
      else ApplyNativeSplitterPosition(native_splitter_pending_x_);
    }
    return 0;
  }
  if (message == WM_APP + 43) { RequestExit(); return 0; }
  if (message == WM_TIMER && wparam == WM_APP + 46 && exit_requested_) {
    KillTimer(hwnd, WM_APP + 46);
    exit_prepared_ = true;
    DestroyWindow(hwnd);
    return 0;
  }
  if (message == WM_APP + 44) { KillTimer(hwnd, WM_APP + 46); exit_prepared_ = true; DestroyWindow(hwnd); return 0; }
  if (message == WM_APP + 45) {
    KillTimer(hwnd, WM_APP + 46);
    exit_prepared_ = true;
    DestroyWindow(hwnd);
    return 0;
  }
  if (message == kRestoreInstance) {
    OpenWindow();
    return 0;
  }
  if (standalone_browser_ && message == WM_WINDOWPOSCHANGED) {
    const auto flags = reinterpret_cast<const WINDOWPOS*>(lparam)->flags;
    if (flags & SWP_HIDEWINDOW) RemoveTrayIcon();
    if (flags & SWP_SHOWWINDOW) AddTrayIcon();
  }
  static const UINT taskbar_created = RegisterWindowMessageW(L"TaskbarCreated");
  if (message == taskbar_created) {
    RemoveTrayIcon();
    AddTrayIcon();
    return 0;
  }
  if (message == kTrayMessage && tray_registered_) {
    if (lparam == WM_LBUTTONUP || lparam == NIN_SELECT || lparam == NIN_KEYSELECT) {
      OpenWindow();
      return 0;
    }
    if (lparam == WM_RBUTTONUP || lparam == WM_CONTEXTMENU) {
      HMENU menu = CreatePopupMenu();
      AppendMenu(menu, MF_STRING, 1, primary_ ? L"打开应用" : L"打开浏览器");
      AppendMenu(menu, MF_STRING, 2, primary_ ? L"退出应用" : L"关闭浏览器窗口");
      POINT point{}; GetCursorPos(&point); SetForegroundWindow(hwnd);
      const UINT action = TrackPopupMenu(menu, TPM_RETURNCMD | TPM_RIGHTBUTTON,
          point.x, point.y, 0, hwnd, nullptr);
      DestroyMenu(menu);
      if (action == 1) OpenWindow();
      if (action == 2) {
        if (primary_) RequestExit();
        else PostMessageW(hwnd, WM_CLOSE, 0, 0);
      }
      return 0;
    }
  }
  // Give Flutter, including plugins, an opportunity to handle window messages.
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  switch (message) {
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}

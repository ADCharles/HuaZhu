#include "ai_chat_window.h"
#include "resource.h"
#include "win32_window.h"
#include "../../packages/flutter_inappwebview_windows/windows/utils/window_resize.h"

#include <commctrl.h>
#include <dwmapi.h>
#include <flutter/flutter_view_controller.h>
#include <flutter/method_result_functions.h>
#include <flutter/standard_method_codec.h>
#include <file_selector_windows/file_selector_windows.h>
#include <url_launcher_windows/url_launcher_windows.h>

#include <algorithm>
#include <optional>
#include <string>
#include <utility>

namespace {
constexpr char kChannel[] = "ecjtu/ai_chat_window";
constexpr UINT kCleanup = WM_APP + 0x530;
constexpr UINT kClose = WM_APP + 0x531;
constexpr UINT kShow = WM_APP + 0x532;
constexpr UINT kDrag = WM_APP + 0x533;
constexpr UINT kToggleMaximize = WM_APP + 0x534;

LRESULT CALLBACK ResizeViewProc(HWND window, UINT message, WPARAM wparam,
    LPARAM lparam, UINT_PTR id, DWORD_PTR data) {
  if (message == WM_NCHITTEST &&
      ecjtu::ResizeHitTest(reinterpret_cast<HWND>(data), lparam) != HTCLIENT) {
    return HTTRANSPARENT;
  }
  if (message == WM_NCDESTROY) RemoveWindowSubclass(window, ResizeViewProc, id);
  return DefSubclassProc(window, message, wparam, lparam);
}

const flutter::EncodableValue* Field(const flutter::EncodableMap& map,
                                   const char* key) {
  const auto found = map.find(flutter::EncodableValue(key));
  return found == map.end() ? nullptr : &found->second;
}

const std::string* WindowId(const flutter::EncodableMap& map) {
  const auto* value = Field(map, "windowId");
  return value == nullptr ? nullptr : std::get_if<std::string>(value);
}

std::optional<int64_t> Revision(const flutter::EncodableMap& frame) {
  const auto* value = Field(frame, "revision");
  if (value == nullptr) return std::nullopt;
  if (const auto* number = std::get_if<int32_t>(value)) return *number;
  if (const auto* number = std::get_if<int64_t>(value)) return *number;
  return std::nullopt;
}

bool ValidFrame(const flutter::EncodableMap& frame) {
  const auto* state = Field(frame, "state");
  const auto revision = Revision(frame);
  return state != nullptr && std::get_if<flutter::EncodableMap>(state) != nullptr &&
         revision && *revision >= 0;
}

std::wstring Wide(const std::string& value) {
  if (value.empty()) return {};
  const int length = MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS,
      value.data(), static_cast<int>(value.size()), nullptr, 0);
  if (length <= 0) return {};
  std::wstring result(static_cast<size_t>(length), L'\0');
  MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, value.data(),
                     static_cast<int>(value.size()), result.data(), length);
  return result;
}

UINT Dpi(HWND window) {
  const UINT value = GetDpiForWindow(window);
  return value == 0 ? 96 : value;
}

RECT Bounds(HWND parent) {
  const UINT dpi = Dpi(parent);
  RECT result{0, 0, MulDiv(480, dpi, 96), MulDiv(760, dpi, 96)};
  const int preferred_width = result.right - result.left;
  const int preferred_height = result.bottom - result.top;
  RECT owner{};
  GetWindowRect(parent, &owner);
  POINT cursor{owner.right - preferred_width, owner.top + MulDiv(40, dpi, 96)};
  GetCursorPos(&cursor);
  MONITORINFO monitor{sizeof(monitor)};
  GetMonitorInfoW(MonitorFromPoint(cursor, MONITOR_DEFAULTTONEAREST), &monitor);
  const int width = std::min(preferred_width,
      std::max(MulDiv(380, dpi, 96),
                static_cast<int>(monitor.rcWork.right - monitor.rcWork.left)));
  const int height = std::min(preferred_height,
      std::max(MulDiv(520, dpi, 96),
                static_cast<int>(monitor.rcWork.bottom - monitor.rcWork.top)));
  const int x = std::clamp(static_cast<int>(cursor.x) - MulDiv(160, dpi, 96),
      static_cast<int>(monitor.rcWork.left),
      std::max(static_cast<int>(monitor.rcWork.left),
               static_cast<int>(monitor.rcWork.right) - width));
  const int y = std::clamp(static_cast<int>(cursor.y) - MulDiv(20, dpi, 96),
      static_cast<int>(monitor.rcWork.top),
      std::max(static_cast<int>(monitor.rcWork.top),
               static_cast<int>(monitor.rcWork.bottom) - height));
  return RECT{x, y, x + width, y + height};
}
}  // namespace

struct AiChatWindow::View {
  class Host final : public Win32Window {
   public:
    explicit Host(View* view) : view_(view) {}
    void SetBounds(int width, int height) {
      SetChildContentBounds(0, 0, width, height);
    }
   protected:
    LRESULT MessageHandler(HWND window, UINT message, WPARAM wparam,
                           LPARAM lparam) noexcept override {
      if (const auto result = WindowMessage(view_, window, message, wparam, lparam))
        return *result;
      return Win32Window::MessageHandler(window, message, wparam, lparam);
    }
   private:
    View* view_;
  };
  AiChatWindow* owner = nullptr;
  HWND window = nullptr;
  std::string id;
  UINT_PTR token = 0;
  int64_t revision = -1;
  Map frame;
  bool ready = false;
  bool activate_on_show = true;
  std::atomic_bool closed{false};
  bool dark = false;
  bool theme_applied = false;
  bool resize_surface_stable = false;
  SIZE surface_size{0, 0};
  SIZE viewport_size{0, 0};
  UINT viewport_dpi = 0;
  std::wstring title;
  std::unique_ptr<Host> host;
  std::unique_ptr<flutter::FlutterViewController> controller;
  std::unique_ptr<flutter::MethodChannel<Value>> channel;
  std::unique_ptr<flutter::MethodChannel<Value>> window_channel;
};

AiChatWindow::AiChatWindow(HWND parent, const flutter::DartProject& project,
                         flutter::BinaryMessenger* messenger)
    : parent_(parent), project_(project) {
  channel_ = std::make_unique<flutter::MethodChannel<Value>>(
      messenger, kChannel, &flutter::StandardMethodCodec::GetInstance());
  channel_->SetMethodCallHandler([this](const auto& call, auto result) {
    ParentCall(call, std::move(result));
  });
}

AiChatWindow::~AiChatWindow() {
  *alive_ = false;
  channel_->SetMethodCallHandler(nullptr);
  if (view_) Close(view_, false);
  // Engine destruction happens outside its channel and HWND callbacks.
  retired_.clear();
  channel_.reset();
}

bool AiChatWindow::HandleMessage(UINT message) {
  if (message != kCleanup) return false;
  retired_.clear();
  return true;
}

void AiChatWindow::ParentCall(const flutter::MethodCall<Value>& call,
                             std::unique_ptr<Result> result) {
  const auto* args = call.arguments() == nullptr
      ? nullptr : std::get_if<Map>(call.arguments());
  const auto* id = args == nullptr ? nullptr : WindowId(*args);
  if (id == nullptr || id->empty() || id->size() > 128) {
    result->Error("invalid_window_arguments");
    return;
  }
  const auto& method = call.method_name();
  if (method == "open") {
    if (!ValidFrame(*args)) {
      result->Error("invalid_window_arguments");
    } else if (!Open(*args, *id)) {
      result->Error("window_open_failed");
    } else {
      result->Success();
    }
    return;
  }
  // A delayed close from an old generation must not close a replacement.
  if (method == "close") {
    if (view_ && view_->id == *id && !view_->closed) {
      PostMessageW(view_->window, kClose, view_->token, 0);
    }
    result->Success();
    return;
  }
  const auto view = view_;
  if (!view || view->closed || view->id != *id) {
    result->Error("window_stale");
    return;
  }
  if (method == "focus") {
    Focus(view);
    result->Success();
  } else if (method == "state") {
    if (!ValidFrame(*args)) {
      result->Error("invalid_window_arguments");
      return;
    }
    UpdateFrame(view, *args);
    if (view->ready) {
      view->channel->InvokeMethod("state", std::make_unique<Value>(view->frame));
    }
    result->Success();
  } else {
    result->NotImplemented();
  }
}

bool AiChatWindow::Open(const Map& frame, const std::string& id) {
  if (view_ && !view_->closed && view_->id == id) {
    UpdateFrame(view_, frame);
    Focus(view_);
    return true;
  }
  if (view_) Close(view_, true);
  auto view = std::make_shared<View>();
  if (const auto* value = Field(frame, "activate")) {
    if (const auto* activate = std::get_if<bool>(value)) view->activate_on_show = *activate;
  }
  view->owner = this;
  view->id = id;
  view->token = ++next_token_;
  view->frame = frame;
  const RECT bounds = Bounds(parent_);
  view->host = std::make_unique<View::Host>(view.get());
  const UINT dpi = Dpi(parent_);
  if (!view->host->Create(L"AI \u52a9\u624b",
      Win32Window::Point(MulDiv(bounds.left, 96, dpi), MulDiv(bounds.top, 96, dpi)),
      Win32Window::Size(MulDiv(bounds.right - bounds.left, 96, dpi),
          MulDiv(bounds.bottom - bounds.top, 96, dpi)))) return false;
  view->window = view->host->GetHandle();
  SetPropW(view->window, L"EcjtuSecondaryWindow", reinterpret_cast<HANDLE>(1));
  view_ = view;
  SetWindowPos(view->window, nullptr, 0, 0, 0, 0,
      SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER | SWP_NOACTIVATE | SWP_FRAMECHANGED);
  auto project = project_;
  project.set_dart_entrypoint("aiChatWindowMain");
  project.set_dart_entrypoint_arguments({id});
  RECT client{};
  GetClientRect(view->window, &client);
  view->controller = std::make_unique<flutter::FlutterViewController>(
      static_cast<int>(client.right), static_cast<int>(client.bottom), project);
  if (!view->controller->engine() || !view->controller->view()) {
    Close(view, false);
    return false;
  }
  const HWND content = view->controller->view()->GetNativeWindow();
  FileSelectorWindowsRegisterWithRegistrar(
      view->controller->engine()->GetRegistrarForPlugin("FileSelectorWindows"));
  UrlLauncherWindowsRegisterWithRegistrar(
      view->controller->engine()->GetRegistrarForPlugin("UrlLauncherWindows"));
  view->host->SetChildContent(content);
  SetWindowSubclass(content, ResizeViewProc, 1,
      reinterpret_cast<DWORD_PTR>(view->window));
  view->channel = std::make_unique<flutter::MethodChannel<Value>>(
      view->controller->engine()->messenger(), kChannel,
      &flutter::StandardMethodCodec::GetInstance());
  const std::weak_ptr<View> weak = view;
  view->window_channel = std::make_unique<flutter::MethodChannel<Value>>(
      view->controller->engine()->messenger(), "ecjtu/windows_close",
      &flutter::StandardMethodCodec::GetInstance());
  view->window_channel->SetMethodCallHandler(
      [weak](const auto& call, auto result) {
        const auto current = weak.lock();
        if (!current || current->closed) {
          result->Error("window_stale");
          return;
        }
        const auto& name = call.method_name();
        if (name == "minimizeWindow") {
          ShowWindow(current->window, SW_MINIMIZE);
        } else if (name == "toggleMaximizeWindow") {
          PostMessageW(current->window, kToggleMaximize, current->token, 0);
        } else if (name == "beginDrag") {
          PostMessageW(current->window, kDrag, current->token, 0);
        } else if (name == "requestCloseWindow") {
          PostMessageW(current->window, kClose, current->token, 0);
        } else {
          result->NotImplemented();
          return;
        }
        result->Success();
      });
  view->channel->SetMethodCallHandler(
      [this, weak](const auto& call, auto result) {
        const auto current = weak.lock();
        if (!current || current->closed) {
          result->Error("window_stale");
          return;
        }
        Forward(current, call, std::move(result));
      });
  UpdateFrame(view, frame);
  Resize(view);
  ShowWindow(content, SW_SHOW);
  return true;
}

void AiChatWindow::Forward(const std::shared_ptr<View>& view,
                          const flutter::MethodCall<Value>& call,
                          std::unique_ptr<Result> result) {
  const auto* args = call.arguments() == nullptr
      ? nullptr : std::get_if<Map>(call.arguments());
  const auto* id = args == nullptr ? nullptr : WindowId(*args);
  const bool ready = call.method_name() == "ready";
  if (id == nullptr || *id != view->id) {
    result->Error("window_stale");
    return;
  }
  if (!ready && call.method_name() != "intent") {
    result->NotImplemented();
    return;
  }
  if (!ready && !view->ready) {
    result->Error("window_not_ready");
    return;
  }
  const auto reply = std::shared_ptr<Result>(std::move(result));
  const std::weak_ptr<View> weak = view;
  const auto alive = alive_;
  channel_->InvokeMethod(call.method_name(), std::make_unique<Value>(*args),
      std::make_unique<flutter::MethodResultFunctions<Value>>(
        [weak, alive, reply, ready](const Value* value) {
          const auto current = weak.lock();
          if (!*alive || !current || current->closed) return;
          if (ready) {
            const auto* frame = value == nullptr ? nullptr : std::get_if<Map>(value);
            const auto* id = frame == nullptr ? nullptr : WindowId(*frame);
            if (id == nullptr || *id != current->id || !ValidFrame(*frame)) {
              reply->Error("window_stale");
              return;
            }
            current->ready = true;
            NotifyViewport(current);
            UpdateFrame(current, *frame);
            const HWND window = current->window;
            const UINT_PTR token = current->token;
            current->controller->engine()->SetNextFrameCallback([weak, window, token]() {
              const auto shown = weak.lock();
              if (shown && !shown->closed) {
                PostMessageW(window, kShow, token, 0);
              }
            });
          }
          if (ready) reply->Success(Value(current->frame));
          else if (value == nullptr) reply->Success();
          else reply->Success(*value);
          if (ready) current->controller->ForceRedraw();
        },
        [weak, alive, reply](const std::string& code,
                            const std::string& message, const Value* details) {
          const auto current = weak.lock();
          if (!*alive || !current || current->closed) return;
          if (details == nullptr) reply->Error(code, message);
          else reply->Error(code, message, *details);
        },
        [weak, alive, reply]() {
          const auto current = weak.lock();
          if (*alive && current && !current->closed) reply->NotImplemented();
        }));
}

void AiChatWindow::Close(const std::shared_ptr<View>& view, bool notify) {
  // Copy before resetting view_, since callers may pass that member directly.
  const auto retired = view;
  if (retired->closed) return;
  retired->closed = true;
  if (retired->channel) retired->channel->SetMethodCallHandler(nullptr);
  if (retired->window_channel)
    retired->window_channel->SetMethodCallHandler(nullptr);
  const HWND window = retired->window;
  if (IsWindow(window)) {
    ShowWindow(window, SW_HIDE);
    DestroyWindow(window);
  }
  retired->window = nullptr;
  if (view_ == retired) view_.reset();
  retired_.push_back(retired);
  PostMessageW(parent_, kCleanup, 0, 0);
  if (notify && *alive_) {
    channel_->InvokeMethod("closed", std::make_unique<Value>(Map{
      {Value("windowId"), Value(retired->id)}}));
  }
}

void AiChatWindow::Resize(const std::shared_ptr<View>& view) {
  if (!view->controller || !view->controller->view() || view->closed) return;
  RECT client{};
  GetClientRect(view->window, &client);
  if (IsIconic(view->window) || client.right <= 0 || client.bottom <= 0) return;
  LONG width = client.right;
  LONG height = client.bottom;
  if (view->resize_surface_stable) {
    width = std::max(width, view->surface_size.cx);
    height = std::max(height, view->surface_size.cy);
  }
  if (width == view->surface_size.cx && height == view->surface_size.cy) return;
  view->surface_size = SIZE{width, height};
  view->host->SetBounds(static_cast<int>(width), static_cast<int>(height));
}

void AiChatWindow::NotifyViewport(const std::shared_ptr<View>& view, bool force) {
  if (!view->ready || view->closed || !view->channel || IsIconic(view->window)) return;
  RECT client{};
  GetClientRect(view->window, &client);
  const UINT dpi = Dpi(view->window);
  if (client.right <= 0 || client.bottom <= 0 ||
      (!force && view->viewport_size.cx == client.right &&
       view->viewport_size.cy == client.bottom && view->viewport_dpi == dpi)) return;
  view->viewport_size = SIZE{client.right, client.bottom};
  view->viewport_dpi = dpi;
  const double scale = dpi / 96.0;
  view->channel->InvokeMethod("viewport", std::make_unique<Value>(Map{
    {Value("width"), Value(client.right / scale)},
    {Value("height"), Value(client.bottom / scale)},
    {Value("maximized"), Value(IsZoomed(view->window) != FALSE)}}));
}

void AiChatWindow::Focus(const std::shared_ptr<View>& view) {
  if (view->closed || !view->ready) return;
  SetWindowPos(view->window, nullptr, 0, 0, 0, 0,
      SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER | SWP_NOACTIVATE | SWP_FRAMECHANGED);
  Resize(view);
  ShowWindow(view->window, IsIconic(view->window) ? SW_RESTORE : SW_SHOW);
  SetForegroundWindow(view->window);
  SetFocus(view->controller->view()->GetNativeWindow());
}

void AiChatWindow::UpdateFrame(const std::shared_ptr<View>& view,
                              const Map& frame) {
  const auto revision = Revision(frame);
  if (!revision || *revision <= view->revision) return;
  view->revision = *revision;
  view->frame = frame;
  const auto* value = Field(frame, "state");
  const auto* state = value == nullptr ? nullptr : std::get_if<Map>(value);
  if (state == nullptr) return;
  const auto* dark = Field(*state, "dark");
  const bool next_dark = dark != nullptr && std::get_if<bool>(dark) != nullptr &&
                         std::get<bool>(*dark);
  if (!view->theme_applied || view->dark != next_dark) {
    view->dark = next_dark;
    view->theme_applied = true;
    const BOOL enabled = view->dark ? TRUE : FALSE;
    DwmSetWindowAttribute(view->window, 20, &enabled, sizeof(enabled));
  }
  std::wstring title = L"AI \u52a9\u624b";
  const auto* name = Field(*state, "title");
  if (name != nullptr) {
    if (const auto* text = std::get_if<std::string>(name)) {
      const auto label = Wide(*text);
      if (!label.empty()) title += L" \u00b7 " + label.substr(0, 160);
    }
  }
  if (view->title != title) {
    view->title = std::move(title);
    SetWindowTextW(view->window, view->title.c_str());
  }
}

std::optional<LRESULT> AiChatWindow::WindowMessage(View* raw, HWND window,
    UINT message, WPARAM wparam, LPARAM lparam) {
  if (message == WM_NCCALCSIZE && wparam != FALSE) {
    if (IsZoomed(window)) {
      MONITORINFO info{sizeof(info)};
      if (GetMonitorInfoW(MonitorFromWindow(window, MONITOR_DEFAULTTONEAREST), &info)) {
        reinterpret_cast<NCCALCSIZE_PARAMS*>(lparam)->rgrc[0] = info.rcWork;
      }
    }
    return 0;
  }
  const auto view = raw->owner->view_;
  if (message == kClose && wparam != raw->token) return 0;
  if (message == WM_CLOSE || message == kClose) {
    if (view && view.get() == raw) raw->owner->Close(view, true);
    return 0;
  }
  if (raw->closed) return std::nullopt;
  if (message == WM_NCHITTEST) {
    const auto hit = ecjtu::ResizeHitTest(window, lparam);
    if (hit != HTCLIENT) return hit;
  }
  if (message == kToggleMaximize) {
    if (wparam == raw->token)
      ShowWindow(window, IsZoomed(window) ? SW_RESTORE : SW_MAXIMIZE);
    return 0;
  }
  if (message == kDrag) {
    if (wparam != raw->token) return 0;
    POINT cursor{};
    GetCursorPos(&cursor);
    if (IsZoomed(window)) {
      RECT bounds{};
      GetWindowRect(window, &bounds);
      const double ratio = std::clamp(
          static_cast<double>(cursor.x - bounds.left) /
          std::max<LONG>(1, bounds.right - bounds.left), .08, .92);
      ShowWindow(window, SW_RESTORE);
      GetWindowRect(window, &bounds);
      SetWindowPos(window, nullptr,
          cursor.x - static_cast<int>((bounds.right - bounds.left) * ratio),
          cursor.y - MulDiv(16, Dpi(window), 96), 0, 0,
          SWP_NOZORDER | SWP_NOSIZE | SWP_NOACTIVATE);
    }
    ReleaseCapture();
    PostMessageW(window, WM_SYSCOMMAND, SC_MOVE | HTCAPTION, 0);
    return 0;
  }
  if (message == kShow) {
    if (wparam != raw->token) return 0;
    if (view && view.get() == raw) {
      if (view->activate_on_show) Focus(view);
      else {
        Resize(view);
        SetWindowPos(window, HWND_BOTTOM, 0, 0, 0, 0,
                     SWP_NOACTIVATE | SWP_NOMOVE | SWP_NOSIZE | SWP_SHOWWINDOW);
      }
    }
    return 0;
  }
  if (message == WM_GETMINMAXINFO) {
    RECT minimum{0, 0, MulDiv(360, Dpi(window), 96), MulDiv(480, Dpi(window), 96)};
    auto* limits = reinterpret_cast<MINMAXINFO*>(lparam);
    ecjtu::ApplyMaximizedWorkArea(window, limits);
    limits->ptMinTrackSize = POINT{minimum.right - minimum.left,
                                   minimum.bottom - minimum.top};
    return 0;
  }
  if (message == WM_SIZING && view && view.get() == raw &&
      !view->resize_surface_stable) {
    view->resize_surface_stable = true;
    MONITORINFO monitor{sizeof(monitor)};
    RECT client{};
    GetClientRect(window, &client);
    // As in the main window, keep the swapchain extent stable during the modal
    // drag while Dart lays out against the actual client viewport.
    if (GetMonitorInfoW(MonitorFromWindow(window, MONITOR_DEFAULTTONEAREST), &monitor)) {
      const LONG width = std::max(client.right, monitor.rcWork.right - monitor.rcWork.left);
      const LONG height = std::max(client.bottom, monitor.rcWork.bottom - monitor.rcWork.top);
      view->surface_size = SIZE{width, height};
      if (raw->controller && raw->controller->view())
        view->host->SetBounds(width, height);
    }
  }
  if (message == WM_SIZE && view && view.get() == raw &&
      wparam != SIZE_MINIMIZED) {
    // WM_SIZE continues inside the modal resize loop; a reset timer may never
    // fire while the render surface has already expanded to the monitor size.
    NotifyViewport(view);
    if (view->resize_surface_stable) {
      Resize(view);
      if (raw->controller)
        raw->controller->HandleTopLevelWindowProc(window, message, wparam, lparam);
      return 0;
    }
    RECT client{}; GetClientRect(window, &client);
    view->surface_size = SIZE{client.right, client.bottom};
  }
  if (message == WM_EXITSIZEMOVE && view && view.get() == raw) {
    view->resize_surface_stable = false;
    NotifyViewport(view, true);
    Resize(view);
  }
  if (message == WM_SETFOCUS && raw->controller && raw->controller->view()) {
    SetFocus(raw->controller->view()->GetNativeWindow());
  }
  if (raw->controller) {
    const auto handled = raw->controller->HandleTopLevelWindowProc(
        window, message, wparam, lparam);
    if (handled) return *handled;
  }
  return std::nullopt;
}

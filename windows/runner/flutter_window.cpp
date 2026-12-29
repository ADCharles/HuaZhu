#include "flutter_window.h"

#include <flutter/standard_method_codec.h>
#include <shellapi.h>

#include <optional>

#include "flutter/generated_plugin_registrant.h"
#include "resource.h"

namespace {
constexpr UINT kTrayMessage = WM_APP + 42;
constexpr UINT kExitMessage = WM_APP + 43;
constexpr UINT kTrayIconId = 1;
}  // namespace

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  RECT frame = GetClientArea();

  // The size here must match the window dimensions to avoid unnecessary surface
  // creation / destruction in the startup path.
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  // Ensure that basic setup of the controller was successful.
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  close_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(), "huazhu/windows_close",
          &flutter::StandardMethodCodec::GetInstance());
  close_channel_->SetMethodCallHandler([this](const auto& call, auto result) {
    if (call.method_name() == "hide") {
      ShowWindow(GetHandle(), AddTrayIcon() ? SW_HIDE : SW_MINIMIZE);
      result->Success();
    } else if (call.method_name() == "exit") {
      // Destroy the engine only after the method call has returned.
      PostMessageW(GetHandle(), kExitMessage, 0, 0);
      result->Success();
    } else {
      result->NotImplemented();
    }
  });
  AddTrayIcon();

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    this->Show();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

bool FlutterWindow::AddTrayIcon() {
  NOTIFYICONDATAW data{};
  data.cbSize = sizeof(data);
  data.hWnd = GetHandle();
  data.uID = kTrayIconId;
  data.uFlags = NIF_MESSAGE | NIF_ICON | NIF_TIP;
  data.uCallbackMessage = kTrayMessage;
  data.hIcon = LoadIconW(GetModuleHandleW(nullptr), MAKEINTRESOURCEW(IDI_APP_ICON));
  if (!data.hIcon) return false;
  wcscpy_s(data.szTip, L"华助-HuaZhu");
  if (tray_window_ && Shell_NotifyIconW(NIM_MODIFY, &data)) return true;
  if (!Shell_NotifyIconW(NIM_ADD, &data)) return false;
  tray_window_ = data.hWnd;
  return true;
}

void FlutterWindow::RemoveTrayIcon() {
  if (!tray_window_) return;
  // Win32Window clears its handle before calling OnDestroy on WM_DESTROY.
  NOTIFYICONDATAW data{};
  data.cbSize = sizeof(data);
  data.hWnd = tray_window_;
  data.uID = kTrayIconId;
  Shell_NotifyIconW(NIM_DELETE, &data);
  tray_window_ = nullptr;
}

void FlutterWindow::OpenWindow() {
  const HWND window = GetHandle();
  ShowWindow(window, IsIconic(window) ? SW_RESTORE : SW_SHOW);
  SetForegroundWindow(window);
}

void FlutterWindow::OnDestroy() {
  RemoveTrayIcon();
  if (close_channel_) {
    close_channel_->SetMethodCallHandler(nullptr);
    close_channel_.reset();
  }
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  if (message == WM_CLOSE && close_channel_) {
    if (IsIconic(hwnd) || !IsWindowVisible(hwnd)) OpenWindow();
    close_channel_->InvokeMethod("requestClose", nullptr);
    return 0;
  }
  if (message == kExitMessage) {
    DestroyWindow(hwnd);
    return 0;
  }
  static const UINT taskbar_created = RegisterWindowMessageW(L"TaskbarCreated");
  if (taskbar_created && message == taskbar_created && close_channel_) {
    if (!AddTrayIcon() && !IsWindowVisible(hwnd)) OpenWindow();
    return 0;
  }
  if (message == kTrayMessage && tray_window_ && wparam == kTrayIconId) {
    if (lparam == WM_LBUTTONUP || lparam == WM_LBUTTONDBLCLK ||
        lparam == NIN_KEYSELECT) {
      OpenWindow();
    } else if (lparam == WM_RBUTTONUP || lparam == WM_CONTEXTMENU) {
      HMENU menu = CreatePopupMenu();
      if (!menu) return 0;
      AppendMenuW(menu, MF_STRING, 1, L"打开应用");
      AppendMenuW(menu, MF_STRING, 2, L"退出应用");
      POINT point{};
      GetCursorPos(&point);
      SetForegroundWindow(hwnd);
      const int action = TrackPopupMenu(
          menu, TPM_RETURNCMD | TPM_RIGHTBUTTON | TPM_NONOTIFY,
          point.x, point.y, 0, hwnd, nullptr);
      DestroyMenu(menu);
      PostMessageW(hwnd, WM_NULL, 0, 0);
      if (action == 1) OpenWindow();
      if (action == 2) PostMessageW(hwnd, kExitMessage, 0, 0);
    }
    return 0;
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

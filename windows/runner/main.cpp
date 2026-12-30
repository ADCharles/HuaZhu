#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <algorithm>
#include <charconv>
#include <cmath>
#include <string_view>
#include <windows.h>
#include <shellapi.h>

#include "flutter_window.h"
#include "utils.h"
#include "edition_identity.h"
#include "resource.h"
#include "../browser_runtime/browser_activation.h"

namespace {

#if defined(ECJTU_DEV_EDITION)
constexpr wchar_t kSingleInstanceMutex[] =
    L"Local\\HuaZhu.Community.Dev.UnifiedClient";
constexpr wchar_t kAppUserModelId[] = L"org.huazhu.community.dev";
#elif defined(ECJTU_TEST_EDITION)
constexpr wchar_t kSingleInstanceMutex[] =
    L"Local\\HuaZhu.Community.Test.UnifiedClient";
constexpr wchar_t kAppUserModelId[] = L"org.huazhu.community.test";
#else
constexpr wchar_t kSingleInstanceMutex[] =
    L"Local\\HuaZhu.Community.Pro.UnifiedClient";
constexpr wchar_t kAppUserModelId[] = L"org.huazhu.community.pro";
#endif
constexpr wchar_t kFlutterWindowClass[] = ECJTU_RUNNER_WINDOW_CLASS;
HWND FindInstanceWindow(bool browser) {
  struct Search {
    bool browser;
    HWND found = nullptr;
  } request{browser};
  ::EnumWindows([](HWND candidate, LPARAM value) -> BOOL {
    auto& search = *reinterpret_cast<Search*>(value);
    if (::GetPropW(candidate, L"EcjtuExiting")) return TRUE;
    if (search.browser) {
      if (!::GetPropW(candidate, ecjtu::browser::kStandaloneBrowserHostProperty) ||
          !::IsWindowVisible(candidate) ||
          ::GetPropW(candidate, L"HuazhuBrowserCloseAccepted")) return TRUE;
    } else if (!::GetPropW(candidate, kPrimaryWindowProperty)) {
      return TRUE;
    }
    wchar_t name[256]{};
    ::GetClassNameW(candidate, name, 256);
    if (wcscmp(name, kFlutterWindowClass) == 0) {
      search.found = candidate;
      return FALSE;
    }
    return TRUE;
  }, reinterpret_cast<LPARAM>(&request));
  return request.found;
}

bool ActivateExistingWindow(bool browser) {
  const HWND window = FindInstanceWindow(browser);
  DWORD pid = 0;
  if (!window || !::GetWindowThreadProcessId(window, &pid)) return false;
  ::AllowSetForegroundWindow(pid);
  return ::PostMessageW(window, kRestoreInstance, 0, 0) != FALSE;
}

}  // namespace

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  auto command_line_arguments = GetCommandLineArguments();
  const auto browser_flag = std::find(command_line_arguments.begin(),
                                      command_line_arguments.end(),
                                      "--huazhu-browser-window");
  const bool standalone_browser = browser_flag != command_line_arguments.end();
  if (standalone_browser) command_line_arguments.erase(browser_flag);
  const bool browser_shortcut = standalone_browser &&
      (command_line_arguments.empty() ||
       (command_line_arguments.size() == 1 && command_line_arguments.front() == "default"));
  std::optional<POINT> tab_drag_grip;
  HWND standby_owner = nullptr;
  DWORD launch_pid = 0;
  SIZE browser_size{1024, 740};
  bool browser_size_in_dips = false;
  bool activate_browser = true;
  if (standalone_browser) {
    POINT grip{};
    bool grip_x = false;
    bool grip_y = false;
    const auto flags = std::remove_if(
        command_line_arguments.begin(), command_line_arguments.end(),
        [&](std::string_view argument) {
          if (argument == "--huazhu-no-activate") {
            activate_browser = false;
            return true;
          }
          if (argument == "--huazhu-new-window" || argument == "--huazhu-popup-window") {
            const bool popup = argument == "--huazhu-popup-window";
            browser_size = popup ? SIZE{840, 720} : SIZE{900, 680};
            browser_size_in_dips = true;
            return true;
          }
          constexpr std::string_view launch_flag = "--huazhu-launch-pid=";
          if (argument.rfind(launch_flag, 0) == 0) {
            const auto value = argument.substr(launch_flag.size());
            const auto end = value.data() + value.size();
            const auto result = std::from_chars(value.data(), end, launch_pid);
            if (result.ec != std::errc{} || result.ptr != end) launch_pid = 0;
            return true;
          }
          constexpr std::string_view standby_flag = "--huazhu-standby=";
          if (argument.rfind(standby_flag, 0) == 0) {
            const auto value = argument.substr(standby_flag.size());
            uintptr_t owner = 0;
            const auto parsed = std::from_chars(value.data(), value.data() + value.size(), owner);
            if (parsed.ec == std::errc{} && parsed.ptr == value.data() + value.size())
              standby_owner = reinterpret_cast<HWND>(owner);
            return true;
          }
          const bool is_x = argument.rfind("--huazhu-drag-x=", 0) == 0;
          if (!is_x && argument.rfind("--huazhu-drag-y=", 0) != 0) return false;
          const auto value = argument.substr(argument.find('=') + 1);
          const auto parsed = std::from_chars(value.data(), value.data() + value.size(),
                                              is_x ? grip.x : grip.y);
          (is_x ? grip_x : grip_y) =
              parsed.ec == std::errc{} && parsed.ptr == value.data() + value.size();
          return true;
        });
    command_line_arguments.erase(flags, command_line_arguments.end());
    if (grip_x && grip_y) tab_drag_grip = grip;
  }
  if (HMODULE shell = ::GetModuleHandleW(L"shell32.dll")) {
    using SetAppId = HRESULT(WINAPI*)(PCWSTR);
    auto set_app_id = reinterpret_cast<SetAppId>(
        ::GetProcAddress(shell, "SetCurrentProcessExplicitAppUserModelID"));
    if (set_app_id != nullptr) {
      const std::wstring browser_id = std::wstring(kAppUserModelId) + L".browser";
      set_app_id(standalone_browser ? browser_id.c_str() : kAppUserModelId);
    }
  }
  const bool image_gallery = command_line_arguments.size() == 2 &&
                             command_line_arguments.front() == "--image-gallery";
  const bool primary = !standalone_browser && !image_gallery;
  if (browser_shortcut && ActivateExistingWindow(true)) return EXIT_SUCCESS;
  HANDLE instance_mutex = nullptr;
  if (primary || browser_shortcut) {
    const std::wstring name = std::wstring(kSingleInstanceMutex) +
                              (browser_shortcut ? L".BrowserShortcut" : L"");
    instance_mutex = ::CreateMutexW(nullptr, FALSE, name.c_str());
    if (!instance_mutex) return EXIT_FAILURE;
    const ULONGLONG deadline = ::GetTickCount64() + 30000;
    DWORD waiting = ::WaitForSingleObject(instance_mutex, 0);
    while (waiting == WAIT_TIMEOUT && ::GetTickCount64() < deadline) {
      if (ActivateExistingWindow(browser_shortcut)) {
        ::CloseHandle(instance_mutex);
        return EXIT_SUCCESS;
      }
      waiting = ::WaitForSingleObject(instance_mutex, 80);
    }
    if (waiting != WAIT_OBJECT_0 && waiting != WAIT_ABANDONED) {
      ::CloseHandle(instance_mutex);
      return EXIT_FAILURE;
    }
  }

  // Attach to console when present (e.g., 'flutter run') or create a
  // new console when running with a debugger.
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  // Initialize COM, so that it is available for use in the library and/or
  // plugins.
  ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);

  flutter::DartProject project(L"data");
  project.set_ui_thread_policy(flutter::UIThreadPolicy::RunOnSeparateThread);

  HWND owner = nullptr;
  if (standalone_browser) {
    if (standby_owner) ::GetWindowThreadProcessId(standby_owner, &launch_pid);
    if (launch_pid || standby_owner || (!command_line_arguments.empty() &&
        command_line_arguments.front().size() == 64)) {
      const HWND primary_window = FindInstanceWindow(false);
      DWORD pid = 0;
      if (primary_window) ::GetWindowThreadProcessId(primary_window, &pid);
      if (launch_pid || standby_owner) {
        if (!pid || pid != launch_pid || (standby_owner && standby_owner != primary_window))
          return EXIT_FAILURE;
        owner = primary_window;
      } else if (pid) {
        const auto& token = command_line_arguments.front();
        const auto profile = L"EcjtuBrowserProfile." + std::wstring(token.begin(), token.end());
        if (::GetPropW(primary_window, profile.c_str())) owner = primary_window;
      }
    }
    project.set_dart_entrypoint("standaloneBrowserMain");
    if (owner) command_line_arguments.emplace_back("--huazhu-managed");
    if (standby_owner) command_line_arguments.emplace_back("--huazhu-standby");
  }
  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  FlutterWindow window(project, standalone_browser, tab_drag_grip, standby_owner,
                       primary, owner, activate_browser);
  POINT primary_point{0, 0};
  const HMONITOR primary_monitor =
      ::MonitorFromPoint(primary_point, MONITOR_DEFAULTTOPRIMARY);
  MONITORINFO monitor_info{sizeof(MONITORINFO)};
  ::GetMonitorInfo(primary_monitor, &monitor_info);
  const UINT dpi = ::GetDpiForSystem();
  const double scale = (dpi == 0 ? 96.0 : static_cast<double>(dpi)) / 96.0;
  const auto browser_scale = browser_size_in_dips ? scale : 1.0;
  const int physical_width = standalone_browser
      ? std::min(static_cast<int>(std::lround(browser_size.cx * browser_scale)),
                 static_cast<int>(monitor_info.rcWork.right - monitor_info.rcWork.left))
      : static_cast<int>(1280 * scale);
  const int physical_height = standalone_browser
      ? std::min(static_cast<int>(std::lround(browser_size.cy * browser_scale)),
                 static_cast<int>(monitor_info.rcWork.bottom - monitor_info.rcWork.top))
      : static_cast<int>(800 * scale);
  const int physical_x = monitor_info.rcWork.left +
      ((monitor_info.rcWork.right - monitor_info.rcWork.left) - physical_width) / 2;
  const int physical_y = monitor_info.rcWork.top +
      ((monitor_info.rcWork.bottom - monitor_info.rcWork.top) - physical_height) / 2;
  Win32Window::Point origin(
      standalone_browser ? physical_x : static_cast<int>(physical_x / scale),
      standalone_browser ? physical_y : static_cast<int>(physical_y / scale));
  Win32Window::Size size(standalone_browser ? physical_width : 1280,
                         standalone_browser ? physical_height : 800);
  if (!window.Create(standalone_browser ? L"华助浏览器" : L"", origin, size,
                     standalone_browser)) {
    if (instance_mutex) ::CloseHandle(instance_mutex);
    return EXIT_FAILURE;
  }
  if (standalone_browser) {
    const HICON icon = LoadIconW(instance, MAKEINTRESOURCEW(IDI_HUAZHU_BROWSER));
    if (icon) {
      SendMessageW(window.GetHandle(), WM_SETICON, ICON_SMALL,
                   reinterpret_cast<LPARAM>(icon));
      SendMessageW(window.GetHandle(), WM_SETICON, ICON_BIG,
                   reinterpret_cast<LPARAM>(icon));
    }
  }
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  ::CoUninitialize();
  if (instance_mutex) {
    ::ReleaseMutex(instance_mutex);
    ::CloseHandle(instance_mutex);
  }
  return EXIT_SUCCESS;
}

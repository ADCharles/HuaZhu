#pragma once

#include <windows.h>

#include <array>
#include <string_view>
#include <string>
#include <cstdint>

namespace ecjtu::browser {

inline constexpr wchar_t kBrowserWindowClass[] = L"EcjtuBrowserDevWindow";
inline constexpr wchar_t kStandaloneBrowserHostProperty[] = L"HuazhuStandaloneBrowserHost";
inline constexpr wchar_t kBrowserDockProperty[] = L"EcjtuBrowserDock";
inline constexpr wchar_t kBrowserDockSlotProperty[] = L"EcjtuBrowserDockSlot";
inline constexpr wchar_t kBrowserAttachedPaneProperty[] = L"EcjtuBrowserAttachedPane";
inline constexpr wchar_t kBrowserPaneOwnerProperty[] = L"EcjtuBrowserPaneOwner";
inline constexpr wchar_t kBrowserTextureHostProperty[] = L"EcjtuBrowserTextureHost";
inline constexpr wchar_t kBrowserFullscreenProperty[] = L"HuazhuWorkbenchFullscreen";
inline constexpr wchar_t kBrowserToolbarHeightProperty[] = L"HuazhuWorkbenchToolbarHeight";
inline constexpr wchar_t kBrowserDirectViewportProperty[] = L"HuazhuDirectViewport";
inline constexpr UINT_PTR kBrowserTextureHostAvailable = 1;
inline constexpr UINT_PTR kBrowserTextureHostPresenting = 2;
inline constexpr ULONG_PTR kActivateBrowser = 0x45434231;
inline constexpr ULONG_PTR kBrowserShortcutRequest = 0x45434232;
inline constexpr ULONG_PTR kBrowserShortcutReply = 0x45434233;
inline constexpr ULONG_PTR kBrowserAutomationRequest = 0x45434234;
inline constexpr ULONG_PTR kBrowserAutomationChunk = 0x45434235;
inline constexpr ULONG_PTR kBrowserAutomationReply = 0x45434236;
inline constexpr ULONG_PTR kBrowserAutomationBegin = 0x45434237;
inline constexpr ULONG_PTR kBrowserAutomationEnd = 0x45434238;
inline constexpr ULONG_PTR kActivateBrowserPassive = 0x45434239;
inline constexpr ULONG_PTR kBrowserCompositedChrome = 0x4543423a;
inline constexpr ULONG_PTR kBrowserCompositedAction = 0x4543423b;
inline constexpr ULONG_PTR kBrowserCompositedQuery = 0x4543423c;
inline constexpr ULONG_PTR kBrowserCompositedReply = 0x4543423d;
inline constexpr ULONG_PTR kBrowserCompositedContextMenu = 0x45434242;
inline constexpr ULONG_PTR kBrowserToolbarMenu = 0x45434243;
inline constexpr ULONG_PTR kBrowserStandaloneConnect = 0x4543423e;
inline constexpr ULONG_PTR kBrowserTakePreparedWindow = 0x4543423f;
inline constexpr wchar_t kPreparedBrowserProperty[] = L"HuazhuPreparedBrowser";

struct PreparedBrowserRequest {
  int tab;
  int window;
  POINT grip;
  bool popup;
  bool activate;
};
inline constexpr DWORD kMaximumLaunchUrl = 32768;
inline constexpr UINT kBrowserHostClosing = WM_APP + 0x2b1;
inline constexpr UINT kBrowserHostAccountChanged = WM_APP + 0x2b2;
inline constexpr UINT kSetBrowserPaneBounds = WM_APP + 0x2b3;
inline constexpr UINT kBrowserThemeChanged = WM_APP + 0x2b4;
inline constexpr UINT kRequestBrowserPaneClose = WM_APP + 0x2b5;
inline constexpr UINT kFinishBrowserPaneClose = WM_APP + 0x2b6;
inline constexpr UINT kBrowserActivationReply = WM_APP + 0x2b7;
inline constexpr UINT kBrowserProxyChanged = WM_APP + 0x2b8;
inline constexpr UINT kBrowserPaneAttached = WM_APP + 0x2b9;
inline constexpr UINT kFlushBrowserResizeTrace = WM_APP + 0x2ba;
inline constexpr UINT kBrowserCompositedPageFrame = WM_APP + 0x2bb;
inline constexpr UINT kBrowserCompositedPopupFrame = WM_APP + 0x2bc;
inline constexpr UINT kBrowserCompositedInput = WM_APP + 0x2bd;
inline constexpr UINT kBrowserCompositedPointer = WM_APP + 0x2be;
inline constexpr UINT kBrowserDragTab = WM_APP + 0x2bf;
inline constexpr UINT kBrowserTabAction = WM_APP + 0x2c0;
inline constexpr UINT kBrowserDropTab = WM_APP + 0x2c1;
inline constexpr UINT kBrowserCloseAccepted = WM_APP + 0x2c2;

// Keep message indices stable across updates.
inline constexpr std::array kBrowserTabCommands{
    "newTab", "selectTab", "closeTab", "back", "forward", "reload", "stop",
    "newEmptyWindow", "zoomIn", "zoomOut", "resetZoom", "print", "",
    "newIncognitoWindow", "fullscreen", "exitFullscreen", "inspect"};

enum class BrowserPointerPhase : WORD { kMove, kLeave, kDown, kUp, kScroll, kFocus };

inline bool BrowserTextureCompositionEnabled() {
  wchar_t value[2]{};
  return GetEnvironmentVariableW(L"ECJTU_BROWSER_TEXTURE_COMPOSITION", value,
                                 ARRAYSIZE(value)) != 1 || value[0] != L'0';
}

inline int BrowserToolbarHeightInPixels(HWND host, UINT dpi) {
  if (GetPropW(host, kBrowserFullscreenProperty)) return 0;
  const auto height = static_cast<int>(reinterpret_cast<INT_PTR>(
      GetPropW(host, kBrowserToolbarHeightProperty)));
  return MulDiv(height > 0 ? height : 89, dpi, 96);
}

inline RECT BrowserDockContentBounds(RECT bounds, UINT dpi) {
  const LONG inset = MulDiv(5, dpi, 96);
  bounds.left += inset;
  bounds.top += MulDiv(1, dpi, 96);
  bounds.right -= inset;
  bounds.bottom -= MulDiv(8, dpi, 96);
  if (bounds.right < bounds.left) bounds.right = bounds.left;
  if (bounds.bottom < bounds.top) bounds.bottom = bounds.top;
  return bounds;
}

inline RECT BrowserDockFrameBounds(const RECT& bounds, UINT dpi) {
  auto frame = BrowserDockContentBounds(bounds, dpi);
  const auto stroke = MulDiv(1, dpi, 96);
  if (!IsRectEmpty(&frame)) InflateRect(&frame, stroke, stroke);
  return frame;
}

inline bool SendBrowserPayload(HWND receiver, HWND sender, ULONG_PTR type,
                               std::string_view payload) {
  constexpr size_t maximum_payload = 1024 * 1024;
  if (!receiver || payload.size() > maximum_payload) return false;
  COPYDATASTRUCT message{type, static_cast<DWORD>(payload.size()),
                         const_cast<char*>(payload.data())};
  DWORD_PTR acknowledged = 0;
  return SendMessageTimeoutW(receiver, WM_COPYDATA,
      reinterpret_cast<WPARAM>(sender), reinterpret_cast<LPARAM>(&message),
      SMTO_ABORTIFHUNG | SMTO_BLOCK, 350, &acknowledged) && acknowledged;
}

inline WPARAM PackBrowserGeometry(LONG first, LONG second) {
  return static_cast<WPARAM>((static_cast<uint64_t>(static_cast<uint32_t>(first)) << 32) |
                             static_cast<uint32_t>(second));
}

inline LONG BrowserGeometryFirst(UINT_PTR value) {
  return static_cast<LONG>(value >> 32);
}

inline LONG BrowserGeometrySecond(UINT_PTR value) {
  return static_cast<LONG>(value & UINT32_MAX);
}

inline bool IsBrowserWindow(HWND window) {
  wchar_t name[64]{};
  return GetClassNameW(window, name, ARRAYSIZE(name)) &&
         std::wstring_view(name) == kBrowserWindowClass;
}

inline HWND FindBrowserForProfile(const std::wstring& property, HWND dock) {
  struct Search {
    const std::wstring_view property;
    HWND dock;
    HWND found = nullptr;
  } search{property, dock};
  EnumWindows([](HWND window, LPARAM data) -> BOOL {
    auto& search = *reinterpret_cast<Search*>(data);
    if (!IsBrowserWindow(window) || !GetPropW(window, search.property.data()))
      return TRUE;
    const auto attached = GetPropW(window, kBrowserDockProperty);
    if (attached && !GetPropW(static_cast<HWND>(attached), search.property.data()))
      return TRUE;
    if (attached == search.dock) {
      search.found = window;
      return FALSE;
    }
    if (!search.found) search.found = window;
    return TRUE;
  }, reinterpret_cast<LPARAM>(&search));
  return search.found;
}

inline HWND FindPreparedBrowserWindow(const std::wstring& profile) {
  struct Search {
    const wchar_t* profile;
    HWND window = nullptr;
  } search{profile.c_str()};
  EnumWindows([](HWND window, LPARAM parameter) -> BOOL {
    auto& search = *reinterpret_cast<Search*>(parameter);
    if (!GetPropW(window, kPreparedBrowserProperty) ||
        !GetPropW(window, search.profile)) return TRUE;
    search.window = window;
    return FALSE;
  }, reinterpret_cast<LPARAM>(&search));
  return search.window;
}

inline void NotifyBrowsers(HWND host, UINT message) {
  struct Event { HWND host; UINT message; } event{host, message};
  EnumWindows([](HWND window, LPARAM data) -> BOOL {
    const auto& event = *reinterpret_cast<const Event*>(data);
    if (IsBrowserWindow(window))
      PostMessageW(window, event.message, reinterpret_cast<WPARAM>(event.host), 0);
    return TRUE;
  }, reinterpret_cast<LPARAM>(&event));
}

inline bool IsDevelopmentBrowserHost(HWND window) {
  wchar_t name[64]{};
  if (!GetClassNameW(window, name, ARRAYSIZE(name)) ||
      GetPropW(window, L"EcjtuExiting")) {
    return false;
  }
  const std::wstring_view window_class(name);
  if (window_class == L"HUAZHU_COMMUNITY_DEV_RUNNER_WINDOW" ||
      window_class == L"HUAZHU_COMMUNITY_TEST_RUNNER_WINDOW") return true;
  const auto slot = reinterpret_cast<HWND>(
      GetPropW(window, kBrowserDockSlotProperty));
  return window_class == L"HUAZHU_COMMUNITY_RUNNER_WINDOW" && slot &&
         GetParent(slot) == window;
}

inline HWND BrowserDockSlot(HWND host) {
  const auto slot = reinterpret_cast<HWND>(GetPropW(host, kBrowserDockSlotProperty));
  return slot && GetParent(slot) == host ? slot : nullptr;
}

inline HWND BrowserPaneParent(HWND host) {
  if (const auto slot = BrowserDockSlot(host)) return slot;
  return host;
}

inline HWND FindDevelopmentBrowserHost(const std::wstring& profile) {
  struct Search {
    const std::wstring_view profile;
    HWND window = nullptr;
  } search{profile};
  EnumWindows([](HWND candidate, LPARAM data) -> BOOL {
    auto& search = *reinterpret_cast<Search*>(data);
    if (!IsDevelopmentBrowserHost(candidate) ||
        !GetPropW(candidate, search.profile.data())) return TRUE;
    search.window = candidate;
    return FALSE;
  }, reinterpret_cast<LPARAM>(&search));
  return search.window;
}

enum class Activation { no_instance, accepted, unavailable };

inline Activation ActivateRunningBrowser(std::string_view url, HWND dock,
                                          const std::wstring& property,
                                          bool foreground = true) {
  const HWND window = FindBrowserForProfile(property, dock);
  if (!window) return Activation::no_instance;
  if (url.size() > kMaximumLaunchUrl) return Activation::unavailable;
  DWORD process_id = 0;
  GetWindowThreadProcessId(window, &process_id);
  if (foreground && process_id) AllowSetForegroundWindow(process_id);
  COPYDATASTRUCT request{foreground ? kActivateBrowser : kActivateBrowserPassive,
                         static_cast<DWORD>(url.size()),
                         const_cast<char*>(url.data())};
  DWORD_PTR acknowledged = 0;
  return SendMessageTimeoutW(window, WM_COPYDATA, reinterpret_cast<WPARAM>(dock),
                              reinterpret_cast<LPARAM>(&request),
                              SMTO_ABORTIFHUNG | SMTO_BLOCK, 350, &acknowledged) &&
                 acknowledged
             ? Activation::accepted : Activation::unavailable;
}

}  // namespace ecjtu::browser

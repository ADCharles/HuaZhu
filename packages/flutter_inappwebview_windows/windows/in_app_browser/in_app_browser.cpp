#include <Windows.h>
#include <windowsx.h>
#include <shellapi.h>
#include <dwmapi.h>
#include <wrl/event.h>

#include <algorithm>
#include <cmath>
#include <cwchar>
#include <filesystem>
#include <utility>
#include <unordered_map>

#include "../utils/log.h"
#include "../utils/window_resize.h"
#include "../utils/resize_timing.h"
#include "../utils/strconv.h"
#include "../webview_environment/webview_environment_manager.h"
#include "../in_app_webview/in_app_webview_manager.h"
#include "in_app_browser.h"
#include "in_app_browser_manager.h"
#include "browser_menu.h"
#include "browser_geometry.h"
#include "browser_profile.h"
#include "browser_inspector.h"

namespace flutter_inappwebview_plugin
{
  namespace
  {
    constexpr int kCaptionHeight = 44;
    constexpr int kTabRowBottom = 44;
    constexpr int kToolbarHeight = 89;
    constexpr wchar_t kStartPage[] = L"https://start.ecjtu.invalid/browser/new-tab.html";

    bool isStartPage(const std::wstring& url) {
      return url == kStartPage ||
          url == L"https://start.ecjtu.invalid/browser/new-tab.html?theme=dark";
    }
    bool isBrowserRecordPage(const std::wstring& url) {
      return url == L"https://start.ecjtu.invalid/browser/library.html" ||
        url == L"https://start.ecjtu.invalid/browser/library.html?theme=dark" ||
        url == L"https://start.ecjtu.invalid/browser/downloads.html" ||
        url == L"https://start.ecjtu.invalid/browser/downloads.html?theme=dark" ||
        url == L"https://start.ecjtu.invalid/browser/settings.html" ||
        url == L"https://start.ecjtu.invalid/browser/settings.html?theme=dark";
    }
    constexpr int kBackButtonId = 4101;
    constexpr int kForwardButtonId = 4102;
    constexpr int kReloadButtonId = 4103;
    constexpr int kCopyLinkMenuId = 9101;
    constexpr int kOpenExternalMenuId = 9102;
    constexpr int kDockMenuId = 9103;
    constexpr UINT kFinishClose = WM_APP + 97;
    constexpr UINT kRetireTab = WM_APP + 98;
    constexpr UINT_PTR kInitialFrameTimer = 0xEC22;

    struct TabRetirement {
      HWND window;
      int32_t tab;
    };

    void CALLBACK RetireTabAfterComposition(PTP_CALLBACK_INSTANCE, void* data) {
      const std::unique_ptr<TabRetirement> pending(static_cast<TabRetirement*>(data));
      DwmFlush();
      PostMessageW(pending->window, kRetireTab, pending->tab, 0);
    }
    int nextTabId = 0;
    std::unordered_map<HWND, InAppBrowser*> g_browserWindows;
    HWND g_dockView = nullptr;
    std::optional<RECT> g_dockBounds;
    int32_t g_dockOwner = 0;

    bool dockTransferAvailable() {
      return IsWindow(g_dockView) &&
        IsWindowVisible(GetAncestor(g_dockView, GA_ROOT));
    }

    bool dockAvailable() {
      return g_dockBounds && IsWindow(g_dockView) &&
        IsWindowVisible(GetAncestor(g_dockView, GA_ROOT)) &&
        g_dockBounds->right > g_dockBounds->left &&
        g_dockBounds->bottom > g_dockBounds->top;
    }

    RECT dockTarget(HWND parent) {
      RECT rect{};
      if (dockAvailable()) {
        rect = *g_dockBounds;
        MapWindowPoints(g_dockView, nullptr, reinterpret_cast<POINT*>(&rect), 2);
      }
      return rect;
    }

    int scaleForWindow(HWND window, int value)
    {
      UINT dpi = GetDpiForWindow(window);
      if (dpi == 0) dpi = 96;
      return MulDiv(value, static_cast<int>(dpi), 96);
    }



  }

  InAppBrowser::InAppBrowser(const FlutterInappwebviewWindowsPlugin* plugin, const InAppBrowserCreationParams& params,
    std::shared_ptr<CustomPlatformView> sourceView)
    : plugin(plugin),
    m_hInstance(GetModuleHandle(nullptr)),
    id(params.id),
    settings(params.initialSettings),
    channelDelegate(std::make_unique<InAppBrowserChannelDelegate>(id, plugin->registrar->messenger())),
    m_tabId(++nextTabId),
    m_sourceView(std::move(sourceView))
  {

    WNDCLASS wndClass = {};
    wndClass.lpszClassName = InAppBrowser::CLASS_NAME;
    wndClass.hInstance = m_hInstance;
    wndClass.hIcon = LoadIcon(NULL, IDI_WINLOGO);
    wndClass.hCursor = LoadCursor(NULL, IDC_ARROW);
    wndClass.hbrBackground = (HBRUSH)GetStockObject(WHITE_BRUSH);
    wndClass.lpfnWndProc = InAppBrowser::WndProc;

    RegisterClass(&wndClass);

    auto parentWindow = plugin->registrar->GetView()->GetNativeWindow();
    m_parentWindow = GetAncestor(parentWindow, GA_ROOT);
    RECT bounds;
    GetWindowRect(parentWindow, &bounds);

    auto x = CW_USEDEFAULT;
    auto y = CW_USEDEFAULT;
    auto width = bounds.right - bounds.left;
    auto height = bounds.bottom - bounds.top;

    if (settings->windowFrame) {
      const UINT parentDpi = GetDpiForWindow(parentWindow);
      const UINT dpi = parentDpi == 0 ? 96 : parentDpi;
      x = MulDiv((int)settings->windowFrame->x, static_cast<int>(dpi), 96);
      y = MulDiv((int)settings->windowFrame->y, static_cast<int>(dpi), 96);
      width = MulDiv((int)settings->windowFrame->width, static_cast<int>(dpi), 96);
      height = MulDiv((int)settings->windowFrame->height, static_cast<int>(dpi), 96);
    }

    m_hWnd = CreateWindowEx(
      settings->windowAlphaValue < 1.0 ? WS_EX_LAYERED : 0,
      wndClass.lpszClassName,		// Window class

      settings->toolbarTopFixedTitle.empty() ? L"" : utf8_to_wide(settings->toolbarTopFixedTitle).c_str(),	// Window text

      (settings->windowType == InAppBrowserWindowType::window ? WS_OVERLAPPEDWINDOW : (WS_CHILDWINDOW | WS_OVERLAPPEDWINDOW)) | WS_CLIPCHILDREN | WS_CLIPSIBLINGS, // Window style

      // Position
      x, y,
      // Size
      width, height,

      settings->windowType == InAppBrowserWindowType::window ? nullptr : parentWindow, // Parent window
      nullptr,             // Menu
      wndClass.hInstance,  // Instance handle
      this                 // Additional application data
    );
    if (!m_hWnd) return;
    g_browserWindows[m_hWnd] = this;
    // Keep the WebView2 controller in a stable client coordinate space when
    // its tab moves between windows with different origins and frame insets.
    m_viewport = CreateWindowExW(0, L"Static", nullptr,
      WS_CHILD | WS_CLIPCHILDREN | WS_CLIPSIBLINGS, 0, 0, 0, 0,
      m_hWnd, nullptr, m_hInstance, nullptr);

    const HINSTANCE executableInstance = GetModuleHandle(nullptr);
    HICON largeIcon = static_cast<HICON>(LoadImageW(executableInstance,
      MAKEINTRESOURCEW(101), IMAGE_ICON, 32, 32, LR_DEFAULTCOLOR));
    HICON smallIcon = static_cast<HICON>(LoadImageW(executableInstance,
      MAKEINTRESOURCEW(101), IMAGE_ICON, 16, 16, LR_DEFAULTCOLOR));
    if (largeIcon) SendMessage(m_hWnd, WM_SETICON, ICON_BIG,
      reinterpret_cast<LPARAM>(largeIcon));
    if (smallIcon) SendMessage(m_hWnd, WM_SETICON, ICON_SMALL,
      reinterpret_cast<LPARAM>(smallIcon));
    MARGINS shadowMargins{1, 1, 1, 1};
    DwmExtendFrameIntoClientArea(m_hWnd, &shadowMargins);

    if (settings->windowAlphaValue < 1.0) {
      SetLayeredWindowAttributes(m_hWnd, 0, (BYTE)(255 * settings->windowAlphaValue), LWA_ALPHA);
    }

    m_toolbarBrush = CreateSolidBrush(RGB(255, 255, 255));
    setChromeStyle(params.chromeStyle);
    SetWindowPos(m_hWnd, nullptr, 0, 0, 0, 0,
      SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER | SWP_NOACTIVATE | SWP_FRAMECHANGED);

    m_pageTitle = utf8_to_wide(settings->toolbarTopFixedTitle);
    if (params.urlRequest && params.urlRequest.value()->url) {
      m_address = utf8_to_wide(params.urlRequest.value()->url.value());
      m_opensStartPage = isStartPage(m_address) || isBrowserRecordPage(m_address);
      m_waitingForInitialPage = !params.windowId.has_value() &&
        (m_opensStartPage || m_address == L"about:blank");
      if (isStartPage(m_address) && m_pageTitle.empty()) m_pageTitle = L"新标签页";
    }
    syncWindowTitle();
    m_creationParams = std::make_unique<InAppBrowserCreationParams>(params);
    if (m_sourceView) {
      auto* source = m_sourceView->view->webView.get();
      wil::unique_cotaskmem_string title, address;
      if (SUCCEEDED(source->get_DocumentTitle(&title)) && title) {
        m_pageTitle = title.get();
        syncWindowTitle();
      }
      if (SUCCEEDED(source->get_Source(&address)) && address)
        m_address = address.get();
      m_loading = false;
      m_waitingForInitialPage = false;
      m_initialFrameReady = true;
      channelDelegate->onBrowserCreated();
    } else {
      createWebView(params);
    }
    if (!settings->hidden) show();
  }

  void InAppBrowser::ensureChrome(bool prepareGrouped)
  {
    if (m_chrome || !*m_alive || destroyed_ ||
        (m_groupOwner && !prepareGrouped)) return;
    m_chrome = std::make_unique<BrowserChromeHost>(m_hWnd,
      [this]() { return chromeState(); },
      [this](const flutter::EncodableMap& action) {
        m_actions.push_back(action);
        PostMessage(m_hWnd, WM_APP + 94, 0, 0);
      },
      [this](double height) {
        m_chromeHeight = height;
        if (!m_groupOwner) layoutActiveWebView();
      },
      [this]() {
        presentIfReady();
      },
      [](HWND view, const flutter::MethodCall<flutter::EncodableValue>& call,
         std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
        const auto& method = call.method_name();
        const auto* options =
            std::get_if<flutter::EncodableMap>(call.arguments());
        if (method == "browserHistory" || method == "browserDownloads" ||
            method == "browserSuggestions") {
          result->Success(flutter::EncodableValue(ReadBrowserProfile(
              method, options ? *options : flutter::EncodableMap{})));
        } else if (method == "browserSearchEngine") {
          result->Success(flutter::EncodableValue(BrowserSearchEngine()));
        } else if (method == "dismissToolbarMenu") {
          DismissBrowserMenu(view);
          result->Success();
        } else if (method == "showToolbarMenu" && options) {
          ShowBrowserToolbarMenu(view, *options, std::move(result));
        } else {
          result->NotImplemented();
        }
      },
      DismissBrowserMenu);
  }

  void InAppBrowser::createWebView(const InAppBrowserCreationParams& params)
  {
    if (m_creating || destroyed_) return;
    m_creating = true;
    m_error.clear();
    m_loading = true;
    InAppWebViewCreationParams webViewParams = {
      id,
      params.initialWebViewSettings,
      params.initialUserScripts
    };

    auto webViewEnvironment = params.webViewEnvironmentId.has_value() && map_contains(plugin->webViewEnvironmentManager->webViewEnvironments, params.webViewEnvironmentId.value())
      ? plugin->webViewEnvironmentManager->webViewEnvironments.at(params.webViewEnvironmentId.value()).get() : nullptr;
    wil::com_ptr<ICoreWebView2Environment> popupEnvironment;
    if (params.windowId && plugin->inAppWebViewManager) {
      const auto& pending = plugin->inAppWebViewManager->windowWebViews;
      if (auto popup = pending.find(*params.windowId); popup != pending.end())
        popupEnvironment = popup->second->environment;
    }

    InAppWebView::createInAppWebViewEnv(m_viewport, false, webViewEnvironment, params.initialWebViewSettings,
      [this, alive = m_alive, params, webViewParams](wil::com_ptr<ICoreWebView2Environment> webViewEnv, wil::com_ptr<ICoreWebView2Controller> webViewController, wil::com_ptr<ICoreWebView2CompositionController> webViewCompositionController) -> void
      {
        if (!*alive) {
          if (webViewController) webViewController->Close();
          return;
        }
        m_creating = false;
        if (webViewEnv && webViewController) {
          webView = std::make_shared<InAppWebView>(this, this->plugin, webViewParams, m_viewport, std::move(webViewEnv), std::move(webViewController), nullptr);
          webView->initChannel(std::nullopt, InAppBrowser::METHOD_CHANNEL_NAME_PREFIX + id);
          watchWebView();
          if (m_dark && m_opensStartPage) {
            if (auto controller2 = webView->webViewController.try_query<ICoreWebView2Controller2>())
              controller2->put_DefaultBackgroundColor({255, 32, 34, 38});
          }
          if (auto controller3 = webView->webViewController.try_query<ICoreWebView2Controller3>()) {
            const UINT dpi = GetDpiForWindow(m_viewport);
            controller3->put_RasterizationScale((dpi == 0 ? 96.0 : dpi) / 96.0);
            controller3->put_ShouldDetectMonitorScaleChanges(TRUE);
          }
          (m_groupOwner ? m_groupOwner : this)->layoutActiveWebView();
          publishChrome();
          presentIfReady();

          if (channelDelegate) {
            channelDelegate->onBrowserCreated();
          }

          if (params.windowId.has_value()) {
            if (plugin->inAppWebViewManager) {
              auto& pending = plugin->inAppWebViewManager->windowWebViews;
              const auto popup = pending.find(*params.windowId);
              if (popup != pending.end()) {
                auto request = pending.extract(popup);
                if (FAILED(request.mapped()->complete(webView->webView.get()))) {
                  m_loading = false;
                  m_initialFrameReady = true;
                  m_error = "网页未能打开，请重试";
                  publishChrome();
                }
              }
            }
          }
          else if (params.urlRequest.has_value()) {
            const auto& initialUrl = params.urlRequest.value()->url;
            if (initialUrl && initialUrl.value() != "about:blank") {
              webView->loadUrl(params.urlRequest.value());
            }
          }
          else if (params.assetFilePath.has_value()) {
            webView->loadFile(params.assetFilePath.value());
          }
          else if (params.data.has_value()) {
            webView->loadData(params.data.value());
          }
        }
        else {
          if (params.windowId && plugin->inAppWebViewManager)
            plugin->inAppWebViewManager->windowWebViews.erase(*params.windowId);
          m_loading = false;
          m_error = "网页视图暂时无法打开，请重试";
          publishChrome();
          presentIfReady();
        }
      }, std::move(popupEnvironment));
  }

  void InAppBrowser::watchWebView()
  {
    const auto alive = m_alive;
    auto* core = webView->webView.get();
    core->add_HistoryChanged(
      Microsoft::WRL::Callback<ICoreWebView2HistoryChangedEventHandler>(
        [this, alive](ICoreWebView2*, IUnknown*) -> HRESULT {
          if (*alive) refreshNavigationState();
          return S_OK;
        }).Get(), &m_historyToken);
    core->add_SourceChanged(
      Microsoft::WRL::Callback<ICoreWebView2SourceChangedEventHandler>(
        [this, alive](ICoreWebView2*, ICoreWebView2SourceChangedEventArgs*) -> HRESULT {
          if (*alive) refreshNavigationState();
          return S_OK;
        }).Get(), &m_sourceToken);
    core->add_NavigationStarting(
      Microsoft::WRL::Callback<ICoreWebView2NavigationStartingEventHandler>(
        [this, alive](ICoreWebView2*, ICoreWebView2NavigationStartingEventArgs* args) -> HRESULT {
          if (!*alive) return S_OK;
          wil::unique_cotaskmem_string uri;
          if (FAILED(args->get_Uri(&uri)) || !uri ||
              wcscmp(uri.get(), L"about:blank") == 0) return S_OK;
          if (auto controller2 = webView->webViewController.try_query<ICoreWebView2Controller2>()) {
            const bool darkLocal = m_dark && (isStartPage(uri.get()) || isBrowserRecordPage(uri.get()));
            controller2->put_DefaultBackgroundColor(darkLocal ?
                COREWEBVIEW2_COLOR{255, 32, 34, 38} : COREWEBVIEW2_COLOR{255, 255, 255, 255});
          }
          UINT64 navigationId{};
          if (SUCCEEDED(args->get_NavigationId(&navigationId))) m_navigationId = navigationId;
          m_waitingForInitialPage = false;
          m_loading = true;
          if (isStartPage(m_address)) m_address = uri.get();
          publishChrome();
          return S_OK;
        }).Get(), &m_startToken);
    if (auto core2 = webView->webView.try_query<ICoreWebView2_2>()) {
      core2->add_DOMContentLoaded(
        Microsoft::WRL::Callback<ICoreWebView2DOMContentLoadedEventHandler>(
          [this, alive](ICoreWebView2*, ICoreWebView2DOMContentLoadedEventArgs* args) -> HRESULT {
            UINT64 navigationId{};
            if (*alive && !m_waitingForInitialPage &&
                !m_initialFrameReady &&
                SUCCEEDED(args->get_NavigationId(&navigationId)) &&
                (!m_navigationId || *m_navigationId == navigationId)) {
              if (isBrowserRecordPage(m_address) || isStartPage(m_address)) {
                m_initialFrameReady = true;
                auto* owner = m_groupOwner ? m_groupOwner : this;
                owner->layoutActiveWebView();
                owner->publishChrome();
                presentIfReady();
              } else if (!m_opensStartPage) {
                stageInitialFrame();
              }
            }
            return S_OK;
          }).Get(), &m_domToken);
    }
    core->add_NavigationCompleted(
      Microsoft::WRL::Callback<ICoreWebView2NavigationCompletedEventHandler>(
        [this, alive](ICoreWebView2* sender, ICoreWebView2NavigationCompletedEventArgs* args) -> HRESULT {
          if (!*alive) return S_OK;
          UINT64 navigationId{};
          if (m_navigationId && SUCCEEDED(args->get_NavigationId(&navigationId)) &&
              *m_navigationId != navigationId) return S_OK;
          if (!m_waitingForInitialPage) {
            BOOL success = FALSE;
            COREWEBVIEW2_WEB_ERROR_STATUS status{};
            args->get_IsSuccess(&success);
            args->get_WebErrorStatus(&status);
            if (!success && status == COREWEBVIEW2_WEB_ERROR_STATUS_OPERATION_CANCELED)
              return S_OK;
            const bool recovering = !m_error.empty();
            m_loading = false;
            if (!success) {
              m_initialFrameReady = true;
              m_learningAuthorizationError = false;
              m_error = status == COREWEBVIEW2_WEB_ERROR_STATUS_HOST_NAME_NOT_RESOLVED
                ? "找不到网站地址，请检查网络后重试"
                : status == COREWEBVIEW2_WEB_ERROR_STATUS_CERTIFICATE_EXPIRED
                  ? "网站证书已过期"
                  : "网页加载失败，请重试";
            } else {
              m_learningAuthorizationError = false;
              m_error.clear();
              wil::unique_cotaskmem_string title;
              if (SUCCEEDED(sender->get_DocumentTitle(&title)) && title)
                didChangeTitle(wide_to_utf8(title.get()));
              if (!m_initialFrameReady) stageInitialFrame();
            }
            auto* owner = m_groupOwner ? m_groupOwner : this;
            if (recovering || !success || isStartPage(m_address)) owner->layoutActiveWebView();
          }
          refreshNavigationState();
          presentIfReady();
          return S_OK;
        }).Get(), &m_completeToken);
    core->add_ProcessFailed(
      Microsoft::WRL::Callback<ICoreWebView2ProcessFailedEventHandler>(
        [this, alive](ICoreWebView2*, ICoreWebView2ProcessFailedEventArgs* args) -> HRESULT {
          if (!*alive || !args) return S_OK;
          COREWEBVIEW2_PROCESS_FAILED_KIND kind{};
          if (FAILED(args->get_ProcessFailedKind(&kind))) return S_OK;
          if (kind == COREWEBVIEW2_PROCESS_FAILED_KIND_RENDER_PROCESS_UNRESPONSIVE ||
              kind == COREWEBVIEW2_PROCESS_FAILED_KIND_RENDER_PROCESS_EXITED) {
            m_error = "网页没有响应，请刷新重试";
            m_loading = false;
            publishChrome();
          } else if (kind == COREWEBVIEW2_PROCESS_FAILED_KIND_BROWSER_PROCESS_EXITED) {
            m_error = "网页暂时无法显示，请关闭后重新打开";
            m_loading = false;
            publishChrome();
          }
          return S_OK;
        }).Get(), &m_failedToken);
    webView->webViewController->add_AcceleratorKeyPressed(
      Microsoft::WRL::Callback<ICoreWebView2AcceleratorKeyPressedEventHandler>(
        [this, alive](ICoreWebView2Controller*, ICoreWebView2AcceleratorKeyPressedEventArgs* args) -> HRESULT {
          if (!*alive) return S_OK;
          COREWEBVIEW2_KEY_EVENT_KIND kind{};
          UINT key{};
          COREWEBVIEW2_PHYSICAL_KEY_STATUS status{};
          if (FAILED(args->get_KeyEventKind(&kind)) || kind != COREWEBVIEW2_KEY_EVENT_KIND_KEY_DOWN ||
              FAILED(args->get_VirtualKey(&key)) || FAILED(args->get_PhysicalKeyStatus(&status)))
            return S_OK;
          auto* owner = m_groupOwner ? m_groupOwner : this;
          if (!(GetAsyncKeyState(VK_CONTROL) & 0x8000) || (GetAsyncKeyState(VK_MENU) & 0x8000))
            return S_OK;
          const bool shift = (GetAsyncKeyState(VK_SHIFT) & 0x8000) != 0;
          const char* action = nullptr;
          if (key == VK_TAB) action = shift ? "previousTab" : "nextTab";
          else if (!shift && key == 'T') action = "newTab";
          else if (!shift && key == 'W') action = "closeTab";
          else if (!shift && key == 'N') action = "newWindow";
          else if (!shift && key == 'H') action = "history";
          else if (!shift && key == 'J') action = "downloads";
          if (!action) return S_OK;
          args->put_Handled(TRUE);
          if (!status.WasKeyDown) {
            using V = flutter::EncodableValue;
            owner->m_actions.push_back({{V("name"), V(action)}});
            PostMessage(owner->m_hWnd, WM_APP + 94, 0, 0);
          }
          return S_OK;
        }).Get(), &m_keyToken);
  }

  void InAppBrowser::releaseWebView()
  {
    if (!webView) {
      if (m_sourceView) m_sourceView->ReturnToPane();
      m_sourceView.reset();
      return;
    }
    if (webView->channelDelegate) webView->channelDelegate->UnregisterMethodCallHandler();
    if (m_sourceView) {
      auto* core = webView->webView.get();
      core->remove_HistoryChanged(m_historyToken);
      core->remove_SourceChanged(m_sourceToken);
      core->remove_NavigationStarting(m_startToken);
      core->remove_NavigationCompleted(m_completeToken);
      if (auto core2 = webView->webView.try_query<ICoreWebView2_2>())
        core2->remove_DOMContentLoaded(m_domToken);
      core->remove_ProcessFailed(m_failedToken);
      webView->webViewController->remove_AcceleratorKeyPressed(m_keyToken);
      webView->inAppBrowser = nullptr;
      m_sourceView->ReturnToPane();
      webView->initChannel(webView->id, std::nullopt);
      m_sourceView.reset();
    }
    webView.reset();
  }

  InAppBrowser* InAppBrowser::activeBrowser() noexcept
  {
    return m_activeBrowser ? m_activeBrowser : this;
  }

  RECT InAppBrowser::webViewBounds(RECT bounds) const
  {
    const bool docked = (GetWindowLongPtrW(m_hWnd, GWL_STYLE) & WS_CHILD) != 0;
    return ecjtu::BrowserPageBounds(m_hWnd, bounds, m_chromeHeight, docked);
  }

  void InAppBrowser::updateDockedRegion(RECT client)
  {
    const bool docked = (GetWindowLongPtrW(m_hWnd, GWL_STYLE) & WS_CHILD) != 0;
    ecjtu::ApplyBrowserDockRegion(m_hWnd, client, docked);
  }

  void InAppBrowser::moveViewportTo(InAppBrowser* owner)
  {
    if (!IsWindow(m_viewport) || GetParent(m_viewport) == owner->m_hWnd) return;
    ShowWindow(m_viewport, SW_HIDE);
    SetParent(m_viewport, owner->m_hWnd);
    if (webView && webView->webViewController)
      webView->webViewController->NotifyParentWindowPositionChanged();
  }

  void InAppBrowser::resizeWebView(InAppBrowser* active, RECT bounds)
  {
    if (!active->webView || !active->webView->webViewController ||
        !IsWindow(active->m_viewport)) return;

    const RECT frame = webViewBounds(bounds);
    const HWND viewport = active->m_viewport;
    RECT previousFrame{};
    GetWindowRect(viewport, &previousFrame);
    MapWindowPoints(HWND_DESKTOP, m_hWnd,
      reinterpret_cast<POINT*>(&previousFrame), 2);

    const RECT page{0, 0, frame.right - frame.left, frame.bottom - frame.top};
    auto* controller = active->webView->webViewController.get();
    RECT previousPage{};
    const RECT content = LayoutBrowserInspector(active->webView.get(), page);
    if (FAILED(controller->get_Bounds(&previousPage)) || !EqualRect(&previousPage, &content))
      controller->put_Bounds(content);
    if (!EqualRect(&previousFrame, &frame)) {
      SetWindowPos(viewport, nullptr, frame.left, frame.top, page.right, page.bottom,
        SWP_NOZORDER | SWP_NOACTIVATE);
      controller->NotifyParentWindowPositionChanged();
    }
  }

  void InAppBrowser::stageInitialFrame()
  {
    if (m_preparingInitialFrame || !webView || !webView->webViewController) return;
    m_preparingInitialFrame = true;
    auto* owner = m_groupOwner ? m_groupOwner : this;
    RECT bounds{};
    GetClientRect(owner->m_hWnd, &bounds);
    owner->resizeWebView(this, bounds);
    SetWindowPos(m_viewport, HWND_BOTTOM, 0, 0, 0, 0,
      SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE | SWP_SHOWWINDOW);
    webView->webViewController->put_IsVisible(TRUE);

    if (!SetTimer(m_hWnd, kInitialFrameTimer, 750, nullptr)) {
      finishInitialFrame();
      return;
    }
    webView->waitForRenderedFrame([this, alive = m_alive] {
      if (*alive) finishInitialFrame();
    });
  }

  void InAppBrowser::finishInitialFrame()
  {
    if (!m_preparingInitialFrame) return;
    KillTimer(m_hWnd, kInitialFrameTimer);
    m_preparingInitialFrame = false;
    m_initialFrameReady = true;
    auto* owner = m_groupOwner ? m_groupOwner : this;
    if (owner->activeBrowser() != this && m_viewport != owner->m_presentedViewport) {
      ShowWindow(m_viewport, SW_HIDE);
      if (webView && webView->webViewController)
        webView->webViewController->put_IsVisible(FALSE);
    }
    owner->layoutActiveWebView();
    owner->publishChrome();
    presentIfReady();
  }

  void InAppBrowser::layoutActiveWebView()
  {
    if (IsIconic(m_hWnd)) return;
    RECT bounds{};
    ecjtu::ResizeTiming timing(3, m_hWnd);
    GetClientRect(m_hWnd, &bounds);
    updateDockedRegion(bounds);
    auto* active = activeBrowser();
    resizeWebView(active, bounds);
    if (m_activationPending) return;
    if (active->webView && active->webView->webViewController &&
        active->m_error.empty() &&
        active->m_initialFrameReady) {
      const auto viewport = active->m_viewport;
      const bool shown = (GetWindowLongPtrW(viewport, GWL_STYLE) & WS_VISIBLE) != 0;
      auto* controller = active->webView->webViewController.get();
      BOOL visible = FALSE;
      controller->get_IsVisible(&visible);
      if (!visible) controller->put_IsVisible(TRUE);
      if (!shown || viewport != m_presentedViewport) {
        const HWND previous = std::exchange(m_presentedViewport, viewport);
        SetWindowPos(viewport, HWND_TOP, 0, 0, 0, 0,
          SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE | SWP_SHOWWINDOW);
        if (previous && previous != viewport) {
          for (auto* tab : orderedTabs()) {
            if (tab->m_viewport != previous) continue;
            ShowWindow(previous, SW_HIDE);
            if (tab->webView && tab->webView->webViewController)
              tab->webView->webViewController->put_IsVisible(FALSE);
            break;
          }
        }
      }
    }
    if (m_chrome) m_chrome->layout(m_chromeHeight);
  }

  void InAppBrowser::activateBrowser(InAppBrowser* browser, std::function<void(bool)> ready)
  {
    if (!browser || (browser != this &&
        std::find(m_mergedBrowsers.begin(), m_mergedBrowsers.end(), browser) ==
          m_mergedBrowsers.end())) {
      if (ready) ready(false);
      return;
    }
    if (m_chrome) m_chrome->dismissMenu();
    const bool changing = browser != activeBrowser();
    m_activeBrowser = browser == this ? nullptr : browser;
    if (IsIconic(m_hWnd)) {
      m_activationPending = false;
      if (ready) ready(false);
      return;
    }
    if ((changing || m_activationPending) && m_presentedViewport &&
        m_chrome && m_chrome->firstFramePresented()) {
      m_activationPending = true;
      if (browser->m_initialFrameReady && browser->webView &&
          browser->webView->webViewController)
        browser->webView->webViewController->put_IsVisible(TRUE);
      RECT bounds{};
      GetClientRect(m_hWnd, &bounds);
      resizeWebView(browser, bounds);
      m_chrome->publish([this, alive = m_alive, browser, ready = std::move(ready)] {
        if (*alive && m_activationPending) finishTabActivation();
        if (ready) ready(*alive && activeBrowser() == browser);
      });
      return;
    }
    finishTabActivation();
    if (ready) ready(true);
  }

  flutter::EncodableMap InAppBrowser::getAutomationWindow()
  {
    using V = flutter::EncodableValue;
    auto* owner = m_groupOwner ? m_groupOwner : this;
    return {{V("windowId"), V(owner->id)},
            {V("active"), V(owner->activeBrowser() == this)}};
  }

  void InAppBrowser::activateForAutomation(bool foreground, std::function<void(bool)> ready)
  {
    auto* owner = m_groupOwner ? m_groupOwner : this;
    if (m_tabRetiring || m_rootTabClosed || !IsWindow(owner->m_hWnd)) {
      ready(false);
      return;
    }
    if (foreground) {
      if (IsIconic(owner->m_hWnd)) ShowWindow(owner->m_hWnd, SW_RESTORE);
      SetForegroundWindow(owner->m_hWnd);
    }
    if (IsIconic(owner->m_hWnd)) ready(false);
    else if (owner->activeBrowser() == this && !owner->m_activationPending) ready(true);
    else owner->activateBrowser(this, std::move(ready));
  }

  void InAppBrowser::finishTabActivation()
  {
    m_activationPending = false;
    auto* browser = activeBrowser();
    syncWindowTitle();
    layoutActiveWebView();
    if (auto* closing = std::exchange(m_closeAfterPresentation, nullptr);
        closing && closing != browser) {
      closing->m_tabRetiring = true;
      if (closing == this) m_rootTabClosed = true;
      auto pending = std::make_unique<TabRetirement>(
        TabRetirement{closing->m_hWnd, closing->m_tabId});
      if (TrySubmitThreadpoolCallback(RetireTabAfterComposition, pending.get(), nullptr))
        pending.release();
      else
        PostMessageW(closing->m_hWnd, kRetireTab, closing->m_tabId, 0);
    }
    publishChrome();
  }

  const std::vector<InAppBrowser*>& InAppBrowser::orderedTabs()
  {
    std::vector<InAppBrowser*> live;
    if (!m_rootTabClosed) live.push_back(this);
    for (auto* tab : m_mergedBrowsers) {
      if (!tab->m_tabRetiring) live.push_back(tab);
    }
    m_tabOrder.erase(std::remove_if(m_tabOrder.begin(), m_tabOrder.end(),
      [&](auto* tab) { return std::find(live.begin(), live.end(), tab) == live.end(); }),
      m_tabOrder.end());
    for (auto* tab : live) {
      if (std::find(m_tabOrder.begin(), m_tabOrder.end(), tab) == m_tabOrder.end())
        m_tabOrder.push_back(tab);
    }
    return m_tabOrder;
  }

  size_t InAppBrowser::tabInsertionIndex(POINT point)
  {
    if (!ScreenToClient(m_hWnd, &point)) return orderedTabs().size();
    const double x = point.x * 96.0 / (std::max)(1U, GetDpiForWindow(m_hWnd));
    const auto& order = orderedTabs();
    for (size_t i = 0; i < order.size(); ++i) {
      const auto id = order[i]->m_tabId;
      const auto center = std::find_if(m_tabDropCenters.begin(), m_tabDropCenters.end(),
        [id](const auto& entry) { return entry.first == id; });
      if (center != m_tabDropCenters.end() && x < center->second) return i;
    }
    return order.size();
  }

  void InAppBrowser::adoptBrowser(InAppBrowser* browser, std::optional<size_t> index)
  {
    if (!browser || browser == this || browser->m_groupOwner) return;
    const auto incoming = browser->orderedTabs();
    auto* selected = browser->activeBrowser();
    orderedTabs();
    const auto slot = (std::min)(index.value_or(m_tabOrder.size()), m_tabOrder.size());
    browser->m_mergedBrowsers.clear();
    browser->m_tabOrder.clear();
    browser->m_activeBrowser = nullptr;
    browser->m_activationPending = false;
    browser->m_closeAfterPresentation = nullptr;
    for (auto* item : incoming) {
      item->m_groupOwner = this;
      item->moveViewportTo(this);
      m_mergedBrowsers.push_back(item);
    }
    m_tabOrder.insert(m_tabOrder.begin() + slot, incoming.begin(), incoming.end());
    const bool stageStartPage = m_presentedViewport && selected->m_initialFrameReady &&
        selected->webView && isStartPage(selected->m_address);
    if (stageStartPage) selected->m_initialFrameReady = false;
    activateBrowser(selected);
    if (stageStartPage) selected->stageInitialFrame();
    ShowWindow(browser->m_hWnd, SW_HIDE);
    if (browser->m_rootTabClosed) browser->close();
  }

  void InAppBrowser::close() const
  {
    PostMessage(m_hWnd, WM_CLOSE, 0, 0);
  }

  void InAppBrowser::show(std::function<void(bool)> completion, bool activate)
  {
    if (!*m_alive || destroyed_) {
      if (completion) completion(false);
      return;
    }
    if (m_groupOwner) {
      m_groupOwner->activateBrowser(this);
      if (completion) completion(true);
      return;
    }
    if (completion) m_pendingShow.emplace_back(std::move(completion));
    m_showRequested = true;
    m_activateOnShow = activate;
    ensureChrome();
    presentIfReady();
  }

  void InAppBrowser::showForDrag(POINT grip, std::function<void(bool)> completion)
  {
    m_openingDragGrip = grip;
    show(std::move(completion));
  }

  void InAppBrowser::presentIfReady()
  {
    if (!*m_alive || destroyed_ || m_groupOwner || !m_showRequested ||
        !m_chrome || (m_chrome->valid() && !m_chrome->firstFramePresented()) ||
        (m_error.empty() && !webView && !m_sourceView && !m_creating)) return;
    if (m_opensStartPage && !m_initialFrameReady && m_error.empty() && !m_sourceView) return;
    m_showRequested = false;
    auto completions = std::move(m_pendingShow);
    if (m_sourceView && !webView) {
      if (!m_sourceView->MoveToBrowser(m_viewport)) {
        for (auto& completion : completions) completion(false);
        return;
      }
      webView = m_sourceView->view;
      webView->channelDelegate->UnregisterMethodCallHandler();
      webView->inAppBrowser = this;
      webView->initChannel(std::nullopt, InAppBrowser::METHOD_CHANNEL_NAME_PREFIX + id);
      watchWebView();
      refreshNavigationState();
    }
    syncWindowTitle();
    layoutActiveWebView();
    const auto dragGrip = m_openingDragGrip;
    m_openingDragGrip.reset();
    POINT cursor{};
    const bool dragging = dragGrip && (GetAsyncKeyState(VK_LBUTTON) & 0x8000) &&
                          GetCursorPos(&cursor);
    if (dragging) {
      SetWindowPos(m_hWnd, nullptr,
        cursor.x - scaleForWindow(m_hWnd, dragGrip->x + 6),
        cursor.y - scaleForWindow(m_hWnd, dragGrip->y + 5),
        0, 0, SWP_NOSIZE | SWP_NOZORDER | SWP_NOACTIVATE);
      ReleaseCapture();
    }
    ShowWindow(m_hWnd, m_activateOnShow ? SW_SHOW : SW_SHOWNOACTIVATE);
    if (dragging) followCursorUntilRelease();
    for (auto& completion : completions) completion(true);
  }

  void InAppBrowser::refreshNavigationState()
  {
    if (!webView || !webView->webView) return;
    BOOL back = FALSE, forward = FALSE;
    webView->webView->get_CanGoBack(&back);
    webView->webView->get_CanGoForward(&forward);
    m_canGoBack = back != FALSE;
    m_canGoForward = forward != FALSE;
    wil::unique_cotaskmem_string source;
    if (SUCCEEDED(webView->webView->get_Source(&source)) && source &&
        (!m_waitingForInitialPage || wcscmp(source.get(), L"about:blank") != 0)) {
      m_address = source.get();
    }
    publishChrome();
    const HWND target = m_groupOwner ? m_groupOwner->m_hWnd : m_hWnd;
    RECT toolbar{};
    GetClientRect(target, &toolbar);
    toolbar.bottom = scaleForWindow(target, kToolbarHeight);
    InvalidateRect(target, &toolbar, FALSE);
  }

  void InAppBrowser::setDockTarget(HWND view, const flutter::EncodableMap* bounds)
  {
    if (!bounds) return;
    using V = flutter::EncodableValue;
    const auto ownerEntry = bounds->find(V("owner"));
    const auto* owner = ownerEntry == bounds->end() ? nullptr
        : std::get_if<int32_t>(&ownerEntry->second);
    if (!owner) return;
    const bool clearing = bounds->find(V("left")) == bounds->end();
    if (clearing && (g_dockView != view || g_dockOwner != *owner)) return;
    const bool wasAvailable = dockAvailable();
    g_dockView = view;
    g_dockOwner = clearing ? 0 : *owner;
    g_dockBounds.reset();
    if (!clearing) {
      const double scale = GetDpiForWindow(view) / 96.0;
      auto coordinate = [&](const char* name) -> LONG {
        auto found = bounds->find(flutter::EncodableValue(name));
        if (found == bounds->end()) return 0;
        auto value = std::get_if<double>(&found->second);
        return value ? static_cast<LONG>(std::lround(*value * scale)) : 0;
      };
      g_dockBounds = RECT{coordinate("left"), coordinate("top"), coordinate("right"), coordinate("bottom")};
    }
    if (wasAvailable != dockAvailable()) {
      for (const auto& [window, browser] : g_browserWindows) {
        if (browser && !browser->m_groupOwner && IsWindow(window))
          browser->publishChrome();
      }
    }
  }

  void InAppBrowser::followCursorUntilRelease()
  {
    if (!IsWindow(m_hWnd) || m_inSizeMove || m_followPending ||
        !(GetAsyncKeyState(VK_LBUTTON) & 0x8000)) return;
    const HWND foreground = GetForegroundWindow();
    if (GetWindowThreadProcessId(foreground, nullptr) != GetCurrentThreadId()) return;
    GUITHREADINFO thread{sizeof(thread)};
    if (GetGUIThreadInfo(GetCurrentThreadId(), &thread) &&
        (thread.flags & GUI_INMOVESIZE)) return;
    POINT cursor{};
    if (!GetCursorPos(&cursor)) return;
    const RECT target = dockTarget(m_parentWindow);
    m_parentDockArmed = !PtInRect(&target, cursor);
    ReleaseCapture();
    SetForegroundWindow(m_hWnd);
    // Enter USER32's move loop after the tab transfer and any owner promotion
    // have returned. The mouse is already down on the original window.
    m_followPending = PostMessage(m_hWnd, WM_SYSCOMMAND, SC_MOVE | HTCAPTION,
      MAKELPARAM(cursor.x, cursor.y)) != FALSE;
  }

  void InAppBrowser::setChromeTheme(bool dark)
  {
    m_dark = dark;
    if (m_toolbarBrush) DeleteObject(m_toolbarBrush);
    m_toolbarBrush = CreateSolidBrush(dark ? RGB(32, 34, 38) : RGB(255, 255, 255));
    BOOL enabled = dark;
    DwmSetWindowAttribute(m_hWnd, 20, &enabled, sizeof(enabled));
    InvalidateRect(m_hWnd, nullptr, FALSE);
    publishChrome();
  }


  flutter::EncodableMap InAppBrowser::chromeState()
  {
    using V = flutter::EncodableValue;
    const bool docked = (GetWindowLongPtrW(m_hWnd, GWL_STYLE) & WS_CHILD) != 0;
    const HWND window = docked ? GetAncestor(m_hWnd, GA_ROOT) : m_hWnd;
    flutter::EncodableList tabs;
    auto append = [&](InAppBrowser* browser) {
      auto view = browser->webView;
      if (!view && browser->m_sourceView) view = browser->m_sourceView->view;
      flutter::EncodableMap tab{
        {V("id"), V(browser->m_tabId)}, {V("title"), V(wide_to_utf8(browser->m_pageTitle))},
        {V("url"), V(wide_to_utf8(browser->m_address))}};
      if (view && (!browser->m_loading || browser->m_displayedFavicon.empty()) &&
          browser->m_displayedFavicon != view->favicon()) {
        browser->m_displayedFavicon = view->favicon();
      }
      if (!browser->m_displayedFavicon.empty())
        tab.emplace(V("icon"), V(browser->m_displayedFavicon));
      tabs.emplace_back(std::move(tab));
    };
    for (auto* browser : orderedTabs()) {
      if (browser == m_closeAfterPresentation && browser != activeBrowser()) continue;
      append(browser);
    }
    auto* active = activeBrowser();
    const bool canMerge = !docked && std::any_of(g_browserWindows.begin(), g_browserWindows.end(),
      [this](const auto& entry) {
        const auto* other = entry.second;
        return other && other != this && !other->m_groupOwner && !other->destroyed_ &&
               IsWindowVisible(entry.first) && !IsIconic(entry.first) &&
               !(GetWindowLongPtrW(entry.first, GWL_STYLE) & WS_CHILD);
      });
    return {{V("tabs"), V(tabs)}, {V("active"), V(active->m_tabId)},
      {V("url"), V(wide_to_utf8(active->m_address))},
      {V("back"), V(active->m_canGoBack)}, {V("forward"), V(active->m_canGoForward)},
      {V("docked"), V(docked)}, {V("maximized"), V(IsZoomed(window) != FALSE)}, {V("colorStyle"), V(m_colorStyle)}, {V("dark"), V(m_dark)}, {V("font"), V(m_font)}, {V("textScale"), V(m_textScale)},
      {V("dockAvailable"), V(dockTransferAvailable())},
      {V("canMerge"), V(canMerge)},
      {V("topmost"), V((GetWindowLongPtrW(m_hWnd, GWL_EXSTYLE) & WS_EX_TOPMOST) != 0)},
      {V("loading"), V(!isStartPage(active->m_address) &&
          !isBrowserRecordPage(active->m_address) &&
          (active->m_loading || (!active->m_initialFrameReady && active->m_error.empty())))},
      {V("contentReady"), V(active->m_initialFrameReady || m_presentedViewport != nullptr)},
      {V("error"), V(active->m_error)},
      {V("learningAuthorizationError"), V(active->m_learningAuthorizationError)}};
  }

  void InAppBrowser::showLearningAuthorizationError()
  {
    m_learningAuthorizationError = true;
    m_error = "学习通未接受本次登录";
    (m_groupOwner ? m_groupOwner : this)->layoutActiveWebView();
    publishChrome();
  }

  void InAppBrowser::publishChrome()
  {
    auto* owner = m_groupOwner ? m_groupOwner : this;
    if (!owner->destroyed_ && owner->m_chrome) owner->m_chrome->publish();
  }

  void InAppBrowser::setChromeStyle(const flutter::EncodableMap& style)
  {
    using V = flutter::EncodableValue;
    auto readColor = [&](const char* key, COLORREF& color) {
      const auto item = style.find(V(key));
      if (item == style.end()) return;
      uint32_t argb = 0;
      if (auto value = std::get_if<int64_t>(&item->second)) argb = static_cast<uint32_t>(*value);
      else if (auto value = std::get_if<int32_t>(&item->second)) argb = static_cast<uint32_t>(*value);
      else return;
      color = RGB((argb >> 16) & 255, (argb >> 8) & 255, argb & 255);
    };
    readColor("backdropColor", m_backdropColor);
    readColor("contentColor", m_contentColor);
    readColor("borderColor", m_borderColor);
    auto colorStyle = style.find(V("colorStyle"));
    if (colorStyle != style.end()) {
      if (auto value = std::get_if<std::string>(&colorStyle->second))
        m_colorStyle = *value == "neutral" ? "neutral" : "blue";
    }
    auto font = style.find(V("font"));
    if (font != style.end()) {
      if (auto value = std::get_if<std::string>(&font->second)) m_font = *value;
    }
    auto scale = style.find(V("textScale"));
    if (scale != style.end()) {
      if (auto value = std::get_if<double>(&scale->second)) m_textScale = *value;
    }
    auto dark = style.find(V("dark"));
    if (dark != style.end()) {
      if (auto value = std::get_if<bool>(&dark->second)) {
        setChromeTheme(*value);
      }
    }
    publishChrome();
  }

  void InAppBrowser::detachTab(InAppBrowser* browser, bool closeOriginal)
  {
    if (!browser) return;
    if (m_closeAfterPresentation == browser) m_closeAfterPresentation = nullptr;
    const HWND z_order = (GetWindowLongPtrW(m_hWnd, GWL_EXSTYLE) & WS_EX_TOPMOST)
        ? HWND_TOPMOST : HWND_NOTOPMOST;
    if (browser == this && !m_mergedBrowsers.empty()) {
      // Promote another existing host; retain every WebView and its history.
      auto remaining = orderedTabs();
      const auto source = std::find(remaining.begin(), remaining.end(), this);
      const auto sourceIndex = static_cast<size_t>(source - remaining.begin());
      auto* selected = activeBrowser();
      remaining.erase(source);
      if (selected == this)
        selected = remaining[(std::min)(sourceIndex, remaining.size() - 1)];
      m_mergedBrowsers.clear();
      m_tabOrder.clear();
      m_activeBrowser = nullptr;
      auto* owner = remaining.front();
      owner->m_groupOwner = nullptr;
      owner->moveViewportTo(owner);
      RECT bounds{};
      GetWindowRect(m_hWnd, &bounds);
      SetWindowPos(owner->m_hWnd, z_order, bounds.left, bounds.top,
        bounds.right - bounds.left, bounds.bottom - bounds.top, SWP_NOACTIVATE);
      for (size_t i = 1; i < remaining.size(); ++i) {
        remaining[i]->m_groupOwner = nullptr;
        owner->adoptBrowser(remaining[i]);
      }
      owner->activateBrowser(selected);
      if (closeOriginal) {
        const auto alive = m_alive;
        const HWND closing = m_hWnd;
        owner->show([alive, closing](bool) {
          if (*alive) PostMessage(closing, WM_CLOSE, 0, 0);
        });
      } else {
        owner->show();
      }
    } else if (browser != this) {
      SetWindowPos(browser->m_hWnd, z_order, 0, 0, 0, 0,
        SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE);
      m_mergedBrowsers.erase(std::remove(m_mergedBrowsers.begin(), m_mergedBrowsers.end(), browser), m_mergedBrowsers.end());
      if (m_activeBrowser == browser) m_activeBrowser = nullptr;
      browser->m_groupOwner = nullptr;
      browser->moveViewportTo(browser);
      if (m_rootTabClosed && m_mergedBrowsers.empty()) close();
      else if (m_rootTabClosed && !m_activeBrowser) activateBrowser(orderedTabs().front());
      else activateBrowser(activeBrowser());
    }
    browser->layoutActiveWebView();
    browser->publishChrome();
  }

  void InAppBrowser::closeTab(InAppBrowser* browser)
  {
    if (!browser) return;
    if (m_chrome) m_chrome->dismissMenu();
    const auto& order = orderedTabs();
    if (order.size() <= 1) {
      close();
      return;
    }
    const auto position = std::find(order.begin(), order.end(), browser);
    if (position == order.end()) return;
    if (browser->channelDelegate) browser->channelDelegate->onAutomationTabRemoved();
    if (browser == activeBrowser() || browser == this) {
      const auto next = std::next(position);
      m_closeAfterPresentation = browser;
      activateBrowser(browser != activeBrowser() ? activeBrowser() :
        next == order.end() ? *std::prev(position) : *next);
      return;
    }
    PostMessage(browser->m_hWnd, WM_CLOSE, 0, 0);
  }

  void InAppBrowser::handleChromeAction(const flutter::EncodableMap& action)
  {
    using V = flutter::EncodableValue;
    auto nameIt = action.find(V("name"));
    if (nameIt == action.end()) return;
    const auto* name = std::get_if<std::string>(&nameIt->second);
    if (!name) return;
    if (*name == "tabLayout") {
      m_tabDropCenters.clear();
      const auto entry = action.find(V("centers"));
      if (entry == action.end()) return;
      const auto* positions = std::get_if<flutter::EncodableList>(&entry->second);
      if (!positions) return;
      for (const auto& value : *positions) {
        const auto* pair = std::get_if<flutter::EncodableList>(&value);
        if (!pair || pair->size() != 2) continue;
        const auto* id = std::get_if<int32_t>(&(*pair)[0]);
        const auto* center = std::get_if<double>(&(*pair)[1]);
        if (id && center && std::isfinite(*center)) m_tabDropCenters.emplace_back(*id, *center);
      }
      return;
    }
    if (*name == "menuOpened") {
      publishChrome();
      return;
    }
    if (*name != "openMenu" && m_chrome) m_chrome->dismissMenu();
    if (*name == "openMenu") {
      auto coordinate = [&](const char* key) -> double {
        const auto found = action.find(V(key));
        if (found == action.end()) return 0;
        if (const auto value = std::get_if<double>(&found->second)) return *value;
        if (const auto value = std::get_if<int32_t>(&found->second)) return *value;
        return 0;
      };
      showChromeMenu(coordinate("x"), coordinate("y"));
      return;
    }
    const auto findTab = [this](int32_t id) -> InAppBrowser* {
      if (id == m_tabId) return this;
      const auto found = std::find_if(m_mergedBrowsers.begin(), m_mergedBrowsers.end(),
        [id](const InAppBrowser* browser) { return browser->m_tabId == id; });
      return found == m_mergedBrowsers.end() ? nullptr : *found;
    };
    auto* tab = activeBrowser();
    auto tabIt = action.find(V("tab"));
    if (tabIt != action.end()) {
      if (auto id = std::get_if<int32_t>(&tabIt->second)) {
        tab = findTab(*id);
        if (!tab) return;
      }
    }
    if (*name == "prepareTabDrag") {
      if (tab->m_groupOwner) tab->ensureChrome(true);
    }
    else if (*name == "dragWindow") {
      const HWND window = GetAncestor(m_hWnd, GA_ROOT);
      POINT cursor{};
      if (!(GetAsyncKeyState(VK_LBUTTON) & 0x8000) ||
          !GetCursorPos(&cursor)) return;
      ReleaseCapture();
      PostMessage(window, WM_NCLBUTTONDOWN, HTCAPTION,
                  MAKELPARAM(cursor.x, cursor.y));
    }
    else if (*name == "reorderTab") {
      const auto targetIt = action.find(V("target"));
      if (targetIt == action.end()) return;
      const auto* targetId = std::get_if<int32_t>(&targetIt->second);
      auto* target = targetId ? findTab(*targetId) : nullptr;
      if (!target) return;
      orderedTabs();
      const auto from = std::find(m_tabOrder.begin(), m_tabOrder.end(), tab);
      const auto to = std::find(m_tabOrder.begin(), m_tabOrder.end(), target);
      if (from == m_tabOrder.end() || to == m_tabOrder.end() || from == to) return;
      const auto destination = to - m_tabOrder.begin();
      m_tabOrder.erase(from);
      m_tabOrder.insert(m_tabOrder.begin() + destination, tab);
      publishChrome();
    }
    else if (*name == "mergeWindows") {
      std::vector<InAppBrowser*> incoming;
      for (const auto& entry : g_browserWindows) {
        auto* other = entry.second;
        if (other && other != this && !other->m_groupOwner && !other->destroyed_ &&
            IsWindowVisible(other->m_hWnd) && !IsIconic(other->m_hWnd) &&
            (GetWindowLongPtrW(other->m_hWnd, GWL_STYLE) & WS_CHILD) == 0)
          incoming.push_back(other);
      }
      for (auto* other : incoming) adoptBrowser(other);
      publishChrome();
    }
    else if (*name == "selectTab") {
      if (tab != activeBrowser()) activateBrowser(tab);
    }
    else if (*name == "nextTab" || *name == "previousTab") {
      const auto& order = orderedTabs();
      if (order.size() < 2) return;
      const auto current = std::find(order.begin(), order.end(), activeBrowser());
      const auto step = *name == "nextTab" ? size_t{1} : order.size() - 1;
      activateBrowser(order[(current - order.begin() + step) % order.size()]);
    }
    else if (*name == "closeTab") closeTab(tab);
    else if (*name == "closeWindow") PostMessage(GetAncestor(m_hWnd, GA_ROOT), WM_CLOSE, 0, 0);
    else if (*name == "minimize") ShowWindow(GetAncestor(m_hWnd, GA_ROOT), SW_MINIMIZE);
    else if (*name == "maximize") {
      const HWND window = GetAncestor(m_hWnd, GA_ROOT);
      PostMessageW(window, WM_SYSCOMMAND, IsZoomed(window) ? SC_RESTORE : SC_MAXIMIZE, 0);
    }
    else if (*name == "toggleTopmost") {
      const bool pinned = (GetWindowLongPtrW(m_hWnd, GWL_EXSTYLE) & WS_EX_TOPMOST) != 0;
      SetWindowPos(m_hWnd, pinned ? HWND_NOTOPMOST : HWND_TOPMOST,
        0, 0, 0, 0, SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE);
    }
    else if (*name == "dragTab") {
      if (m_mergedBrowsers.empty() || m_inSizeMove || tab->m_inSizeMove ||
          tab->m_followPending ||
          !(GetAsyncKeyState(VK_LBUTTON) & 0x8000)) return;
      const HWND foreground = GetForegroundWindow();
      if (foreground != m_hWnd && foreground != m_parentWindow) return;
      GUITHREADINFO thread{sizeof(thread)};
      if (GetGUIThreadInfo(GetCurrentThreadId(), &thread) &&
          (thread.flags & GUI_INMOVESIZE)) return;
      detachTab(tab);
      const auto grip = [&action](const char* name, int fallback) {
        const auto entry = action.find(V(name));
        const auto* value = entry == action.end()
            ? nullptr : std::get_if<double>(&entry->second);
        return value ? static_cast<int>(std::lround(*value)) : fallback;
      };
      tab->showForDrag(POINT{grip("gripX", 84), grip("gripY", 11)});
    } else if (*name == "navigateAddress" || *name == "openHistoryVisit") {
      const auto entry = action.find(V("url"));
      const auto* url = entry == action.end()
          ? nullptr : std::get_if<std::string>(&entry->second);
      if (url && tab->channelDelegate)
        tab->channelDelegate->onAddressSubmitted(*url, *name == "openHistoryVisit");
    } else if (*name == "copyLink" || *name == "openExternal" || *name == "newWindow" || *name == "newTab" ||
               *name == "history" || *name == "downloads" || *name == "settings" ||
               (*name == "transfer" && dockTransferAvailable())) {
      if (tab->channelDelegate) tab->channelDelegate->onMenuItemClicked(
        *name == "copyLink" ? kCopyLinkMenuId :
        *name == "openExternal" ? kOpenExternalMenuId :
        *name == "newWindow" ? 9104 :
        *name == "newTab" ? 9105 :
        *name == "history" ? 9107 :
        *name == "downloads" ? 9108 :
        *name == "settings" ? 9109 :
        kDockMenuId);
    } else if (*name == "reload" && tab->m_learningAuthorizationError) {
      if (tab->channelDelegate) tab->channelDelegate->onMenuItemClicked(9106);
    } else if (*name == "reload" && !tab->webView && tab->m_creationParams) {
      tab->createWebView(*tab->m_creationParams);
      tab->publishChrome();
    } else if (tab->webView && tab->webView->webView) {
      if (*name == "back" && tab->m_canGoBack) tab->webView->webView->GoBack();
      if (*name == "forward" && tab->m_canGoForward) tab->webView->webView->GoForward();
      if (*name == "reload") {
        if (tab->m_error.empty() || tab->m_address.empty())
          tab->webView->webView->Reload();
        else
          tab->webView->webView->Navigate(tab->m_address.c_str());
      }
      if (*name == "stop") {
        tab->webView->webView->Stop();
        tab->m_loading = false;
        tab->publishChrome();
      }
    }
  }

  bool InAppBrowser::mergeInto(const std::string& targetId)
  {
    if (targetId == id || m_groupOwner || destroyed_) return false;
    for (const auto& entry : g_browserWindows) {
      auto* target = entry.second;
      if (target && target->id == targetId && !target->destroyed_) {
        target = target->m_groupOwner ? target->m_groupOwner : target;
        if (target == this || !IsWindow(target->m_hWnd)) return false;
        target->adoptBrowser(this);
        return m_groupOwner == target;
      }
    }
    return false;
  }

  void InAppBrowser::showChromeMenu(double x, double y)
  {
    if (!IsWindow(m_hWnd)) return;
    if (m_menuWnd) {
      closeChromeMenu();
      return;
    }
    closeChromeMenu();
    static const wchar_t* className = L"EcjtuBrowserChromePopup";
    static bool registered = false;
    if (!registered) {
      WNDCLASSW popupClass{};
      popupClass.lpfnWndProc = ChromeMenuProc;
      popupClass.hInstance = m_hInstance;
      popupClass.lpszClassName = className;
      popupClass.hCursor = LoadCursor(nullptr, IDC_ARROW);
      popupClass.style = CS_DROPSHADOW;
      registered = RegisterClassW(&popupClass) != 0 || GetLastError() == ERROR_CLASS_ALREADY_EXISTS;
    }
    if (!registered) return;
    const UINT dpi = (std::max)(96u, GetDpiForWindow(m_hWnd));
    const int width = MulDiv(210, dpi, 96);
    const int height = MulDiv(3 * 28 + 2, dpi, 96);
    POINT anchor{
      static_cast<LONG>(std::lround(x * dpi / 96.0)),
      static_cast<LONG>(std::lround(y * dpi / 96.0))};
    ClientToScreen(m_hWnd, &anchor);
    MONITORINFO monitor{sizeof(monitor)};
    GetMonitorInfoW(MonitorFromPoint(anchor, MONITOR_DEFAULTTONEAREST), &monitor);
    int left = (std::max)(static_cast<int>(monitor.rcWork.left),
      (std::min)(static_cast<int>(anchor.x) - width,
        static_cast<int>(monitor.rcWork.right) - width));
    int top = anchor.y;
    if (top + height > monitor.rcWork.bottom) top = anchor.y - height - MulDiv(32, dpi, 96);
    top = (std::max)(static_cast<int>(monitor.rcWork.top), top);
    m_menuHover = -1;
    m_menuWnd = CreateWindowExW(WS_EX_TOOLWINDOW | WS_EX_NOACTIVATE,
      className, L"", WS_POPUP, left, top, width, height,
      m_hWnd, nullptr, m_hInstance, this);
    if (!m_menuWnd) return;
    ShowWindow(m_menuWnd, SW_SHOWNOACTIVATE);
    SetWindowPos(m_menuWnd, HWND_TOP, 0, 0, 0, 0,
      SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE | SWP_SHOWWINDOW);
    SetCapture(m_menuWnd);
  }

  void InAppBrowser::closeChromeMenu()
  {
    const HWND popup = m_menuWnd;
    m_menuWnd = nullptr;
    m_menuHover = -1;
    if (popup && IsWindow(popup)) DestroyWindow(popup);
    if (GetCapture() == popup) ReleaseCapture();
  }

  LRESULT CALLBACK InAppBrowser::ChromeMenuProc(HWND window, UINT message,
    WPARAM wparam, LPARAM lparam) noexcept
  {
    auto* browser = reinterpret_cast<InAppBrowser*>(GetWindowLongPtrW(window, GWLP_USERDATA));
    if (message == WM_NCCREATE) {
      auto* create = reinterpret_cast<CREATESTRUCTW*>(lparam);
      browser = static_cast<InAppBrowser*>(create->lpCreateParams);
      SetWindowLongPtrW(window, GWLP_USERDATA, reinterpret_cast<LONG_PTR>(browser));
    }
    if (!browser) return DefWindowProcW(window, message, wparam, lparam);
    const UINT dpi = (std::max)(96u, GetDpiForWindow(window));
    const int padding = MulDiv(1, dpi, 96);
    const int itemHeight = MulDiv(28, dpi, 96);
    switch (message) {
    case WM_PAINT: {
      PAINTSTRUCT paint{};
      HDC dc = BeginPaint(window, &paint);
      RECT client{};
      GetClientRect(window, &client);
      HBRUSH surface = CreateSolidBrush(browser->m_dark ? RGB(19, 30, 50) : RGB(255, 255, 255));
      FillRect(dc, &client, surface);
      DeleteObject(surface);
      HPEN border = CreatePen(PS_SOLID, 1,
        browser->m_dark ? RGB(41, 56, 81) : RGB(228, 231, 236));
      HGDIOBJ oldPen = SelectObject(dc, border);
      HGDIOBJ oldBrush = SelectObject(dc, GetStockObject(HOLLOW_BRUSH));
      Rectangle(dc, 0, 0, client.right, client.bottom);
      SelectObject(dc, oldBrush);
      SelectObject(dc, oldPen);
      DeleteObject(border);
      static bool fontLoaded = false;
      if (!fontLoaded) {
        wchar_t executable[32768]{};
        GetModuleFileNameW(nullptr, executable, 32768);
        const auto font = std::filesystem::path(executable).parent_path() /
          L"data/flutter_assets/assets/fonts/SourceHanSansCN-Regular.otf";
        AddFontResourceExW(font.c_str(), FR_PRIVATE, nullptr);
        fontLoaded = true;
      }
      const wchar_t* family = browser->m_font == "Microsoft YaHei"
        ? L"Microsoft YaHei" : L"Source Han Sans CN";
      HFONT font = CreateFontW(-MulDiv(static_cast<int>(std::lround(13 * browser->m_textScale)), dpi, 96),
        0, 0, 0, FW_NORMAL, FALSE, FALSE, FALSE, DEFAULT_CHARSET,
        OUT_DEFAULT_PRECIS, CLIP_DEFAULT_PRECIS, CLEARTYPE_QUALITY,
        DEFAULT_PITCH, family);
      HGDIOBJ oldFont = SelectObject(dc, font);
      SetBkMode(dc, TRANSPARENT);
      const wchar_t* labels[] = {L"复制链接", L"在默认浏览器中打开", L"移回侧栏"};
      for (int index = 0; index < 3; ++index) {
        RECT item{padding, padding + index * itemHeight,
          client.right - padding, padding + (index + 1) * itemHeight};
        const bool hovered = browser->m_menuHover == index;
        if (hovered) {
          HBRUSH selected = CreateSolidBrush(browser->m_dark ? RGB(38, 74, 113) : RGB(40, 127, 208));
          FillRect(dc, &item, selected);
          DeleteObject(selected);
        }
        SetTextColor(dc, hovered ? RGB(255, 255, 255) :
          browser->m_dark ? RGB(232, 240, 252) : RGB(16, 24, 40));
        DrawTextW(dc, labels[index], -1, &item,
          DT_CENTER | DT_VCENTER | DT_SINGLELINE | DT_NOPREFIX);
      }
      SelectObject(dc, oldFont);
      DeleteObject(font);
      EndPaint(window, &paint);
      return 0;
    }
    case WM_MOUSEMOVE: {
      const int y = GET_Y_LPARAM(lparam);
      RECT client{};
      GetClientRect(window, &client);
      const int x = GET_X_LPARAM(lparam);
      const int hover = x >= padding && x < client.right - padding &&
        y >= padding && y < padding + 3 * itemHeight
        ? (y - padding) / itemHeight : -1;
      if (hover != browser->m_menuHover) {
        browser->m_menuHover = hover;
        InvalidateRect(window, nullptr, FALSE);
      }
      return 0;
    }
    case WM_LBUTTONUP: {
      RECT client{};
      GetClientRect(window, &client);
      const int x = GET_X_LPARAM(lparam);
      const int y = GET_Y_LPARAM(lparam);
      const int selected = x >= padding && x < client.right - padding &&
        y >= padding && y < padding + 3 * itemHeight
        ? (y - padding) / itemHeight : -1;
      browser->closeChromeMenu();
      if (selected >= 0 && selected < 3) {
        auto* active = browser->activeBrowser();
        if (active && active->channelDelegate) {
          const int ids[] = {kCopyLinkMenuId, kOpenExternalMenuId, kDockMenuId};
          active->channelDelegate->onMenuItemClicked(ids[selected]);
        }
      }
      return 0;
    }
    case WM_LBUTTONDOWN:
      return 0;
    case WM_RBUTTONUP:
      browser->closeChromeMenu();
      return 0;
    case WM_NCDESTROY:
      if (browser->m_menuWnd == window) browser->m_menuWnd = nullptr;
      break;
    }
    return DefWindowProcW(window, message, wparam, lparam);
  }

  void InAppBrowser::hide() const
  {
    ShowWindow(m_hWnd, SW_HIDE);
  }

  bool InAppBrowser::isHidden() const
  {
    return !IsWindowVisible(m_hWnd);
  }

  void InAppBrowser::setSettings(const std::shared_ptr<InAppBrowserSettings> newSettings, const flutter::EncodableMap& newSettingsMap)
  {
    if (webView) {
      webView->setSettings(std::make_shared<InAppWebViewSettings>(newSettingsMap), newSettingsMap);
    }

    if (fl_map_contains_not_null(newSettingsMap, "hidden") && settings->hidden != newSettings->hidden) {
      newSettings->hidden ? hide() : show();
    }

    if (fl_map_contains_not_null(newSettingsMap, "toolbarTopFixedTitle") && !string_equals(settings->toolbarTopFixedTitle, newSettings->toolbarTopFixedTitle) && !newSettings->toolbarTopFixedTitle.empty()) {
      SetWindowText(m_hWnd, utf8_to_wide(newSettings->toolbarTopFixedTitle).c_str());
    }

    if (fl_map_contains_not_null(newSettingsMap, "windowAlphaValue") && settings->windowAlphaValue != newSettings->windowAlphaValue) {
      SetLayeredWindowAttributes(m_hWnd, 0, (BYTE)(255 * newSettings->windowAlphaValue), LWA_ALPHA);
    }

    if (fl_map_contains_not_null(newSettingsMap, "windowFrame")) {
      const UINT dpi = GetDpiForWindow(m_hWnd);
      const UINT scaleDpi = dpi == 0 ? 96 : dpi;
      auto x = MulDiv((int)newSettings->windowFrame->x, static_cast<int>(scaleDpi), 96);
      auto y = MulDiv((int)newSettings->windowFrame->y, static_cast<int>(scaleDpi), 96);
      auto width = MulDiv((int)newSettings->windowFrame->width, static_cast<int>(scaleDpi), 96);
      auto height = MulDiv((int)newSettings->windowFrame->height, static_cast<int>(scaleDpi), 96);
      MoveWindow(m_hWnd, x, y, width, height, true);
    }

    settings = newSettings;
  }

  flutter::EncodableValue InAppBrowser::getSettings() const
  {
    if (!settings || !webView) {
      return make_fl_value();
    }

    auto encodableMap = settings->getRealSettings(this);
    encodableMap.merge(std::get<flutter::EncodableMap>(webView->getSettings()));
    return encodableMap;
  }

  void InAppBrowser::syncWindowTitle()
  {
    const auto& title = activeBrowser()->m_pageTitle;
    const wchar_t* next = title.empty() ? L"华交小助手 Pro 浏览器" : title.c_str();
    wchar_t current[1024]{};
    GetWindowTextW(m_hWnd, current, ARRAYSIZE(current));
    if (wcscmp(current, next) != 0) SetWindowTextW(m_hWnd, next);
  }

  void InAppBrowser::didChangeTitle(const std::optional<std::string>& title)
  {
    if (m_loading || !title || title->empty() || title->rfind("about:blank", 0) == 0 ||
        !settings->toolbarTopFixedTitle.empty()) return;
    auto next = utf8_to_wide(*title);
    if (next == m_pageTitle) return;
    m_pageTitle = std::move(next);
    (m_groupOwner ? m_groupOwner : this)->syncWindowTitle();
    publishChrome();
  }

  LRESULT CALLBACK InAppBrowser::WndProc(
    HWND window,
    UINT message,
    WPARAM wparam,
    LPARAM lparam
  ) noexcept
  {
    if (message == WM_NCCREATE) {
      auto window_struct = reinterpret_cast<CREATESTRUCT*>(lparam);
      SetWindowLongPtr(window, GWLP_USERDATA, reinterpret_cast<LONG_PTR>(window_struct->lpCreateParams));
    }
    else if (InAppBrowser* that = GetThisFromHandle(window)) {
      return that->MessageHandler(window, message, wparam, lparam);
    }

    return DefWindowProc(window, message, wparam, lparam);
  }

  LRESULT InAppBrowser::MessageHandler(
    HWND hwnd,
    UINT message,
    WPARAM wparam,
    LPARAM lparam
  ) noexcept
  {
    if (m_chrome && (message == WM_DPICHANGED ||
        message == WM_SETTINGCHANGE || message == WM_FONTCHANGE)) {
      m_chrome->handleTopLevel(hwnd, message, wparam, lparam);
    }
    switch (message) {
    case WM_TIMER:
      if (wparam == kInitialFrameTimer && *m_alive) {
        finishInitialFrame();
        return 0;
      }
      break;
    case WM_CAPTURECHANGED:
      return 0;
    case WM_CANCELMODE:
      if (GetCapture() == hwnd) ReleaseCapture();
      return 0;
    case WM_ENTERSIZEMOVE:
      closeChromeMenu();
      if (m_chrome) m_chrome->dismissMenu();
      m_inSizeMove = true;
      m_moved = false;
      return 0;
    case WM_NCCALCSIZE:
      if (wparam) {
        auto* params = reinterpret_cast<NCCALCSIZE_PARAMS*>(lparam);
        const bool zoomed = IsZoomed(hwnd) != FALSE;
        if (zoomed) {
          MONITORINFO monitor{sizeof(MONITORINFO)};
          if (GetMonitorInfo(MonitorFromWindow(hwnd, MONITOR_DEFAULTTONEAREST), &monitor)) {
            // A maximized thick frame extends beyond the work area. Those
            // invisible frame pixels must not clip the Flutter tab strip.
            params->rgrc[0] = monitor.rcWork;
          }
          return 0;
        }
        const LONG top = params->rgrc[0].top;
        DefWindowProc(hwnd, message, wparam, lparam);
        // Keep the system's nonclient resize frame on the other three sides.
        // Only the caption is replaced by Flutter; no client pixels are
        // reserved as invisible resize gutters inside the page.
        params->rgrc[0].top = top;
        return 0;
      }
      break;
    case WM_NCACTIVATE:
      return DefWindowProcW(hwnd, message, wparam, -1);
    case WM_NCHITTEST: {
      POINT point{static_cast<short>(LOWORD(lparam)), static_cast<short>(HIWORD(lparam))};
      ScreenToClient(hwnd, &point);
      RECT client{};
      GetClientRect(hwnd, &client);
      const auto hit = ecjtu::ResizeHitTest(hwnd, lparam);
      if (hit != HTCLIENT) return hit;
      if (point.y < scaleForWindow(hwnd, kCaptionHeight) &&
          point.x < client.right - scaleForWindow(hwnd, 43 * 4)) return HTCAPTION;
      return HTCLIENT;
    }
    case WM_PAINT: {
      PAINTSTRUCT paint{};
      HDC dc = BeginPaint(hwnd, &paint);
      RECT client{};
      GetClientRect(hwnd, &client);
      // WS_CLIPCHILDREN excludes the browser and Flutter surfaces from this
      // DC. The remaining client pixels still belong to the host, including
      // resize borders and areas exposed when child bounds change.
      FillRect(dc, &client, m_toolbarBrush);
      RECT caption{0, 0, client.right, scaleForWindow(hwnd, 32)};
      HBRUSH brush = CreateSolidBrush(m_backdropColor);
      FillRect(dc, &caption, brush);
      DeleteObject(brush);
      if ((GetWindowLongPtrW(hwnd, GWL_STYLE) & WS_CHILD) != 0) {
        HPEN pen = CreatePen(PS_SOLID, scaleForWindow(hwnd, 1), m_borderColor);
        auto oldBrush = SelectObject(dc, m_toolbarBrush);
        auto oldPen = SelectObject(dc, pen);
        RoundRect(dc, scaleForWindow(hwnd, 4), scaleForWindow(hwnd, 44),
          client.right - scaleForWindow(hwnd, 8), client.bottom - scaleForWindow(hwnd, 8),
          scaleForWindow(hwnd, 24), scaleForWindow(hwnd, 24));
        SelectObject(dc, oldBrush);
        SelectObject(dc, oldPen);
        DeleteObject(pen);
      }
      EndPaint(hwnd, &paint);
      return 0;
    }
    case WM_CLOSE:
      if (!*m_alive || destroyed_) return 0;
      *m_alive = false;
      closeChromeMenu();
      ShowWindow(hwnd, SW_HIDE);
      if (m_chrome) m_chrome->beginClose();
      {
        auto children = m_mergedBrowsers;
        m_mergedBrowsers.clear();
        m_tabOrder.clear();
        m_activeBrowser = nullptr;
        m_closeAfterPresentation = nullptr;
        for (auto* child : children) {
          child->m_groupOwner = nullptr;
          child->close();
        }
      }
      if (GetCapture() == hwnd) ReleaseCapture();
      // Let the hidden Flutter view finish processing its visibility change
      // before tearing down the engine.
      if (PostMessage(hwnd, kFinishClose, 0, 0)) return 0;
      m_chrome.reset();
      releaseWebView();
      DestroyWindow(hwnd);
      return 0;
    case kRetireTab:
      if (!*m_alive || !m_tabRetiring || static_cast<int32_t>(wparam) != m_tabId)
        return 0;
      if (m_rootTabClosed) {
        ShowWindow(m_viewport, SW_HIDE);
        releaseWebView();
      } else {
        close();
      }
      return 0;
    case kFinishClose:
      if (*m_alive || destroyed_) return 0;
      m_chrome.reset();
      releaseWebView();
      DestroyWindow(hwnd);
      return 0;
    case WM_APP + 95:
      // The method channel belongs to this tab, not necessarily its group owner.
      // Detach it before closing so the remaining tabs and their engines survive.
      if (m_groupOwner) m_groupOwner->detachTab(this);
      else if (!m_mergedBrowsers.empty()) detachTab(this);
      PostMessage(hwnd, WM_CLOSE, 0, 0);
      return 0;
    case WM_APP + 94:
      if (*m_alive && !m_actions.empty()) {
        const auto action = m_actions.front();
        m_actions.pop_front();
        handleChromeAction(action);
      }
      return 0;
    case WM_NCLBUTTONDOWN:
      if (m_inSizeMove || !(GetAsyncKeyState(VK_LBUTTON) & 0x8000)) return 0;
      break;
    case WM_SYSCOMMAND:
      if ((wparam & 0xfff0) == SC_MAXIMIZE || (wparam & 0xfff0) == SC_RESTORE) {
        closeChromeMenu();
        if (m_chrome) m_chrome->dismissMenu();
        return DefWindowProcW(hwnd, message, wparam, lparam);
      }
      if (wparam == (SC_MOVE | HTCAPTION) && m_followPending) {
        m_followPending = false;
        if (m_inSizeMove || GetForegroundWindow() != hwnd ||
            !(GetAsyncKeyState(VK_LBUTTON) & 0x8000)) return 0;
      }
      break;
    case WM_DESTROY: {
      if (GetCapture() == hwnd) ReleaseCapture();
      // might receive multiple WM_DESTROY messages.
      if (!destroyed_) {
        destroyed_ = true;
        *m_alive = false;
        auto completions = std::move(m_pendingShow);
        for (auto& completion : completions) completion(false);

        if (channelDelegate) {
          channelDelegate->onExit();
        }

        if (channelDelegate) {
          channelDelegate->UnregisterMethodCallHandler();
          if (webView && webView->channelDelegate) {
            webView->channelDelegate->UnregisterMethodCallHandler();
          }
        }
        m_chrome.reset();
        if (m_groupOwner) {
          // A merged child being destroyed must detach itself from its group
          // owner, otherwise the owner keeps painting / laying out a dangling
          // pointer (stale vertical line artifacts in the content area).
          // Do NOT run COM calls (activateBrowser/layout) synchronously here:
          // we are inside WM_DESTROY of a window being destroyed, and a
          // synchronous WebView2 call there can re-enter and deadlock/crash.
          auto* owner = m_groupOwner;
          m_groupOwner = nullptr;
          owner->m_mergedBrowsers.erase(
            std::remove(owner->m_mergedBrowsers.begin(),
                        owner->m_mergedBrowsers.end(), this),
            owner->m_mergedBrowsers.end());
          if (owner->m_activeBrowser == this) {
            owner->m_activeBrowser = nullptr;
          }
          if (owner->m_closeAfterPresentation == this) owner->m_closeAfterPresentation = nullptr;
          PostMessage(owner->m_hWnd, WM_APP + 92, 0, 0);
        } else {
          for (auto* browser : m_mergedBrowsers) {
            if (browser && IsWindow(browser->m_hWnd)) {
              browser->m_groupOwner = nullptr;
              PostMessage(browser->m_hWnd, WM_CLOSE, 0, 0);
            }
          }
          m_mergedBrowsers.clear();
        }
        g_browserWindows.erase(m_hWnd);
        releaseWebView();
        if (IsWindow(m_viewport)) DestroyWindow(m_viewport);
        m_viewport = nullptr;
      }
      return 0;
    }
    case WM_DPICHANGED: {
      auto newRectSize = reinterpret_cast<RECT*>(lparam);
      LONG newWidth = newRectSize->right - newRectSize->left;
      LONG newHeight = newRectSize->bottom - newRectSize->top;

      SetWindowPos(hwnd, nullptr, newRectSize->left, newRectSize->top, newWidth,
        newHeight, SWP_NOZORDER | SWP_NOACTIVATE);
      if (webView && webView->webViewController) {
        layoutActiveWebView();
      }
      return 0;
    }
    case WM_SIZE: {
      if (wparam == SIZE_MINIMIZED) {
        m_chromeNeedsRestore = true;
        return 0;
      }
      if (std::exchange(m_chromeNeedsRestore, false)) {
        m_activationPending = false;
        finishTabActivation();
      }
      RECT client{};
      GetClientRect(hwnd, &client);
      resizeWebView(activeBrowser(), client);
      const bool maximized = IsZoomed(GetAncestor(hwnd, GA_ROOT)) != FALSE;
      if (maximized != m_maximizedState) {
        m_maximizedState = maximized;
        if (m_chrome) m_chrome->syncWindowLayout();
        if (!m_positionNotificationPending)
          m_positionNotificationPending = PostMessage(hwnd, WM_APP + 96, 0, 0) != FALSE;
        publishChrome();
      } else if (m_chrome) {
        m_chrome->layout(m_chromeHeight);
      }
      InvalidateRect(hwnd, nullptr, FALSE);
      return 0;
    }
    case WM_WINDOWPOSCHANGED: {
      const bool pinned = (GetWindowLongPtrW(hwnd, GWL_EXSTYLE) & WS_EX_TOPMOST) != 0;
      if (pinned != m_topmostState) {
        m_topmostState = pinned;
        publishChrome();
      }
      break;
    }
    case WM_MOVE:
      if (!m_positionNotificationPending) {
        m_positionNotificationPending = PostMessage(hwnd, WM_APP + 96, 0, 0) != FALSE;
      }
      return 0;
    case WM_APP + 96:
      if (!m_positionNotificationPending) return 0;
      m_positionNotificationPending = false;
      if (IsIconic(hwnd)) return 0;
      if (m_inSizeMove) {
        const auto now = GetTickCount64();
        if (now - m_lastPositionNotificationTick < 16) return 0;
        m_lastPositionNotificationTick = now;
      }
      if (auto* active = activeBrowser();
          active->webView && active->webView->webViewController) {
        RECT client{};
        GetClientRect(hwnd, &client);
        resizeWebView(activeBrowser(), client);
        active->webView->webViewController->NotifyParentWindowPositionChanged();
      }
      return 0;
    case WM_MOVING: {
      m_moved = true;
      POINT cursor{};
      GetCursorPos(&cursor);
      const RECT target = dockTarget(m_parentWindow);
      if (dockAvailable() && !PtInRect(&target, cursor)) m_parentDockArmed = true;
      break;
    }
    case WM_EXITSIZEMOVE: {
      ecjtu::ResizeTiming::Flush();
      m_inSizeMove = false;
      m_positionNotificationPending = false;
      m_lastPositionNotificationTick = 0;
      if (auto* active = activeBrowser();
          active->webView && active->webView->webViewController) {
        active->webView->webViewController->NotifyParentWindowPositionChanged();
      }
      if (!m_moved) return 0;
      m_moved = false;
      RECT windowRect{};
      if (!GetWindowRect(hwnd, &windowRect)) return 0;
      POINT center{
        windowRect.left + (windowRect.right - windowRect.left) / 2,
        windowRect.top + scaleForWindow(hwnd, kCaptionHeight) / 2
      };
      POINT dropPoint = center;
      GetCursorPos(&dropPoint);
      for (HWND candidate = GetTopWindow(nullptr); candidate;
           candidate = GetWindow(candidate, GW_HWNDNEXT)) {
        const auto entry = g_browserWindows.find(candidate);
        if (entry == g_browserWindows.end()) continue;
        auto* target = entry->second;
        if (!target || target == this || target->m_groupOwner ||
            !IsWindowVisible(candidate) || IsIconic(candidate) ||
            (GetWindowLongPtrW(candidate, GWL_STYLE) & WS_CHILD)) continue;
        RECT targetRect{};
        POINT origin{};
        if (!GetClientRect(candidate, &targetRect) ||
            !ClientToScreen(candidate, &origin)) continue;
        targetRect.right -= scaleForWindow(candidate, 4 * 43);
        targetRect.bottom = scaleForWindow(candidate, kCaptionHeight);
        OffsetRect(&targetRect, origin.x, origin.y);
        if (PtInRect(&targetRect, dropPoint)) {
          // Defer the merge: running WebView2 COM re-parenting at the very
          // end of a modal drag loop can deadlock the UI thread.
          m_mergeDropPoint = dropPoint;
          PostMessage(hwnd, WM_APP + 93, reinterpret_cast<WPARAM>(candidate), 0);
          return 0;
        }
      }
      const RECT parentRect = dockTarget(m_parentWindow);
      if (dockAvailable() && m_parentDockArmed && m_parentWindow &&
          PtInRect(&parentRect, dropPoint)) {
        auto* active = activeBrowser();
        if (active->channelDelegate) active->channelDelegate->onMenuItemClicked(kDockMenuId);
      }
      return 0;
    }
    case WM_APP + 93: {
      // Deferred adopt-a-dragged-window request (WPARAM = target browser).
      const auto found = g_browserWindows.find(reinterpret_cast<HWND>(wparam));
      const auto point = m_mergeDropPoint;
      m_mergeDropPoint.reset();
      if (found != g_browserWindows.end() && IsWindow(hwnd) && point &&
          !found->second->m_groupOwner) {
        auto* target = found->second;
        target->adoptBrowser(this, target->tabInsertionIndex(*point));
        if (m_groupOwner == target) SetForegroundWindow(target->m_hWnd);
      }
      return 0;
    }
    case WM_GETMINMAXINFO: {
      auto info = reinterpret_cast<MINMAXINFO*>(lparam);
      ecjtu::ApplyMaximizedWorkArea(hwnd, info);
      info->ptMinTrackSize.x = scaleForWindow(hwnd, 280);
      info->ptMinTrackSize.y = scaleForWindow(hwnd, 360);
      return 0;
    }
    case WM_COMMAND: {
      if (!webView || !webView->webView) return 0;
      switch (LOWORD(wparam)) {
      case kBackButtonId:
        webView->webView->GoBack();
        return 0;
      case kForwardButtonId:
        webView->webView->GoForward();
        return 0;
      case kReloadButtonId:
        webView->webView->Reload();
        return 0;
      }
      break;
    }

    case WM_APP + 92:
      // Deferred re-layout after a merged child was destroyed: safe point
      // for the WebView2 COM calls that cannot run inside WM_DESTROY.
      if (m_rootTabClosed && !m_activeBrowser) {
        if (m_mergedBrowsers.empty()) close();
        else activateBrowser(orderedTabs().front());
        return 0;
      }
      layoutActiveWebView();
      publishChrome();
      InvalidateRect(hwnd, nullptr, FALSE);
      return 0;
    case WM_CTLCOLORSTATIC: {
      const HDC dc = reinterpret_cast<HDC>(wparam);
      SetBkColor(dc, RGB(247, 248, 250));
      SetTextColor(dc, RGB(18, 24, 33));
      return reinterpret_cast<LRESULT>(m_toolbarBrush);
    }
    case WM_ERASEBKGND:
      return 1;
    case WM_ACTIVATE: {
      if (LOWORD(wparam) == WA_INACTIVE && m_chrome) m_chrome->dismissMenu();
      break;
    }
    }

    return DefWindowProc(hwnd, message, wparam, lparam);
  }

  InAppBrowser* InAppBrowser::GetThisFromHandle(HWND const window) noexcept
  {
    return reinterpret_cast<InAppBrowser*>(
      GetWindowLongPtr(window, GWLP_USERDATA));
  }

  InAppBrowser::~InAppBrowser()
  {
    *m_alive = false;
    closeChromeMenu();
    debugLog("dealloc InAppBrowser");
    releaseWebView();
    m_chrome.reset();
    if (m_toolbarBrush) DeleteObject(m_toolbarBrush);
    SetWindowLongPtr(m_hWnd, GWLP_USERDATA, 0);
    plugin = nullptr;
  }

}

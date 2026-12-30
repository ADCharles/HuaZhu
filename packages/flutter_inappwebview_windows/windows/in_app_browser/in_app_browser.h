#ifndef FLUTTER_INAPPWEBVIEW_PLUGIN_IN_APP_BROWSER_H_
#define FLUTTER_INAPPWEBVIEW_PLUGIN_IN_APP_BROWSER_H_

#include <optional>
#include <string>
#include <vector>
#include <Windows.h>

#include "../flutter_inappwebview_windows_plugin.h"
#include "../in_app_webview/in_app_webview.h"
#include "../in_app_webview/in_app_webview_settings.h"
#include "../types/url_request.h"
#include "in_app_browser_channel_delegate.h"
#include "in_app_browser_settings.h"
#include "browser_chrome_host.h"
#include <deque>

namespace flutter_inappwebview_plugin
{
  class CustomPlatformView;

  struct InAppBrowserCreationParams
  {
    const std::string id;
    const std::optional<std::shared_ptr<URLRequest>> urlRequest;
    const std::optional<std::string> assetFilePath;
    const std::optional<std::string> data;
    const std::shared_ptr<InAppBrowserSettings> initialSettings;
    const std::shared_ptr<InAppWebViewSettings> initialWebViewSettings;
    const std::optional<std::vector<std::shared_ptr<UserScript>>> initialUserScripts;
    const std::optional<std::string> webViewEnvironmentId;
    const std::optional<int64_t> windowId;
    const flutter::EncodableMap chromeStyle;
  };

  class InAppBrowser {
  public:
    static inline const std::string METHOD_CHANNEL_NAME_PREFIX = "com.pichillilorenzo/flutter_inappbrowser_";
    static inline const wchar_t* CLASS_NAME = L"InAppBrowser";

    static LRESULT CALLBACK WndProc(HWND window,
      UINT message,
      WPARAM wparam,
      LPARAM lparam) noexcept;


    const FlutterInappwebviewWindowsPlugin* plugin;
    const std::string id;
    std::shared_ptr<InAppWebView> webView;
    std::unique_ptr<InAppBrowserChannelDelegate> channelDelegate;
    std::shared_ptr<InAppBrowserSettings> settings;

    InAppBrowser(const FlutterInappwebviewWindowsPlugin* plugin, const InAppBrowserCreationParams& params,
      std::shared_ptr<CustomPlatformView> sourceView = nullptr);
    ~InAppBrowser();

    void close() const;
    void show(std::function<void(bool)> completion = {}, bool activate = true);
    void activateForAutomation(bool foreground, std::function<void(bool)> ready);
    flutter::EncodableMap getAutomationWindow();
    void ensureChrome(bool prepareGrouped = false);
    void hide() const;
    bool isHidden() const;
    void setSettings(const std::shared_ptr<InAppBrowserSettings> newSettings, const flutter::EncodableMap& newSettingsMap);
    flutter::EncodableValue getSettings() const;

    void didChangeTitle(const std::optional<std::string>& title);
    void didChangeIcon() { publishChrome(); }
    void focusActiveBrowser()
    {
      activateBrowser(this);
    }
    void showForDrag(POINT grip, std::function<void(bool)> completion = {});
    void closeTransferredTab() {
      PostMessage(m_hWnd, WM_APP + 95, 0, 0);
    }
    void setChromeTheme(bool dark);
    static void setDockTarget(HWND view, const flutter::EncodableMap* bounds);
    void setChromeStyle(const flutter::EncodableMap& style);
    void showLearningAuthorizationError();
    bool mergeInto(const std::string& targetId);
    HWND getHWND() const
    {
      return m_hWnd;
    }

  private:
    const HINSTANCE m_hInstance;
    HWND m_hWnd;
    const int m_tabId;
    HWND m_parentWindow = nullptr;
    HBRUSH m_toolbarBrush = nullptr;
    COLORREF m_backdropColor = RGB(243, 243, 243);
    COLORREF m_contentColor = RGB(255, 255, 255);
    COLORREF m_borderColor = RGB(220, 220, 220);

    std::vector<InAppBrowser*> m_mergedBrowsers;
    std::vector<InAppBrowser*> m_tabOrder;
    std::vector<std::pair<int32_t, double>> m_tabDropCenters;
    std::optional<POINT> m_mergeDropPoint;
    InAppBrowser* m_groupOwner = nullptr;
    InAppBrowser* m_activeBrowser = nullptr;
    InAppBrowser* m_closeAfterPresentation = nullptr;
    bool m_rootTabClosed = false;
    bool m_tabRetiring = false;
    bool destroyed_ = false;
    bool m_dark = false;
    bool m_topmostState = false;

    double m_chromeHeight = 89;
    std::vector<uint8_t> m_displayedFavicon;
    bool m_maximizedState = false;
    std::string m_colorStyle = "blue";
    std::string m_font = "SourceHanSansCN";
    double m_textScale = 1;
    bool m_loading = true;
    HWND m_viewport = nullptr;
    bool m_waitingForInitialPage = false;
    bool m_initialFrameReady = false;
    bool m_preparingInitialFrame = false;
    bool m_opensStartPage = false;
    std::optional<UINT64> m_navigationId;
    bool m_creating = false;
    bool m_showRequested = false;
    bool m_activateOnShow = true;
    std::optional<POINT> m_openingDragGrip;
    HWND m_presentedViewport = nullptr;
    bool m_activationPending = false;
    bool m_chromeNeedsRestore = false;
    void finishTabActivation();
    std::shared_ptr<CustomPlatformView> m_sourceView;
    EventRegistrationToken m_historyToken{}, m_sourceToken{}, m_startToken{},
      m_completeToken{}, m_domToken{}, m_failedToken{}, m_keyToken{};
    std::string m_error;
    bool m_learningAuthorizationError = false;
    std::unique_ptr<InAppBrowserCreationParams> m_creationParams;
    void createWebView(const InAppBrowserCreationParams& params);
    void watchWebView();
    void releaseWebView();
    void presentIfReady();
    void followCursorUntilRelease();
    std::vector<std::function<void(bool)>> m_pendingShow;
    bool m_moved = false;
    bool m_parentDockArmed = true;
    std::unique_ptr<BrowserChromeHost> m_chrome;
    std::shared_ptr<bool> m_alive = std::make_shared<bool>(true);
    std::deque<flutter::EncodableMap> m_actions;
    flutter::EncodableMap chromeState();
    void publishChrome();
    void handleChromeAction(const flutter::EncodableMap& action);
    void showChromeMenu(double x, double y);
    void closeChromeMenu();
    static LRESULT CALLBACK ChromeMenuProc(HWND window, UINT message,
      WPARAM wparam, LPARAM lparam) noexcept;
    HWND m_menuWnd = nullptr;
    int m_menuHover = -1;
    void closeTab(InAppBrowser* browser);
    void detachTab(InAppBrowser* browser, bool closeOriginal = false);

    bool m_inSizeMove = false;
    bool m_followPending = false;
    bool m_positionNotificationPending = false;
    ULONGLONG m_lastPositionNotificationTick = 0;
    bool m_canGoBack = false;
    bool m_canGoForward = false;
    std::wstring m_address;
    std::wstring m_pageTitle;
    void syncWindowTitle();
    void refreshNavigationState();
    InAppBrowser* activeBrowser() noexcept;
    const std::vector<InAppBrowser*>& orderedTabs();
    size_t tabInsertionIndex(POINT screenPoint);
    void adoptBrowser(InAppBrowser* browser, std::optional<size_t> index = std::nullopt);
    void activateBrowser(InAppBrowser* browser, std::function<void(bool)> ready = {});
    void layoutActiveWebView();
    void resizeWebView(InAppBrowser* browser, RECT client);
    void stageInitialFrame();
    void finishInitialFrame();
    void moveViewportTo(InAppBrowser* owner);
    RECT webViewBounds(RECT client) const;
    void updateDockedRegion(RECT client);

    static InAppBrowser* GetThisFromHandle(HWND window) noexcept;
    LRESULT MessageHandler(HWND window,
      UINT message,
      WPARAM wparam,
      LPARAM lparam) noexcept;
  };
}
#endif //FLUTTER_INAPPWEBVIEW_PLUGIN_IN_APP_BROWSER_H_

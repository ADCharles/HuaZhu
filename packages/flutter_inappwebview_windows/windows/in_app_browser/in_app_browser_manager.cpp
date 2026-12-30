#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>
#include <windows.h>

#include "../in_app_webview/in_app_webview_settings.h"
#include "../in_app_webview/in_app_webview_manager.h"
#include "../types/url_request.h"
#include "../types/user_script.h"
#include "../utils/flutter.h"
#include "../utils/log.h"
#include "../utils/string.h"
#include "../utils/vector.h"
#include "in_app_browser_manager.h"
#include "browser_chrome_host.h"
#include "browser_menu.h"
#include "browser_profile.h"
#include "in_app_browser_settings.h"

namespace flutter_inappwebview_plugin
{
  namespace { flutter::EncodableMap chromeDefaults; }
  InAppBrowserManager::InAppBrowserManager(const FlutterInappwebviewWindowsPlugin* plugin)
    : plugin(plugin), ChannelDelegate(plugin->registrar->messenger(), InAppBrowserManager::METHOD_CHANNEL_NAME)
  {}

  void InAppBrowserManager::HandleMethodCall(const flutter::MethodCall<flutter::EncodableValue>& method_call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result)
  {
    auto* arguments = std::get_if<flutter::EncodableMap>(method_call.arguments());
    auto& methodName = method_call.method_name();

    if (methodName == "selectBrowserProfile") {
      SelectBrowserProfile(std::get_if<std::string>(method_call.arguments()));
      result->Success();
      return;
    }
    if (methodName == "browserSearchEngine") {
      result->Success(flutter::EncodableValue(BrowserSearchEngine()));
      return;
    }
    if (methodName == "browserHistory" || methodName == "browserDownloads" ||
        methodName == "browserSuggestions") {
      result->Success(flutter::EncodableValue(ReadBrowserProfile(methodName,
          arguments ? *arguments : flutter::EncodableMap{})));
      return;
    }
    if (methodName == "dismissToolbarMenu" && plugin->registrar->GetView()) {
      DismissBrowserMenu(plugin->registrar->GetView()->GetNativeWindow());
      result->Success();
      return;
    }
    if (methodName == "showToolbarMenu" && arguments && plugin->registrar->GetView()) {
      ShowBrowserToolbarMenu(plugin->registrar->GetView()->GetNativeWindow(),
          *arguments, std::move(result));
      return;
    }
    if (methodName == "popupBackdrop") {
      if (arguments && plugin->registrar->GetView()) {
        result->Success(BrowserChromeHost::captureBackdrop(
          plugin->registrar->GetView()->GetNativeWindow(), *arguments));
      } else {
        result->Success();
      }
      return;
    }
    if (methodName == "setChromeDefaults") {
      if (arguments) chromeDefaults = *arguments;
      result->Success();
      return;
    }
    if (methodName == "setDockTarget") {
      InAppBrowser::setDockTarget(plugin->registrar->GetView()->GetNativeWindow(), arguments);
      result->Success();
      return;
    }
    if (string_equals(methodName, "open")) {
      if (plugin && arguments && createInAppBrowser(arguments)) {
        result->Success(true);
      }
      else {
        result->Error("0", "Cannot create the InAppBrowser instance!");

      }
    }
    else if (string_equals(methodName, "openWithSystemBrowser")) {
      auto url = get_fl_map_value<std::string>(*arguments, "url");

      int status = static_cast<int>(reinterpret_cast<INT_PTR>(
        ShellExecute(nullptr, TEXT("open"), utf8_to_wide(url).c_str(),
          nullptr, nullptr, SW_SHOWNORMAL)));

      // Anything >32 indicates success.
      // https://learn.microsoft.com/en-us/windows/win32/api/shellapi/nf-shellapi-shellexecutea#return-value
      if (status <= 32) {
        std::cerr << "Failed to open " << url << ": ShellExecute error code " << status << std::endl;
      }
    }
    else {
      result->NotImplemented();
    }
  }

  bool InAppBrowserManager::createInAppBrowser(const flutter::EncodableMap* arguments)
  {
    auto id = get_fl_map_value<std::string>(*arguments, "id");
    auto urlRequestMap = get_optional_fl_map_value<flutter::EncodableMap>(*arguments, "urlRequest");
    auto assetFilePath = get_optional_fl_map_value<std::string>(*arguments, "assetFilePath");
    auto data = get_optional_fl_map_value<std::string>(*arguments, "data");
    auto initialUserScriptList = get_optional_fl_map_value<flutter::EncodableList>(*arguments, "initialUserScripts");
    auto webViewEnvironmentId = get_optional_fl_map_value<std::string>(*arguments, "webViewEnvironmentId");
    auto windowId = get_optional_fl_map_value<int64_t>(*arguments, "windowId");
    const auto retainId = get_optional_fl_map_value<std::string>(*arguments, "retainViewId");
    auto* views = plugin->inAppWebViewManager.get();
    auto original = views->webViews.end();
    std::shared_ptr<CustomPlatformView> source;
    if (retainId) {
      const auto retained = views->keepAliveWebViews.find(*retainId);
      if (retained != views->keepAliveWebViews.end()) {
        source = retained->second;
      } else {
        const auto sourceId = get_optional_fl_map_value<int64_t>(*arguments, "sourceViewId");
        if (sourceId) {
          original = views->webViews.find(*sourceId);
          if (original != views->webViews.end()) source = original->second;
        }
      }
      if (!source || !source->view || !source->ReserveBrowserTransfer()) return false;
    }

    std::optional<std::shared_ptr<URLRequest>> urlRequest = urlRequestMap.has_value() ? std::make_shared<URLRequest>(urlRequestMap.value()) : std::optional<std::shared_ptr<URLRequest>>{};

    auto settingsMap = get_fl_map_value<flutter::EncodableMap>(*arguments, "settings");
    auto initialSettings = std::make_unique<InAppBrowserSettings>(settingsMap);
    auto initialWebViewSettings = std::make_unique<InAppWebViewSettings>(settingsMap);
    std::optional<std::vector<std::shared_ptr<UserScript>>> initialUserScripts = initialUserScriptList.has_value() ?
      functional_map(initialUserScriptList.value(), [](const flutter::EncodableValue& map) { return std::make_shared<UserScript>(std::get<flutter::EncodableMap>(map)); }) :
      std::optional<std::vector<std::shared_ptr<UserScript>>>{};

    InAppBrowserCreationParams params = {
      id,
      urlRequest,
      assetFilePath,
      data,
      std::move(initialSettings),
      std::move(initialWebViewSettings),
      initialUserScripts,
      webViewEnvironmentId,
      windowId,
      chromeDefaults
    };

    auto inAppBrowser = std::make_unique<InAppBrowser>(plugin, params, source);
    if (!IsWindow(inAppBrowser->getHWND())) return false;
    inAppBrowser->channelDelegate->browser = inAppBrowser.get();
    if (source && original != views->webViews.end()) {
      views->keepAliveWebViews.emplace(*retainId, source);
      views->webViews.erase(original);
    }
    browsers.insert({ id, std::move(inAppBrowser) });
    return true;
  }

  InAppBrowserManager::~InAppBrowserManager()
  {
    debugLog("dealloc InAppBrowserManager");
    browsers.clear();
    plugin = nullptr;
  }
}

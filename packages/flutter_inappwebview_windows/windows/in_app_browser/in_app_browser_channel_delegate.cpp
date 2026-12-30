#include "../utils/log.h"
#include "../utils/string.h"
#include "../utils/flutter.h"
#include "../types/url_request.h"
#include "in_app_browser.h"
#include "in_app_browser_channel_delegate.h"

namespace flutter_inappwebview_plugin
{
  InAppBrowserChannelDelegate::InAppBrowserChannelDelegate(const std::string& id, flutter::BinaryMessenger* messenger)
    : ChannelDelegate(messenger, InAppBrowser::METHOD_CHANNEL_NAME_PREFIX + id)
  {}

  void InAppBrowserChannelDelegate::HandleMethodCall(const flutter::MethodCall<flutter::EncodableValue>& method_call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result)
  {
    auto& methodName = method_call.method_name();
    if (methodName == "showLearningAuthorizationError") {
      if (browser) browser->showLearningAuthorizationError();
      result->Success();
      return;
    }
    if (methodName == "closeTransferredTab") {
      if (browser) browser->closeTransferredTab();
      result->Success();
      return;
    }
    if (methodName == "mergeInto") {
      const auto* targetId = std::get_if<std::string>(method_call.arguments());
      result->Success(browser && targetId && browser->mergeInto(*targetId));
      return;
    }
    if (methodName == "prepareChrome") {
      if (browser) browser->ensureChrome();
      result->Success();
      return;
    }
    if (methodName == "activateForAutomation") {
      const auto* foreground = std::get_if<bool>(method_call.arguments());
      auto reply = std::shared_ptr<flutter::MethodResult<flutter::EncodableValue>>(std::move(result));
      if (browser) browser->activateForAutomation(foreground && *foreground,
        [reply](bool ready) { reply->Success(flutter::EncodableValue(ready)); });
      else reply->Success(flutter::EncodableValue(false));
      return;
    }
    if (methodName == "getAutomationWindow") {
      if (browser) result->Success(flutter::EncodableValue(browser->getAutomationWindow()));
      else result->Success();
      return;
    }
    if (browser && (methodName == "show" || methodName == "showWithoutActivation" ||
                    methodName == "hide" || methodName == "close")) {
      if (methodName == "show" || methodName == "showWithoutActivation") {
        auto reply = std::shared_ptr<flutter::MethodResult<flutter::EncodableValue>>(std::move(result));
        browser->show([reply](bool shown) {
          if (shown) reply->Success();
          else reply->Error("window_closed", "Browser window closed before its first frame");
        }, methodName == "show");
        return;
      }
      if (methodName == "hide") browser->hide();
      if (methodName == "close") browser->close();
      result->Success();
      return;
    }
    if (string_equals(methodName, "setChromeStyle")) {
      const auto* style = std::get_if<flutter::EncodableMap>(method_call.arguments());
      if (browser && style) browser->setChromeStyle(*style);
      result->Success();
      return;
    }
    if (string_equals(methodName, "setChromeTheme")) {
      const auto* dark = std::get_if<bool>(method_call.arguments());
      if (browser && dark) browser->setChromeTheme(*dark);
      result->Success();
      return;
    }
    if (string_equals(methodName, "getBounds")) {
      if (!browser || !IsWindow(browser->getHWND())) {
        result->Error("0", "Browser window is not available.");
        return;
      }
      UINT dpi = GetDpiForWindow(browser->getHWND());
      if (dpi == 0) dpi = 96;
      const double scale = dpi / 96.0;
      RECT rect{};
      if (!GetWindowRect(browser->getHWND(), &rect)) {
        result->Error("0", "GetWindowRect failed.");
        return;
      }
      flutter::EncodableMap bounds{
        {flutter::EncodableValue("x"), flutter::EncodableValue(rect.left / scale)},
        {flutter::EncodableValue("y"), flutter::EncodableValue(rect.top / scale)},
        {flutter::EncodableValue("width"), flutter::EncodableValue((rect.right - rect.left) / scale)},
        {flutter::EncodableValue("height"), flutter::EncodableValue((rect.bottom - rect.top) / scale)},
      };
      result->Success(flutter::EncodableValue(bounds));
      return;
    }
    if (string_equals(methodName, "showForDrag")) {
      const auto* args = std::get_if<flutter::EncodableMap>(method_call.arguments());
      if (!browser || !IsWindow(browser->getHWND()) || !args) {
        result->Error("0", "Browser window is not available.");
        return;
      }
      const auto coordinate = [args](const char* key, LONG fallback) {
        const auto entry = args->find(flutter::EncodableValue(key));
        if (entry == args->end()) return fallback;
        if (const auto* value = std::get_if<double>(&entry->second))
          return static_cast<LONG>(*value);
        return fallback;
      };
      auto reply = std::shared_ptr<flutter::MethodResult<flutter::EncodableValue>>(
        std::move(result));
      browser->showForDrag(POINT{coordinate("x", 84), coordinate("y", 11)},
        [reply](bool shown) {
          if (shown) reply->Success();
          else reply->Error("0", "Browser window could not be shown.");
        });
      return;
    }
    if (string_equals(methodName, "loadUrl")) {
      if (!browser) {
        result->Error("0", "Browser instance is not available.");
        return;
      }
      auto* arguments = std::get_if<flutter::EncodableMap>(method_call.arguments());
      if (arguments == nullptr) {
        result->Error("0", "Missing arguments.");
        return;
      }
      auto url = get_fl_map_value<std::string>(*arguments, "url");
      auto webView = browser->webView.get();
      if (!webView) {
        result->Error("0", "WebView is not available.");
        return;
      }
      flutter::EncodableMap urlRequestMap{
        {flutter::EncodableValue("url"), flutter::EncodableValue(url)},
      };
      webView->loadUrl(std::make_shared<URLRequest>(urlRequestMap));
      browser->show();
      browser->focusActiveBrowser();
      result->Success(true);
      return;
    }
    result->NotImplemented();
  }

  void InAppBrowserChannelDelegate::onBrowserCreated() const
  {
    if (!channel) {
      return;
    }
    channel->InvokeMethod("onBrowserCreated", nullptr);
  }

  void InAppBrowserChannelDelegate::onAddressSubmitted(const std::string& address, bool newTab) const
  {
    if (channel) {
      using V = flutter::EncodableValue;
      channel->InvokeMethod("onAddressSubmitted",
        std::make_unique<V>(flutter::EncodableMap{{V("address"), V(address)}, {V("newTab"), V(newTab)}}));
    }
  }

  void InAppBrowserChannelDelegate::onMenuItemClicked(int id) const
  {
    if (!channel) return;
    flutter::EncodableMap arguments;
    arguments[flutter::EncodableValue("id")] = flutter::EncodableValue(id);
    channel->InvokeMethod("onMenuItemClicked",
      std::make_unique<flutter::EncodableValue>(arguments));
  }

  void InAppBrowserChannelDelegate::onAutomationTabRemoved() const
  {
    if (channel) channel->InvokeMethod("onAutomationTabRemoved", nullptr);
  }

  void InAppBrowserChannelDelegate::onExit() const
  {
    if (!channel) {
      return;
    }
    channel->InvokeMethod("onExit", nullptr);
  }

  InAppBrowserChannelDelegate::~InAppBrowserChannelDelegate()
  {
    debugLog("dealloc InAppBrowserChannelDelegate");
  }
}

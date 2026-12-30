#pragma once
#include <flutter/encodable_value.h>
#include <WebView2.h>
#include <string>
namespace flutter_inappwebview_plugin {
void SelectBrowserProfile(const std::string* folder);
std::string BrowserSearchEngine();
bool BrowserAutoSignIn(ICoreWebView2* browser);
void ApplyBrowserPasswordPreference(ICoreWebView2* browser);
void ApplyBrowserLanguage(ICoreWebView2* browser, ICoreWebView2WebResourceRequest* request);
bool HandleBrowserLibraryMessage(ICoreWebView2* browser, ICoreWebView2WebMessageReceivedEventArgs* args);
flutter::EncodableList ReadBrowserProfile(const std::string& method,
    const flutter::EncodableMap& args, ICoreWebView2* browser = nullptr);
}

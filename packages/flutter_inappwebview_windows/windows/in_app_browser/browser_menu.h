#pragma once

#include <windows.h>
#include <flutter/encodable_value.h>
#include <flutter/method_result.h>
#include <WebView2.h>
#include <memory>
#include <string>

namespace flutter_inappwebview_plugin {
class InAppWebView;
void RegisterBrowserMenu(InAppWebView* browser);
void UnregisterBrowserMenu(InAppWebView* browser);
void DismissBrowserMenu(HWND view);
void OpenBrowserImageDrop(InAppWebView* browser, const std::string& url);
void ShowWebViewContextMenu(InAppWebView* browser, ICoreWebView2ContextMenuRequestedEventArgs* args);
void ShowBrowserToolbarMenu(HWND view, const flutter::EncodableMap& arguments,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);
}

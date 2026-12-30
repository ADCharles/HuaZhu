#pragma once

#include <windows.h>

namespace flutter_inappwebview_plugin {
class InAppWebView;
void InspectBrowserElement(InAppWebView* browser, int x, int y);
void CloseBrowserInspector(InAppWebView* browser);
RECT LayoutBrowserInspector(InAppWebView* browser, const RECT& viewport);
}

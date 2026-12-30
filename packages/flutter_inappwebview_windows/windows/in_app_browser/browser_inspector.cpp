#include "browser_inspector.h"

#include <commctrl.h>
#include <algorithm>
#include <filesystem>
#include <fstream>
#include <nlohmann/json.hpp>
#include <unordered_map>
#include <vector>
#include <wrl.h>

#include "../in_app_webview/in_app_webview.h"
#include "../utils/strconv.h"

namespace flutter_inappwebview_plugin {
namespace {
using Json = nlohmann::json;
using Microsoft::WRL::Callback;
constexpr wchar_t kOrigin[] = L"https://inspect.ecjtu.invalid/";
constexpr wchar_t kFrontend[] =
    L"https://inspect.ecjtu.invalid/anywhere_app.html?ws=ecjtu-inspector&panel=elements&can_dock=true";
constexpr UINT kInspectorClose = WM_APP + 1;
constexpr UINT kInspectorDock = WM_APP + 2;
constexpr char kSocketBridge[] = R"JS(
(() => {
  if (location.href !== 'https://inspect.ecjtu.invalid/anywhere_app.html?ws=ecjtu-inspector&panel=elements&can_dock=true') return;
  const bridge = window.chrome.webview;
  let host;
  Object.defineProperty(window, 'InspectorFrontendHost', {
    configurable: true,
    get: () => host,
    set: value => {
      host = value;
      const close = () => bridge.postMessage({inspector: 'close'});
      const dock = (docked, done) => {
        const side = ['right', 'left', 'bottom'].find(side => document.body.classList.contains(side));
        bridge.postMessage({inspector: side ?? 'bottom'});
        done?.();
      };
      Object.defineProperties(host, {
        closeWindow: {get: () => close, set() {}},
        setIsDocked: {get: () => dock, set() {}},
        reattach: {get: () => done => done?.(), set() {}},
      });
      const scheme = matchMedia('(prefers-color-scheme: dark)');
      const reportTheme = () => {
        const root = document.documentElement;
        const dark = root.classList.contains('theme-with-dark-background');
        bridge.postMessage({inspector: 'theme', dark});
      };
      document.addEventListener('DOMContentLoaded', () => {
        new MutationObserver(reportTheme).observe(document.documentElement, {
          attributes: true, attributeFilter: ['class'],
        });
        scheme.addEventListener('change', () => requestAnimationFrame(reportTheme));
        reportTheme();
      }, {once: true});
    },
  });
  window.WebSocket = class extends EventTarget {
    readyState = 0;
    constructor(address) {
      super();
      if (address !== 'ws://ecjtu-inspector') throw new DOMException('Invalid endpoint', 'SecurityError');
      this.receive = ({data}) => {
        if (this.readyState === 1) this.onmessage?.({data: JSON.stringify(data)});
      };
      bridge.addEventListener('message', this.receive);
      setTimeout(() => {
        if (this.readyState !== 0) return;
        this.readyState = 1;
        this.onopen?.();
      }, 0);
    }
    send(message) { if (this.readyState === 1) bridge.postMessage(JSON.parse(message)); }
    close() {
      if (this.readyState === 3) return;
      this.readyState = 3;
      bridge.removeEventListener('message', this.receive);
      this.onclose?.({code: 1000, reason: ''});
    }
  };
  Object.assign(window.WebSocket, {CONNECTING: 0, OPEN: 1, CLOSING: 2, CLOSED: 3});
})();
)JS";

struct Inspector {
  InAppWebView* browser{};
  HWND host{};
  enum class Dock { bottom, right, left } dock = Dock::bottom;
  bool dark{};
  bool ready{};
  bool dragging{};
  double sideRatio = .4;
  double bottomRatio = .4;
  int x{}, y{};
  bool overlayReady{};
  unsigned selectionRevision{};
  Json selectedNode;
  wil::com_ptr<ICoreWebView2> frontend;
  wil::com_ptr<ICoreWebView2Controller> controller;
  std::vector<std::pair<wil::com_ptr<ICoreWebView2DevToolsProtocolEventReceiver>,
      EventRegistrationToken>> events;
};
thread_local std::unordered_map<InAppWebView*, std::shared_ptr<Inspector>> inspectors;

std::filesystem::path Assets() {
  wchar_t executable[32768]{};
  if (!GetModuleFileNameW(nullptr, executable, ARRAYSIZE(executable))) return {};
  return std::filesystem::path(executable).parent_path() / L"data/browser-devtools";
}

void Emit(Inspector& panel, const Json& message) {
  if (panel.frontend) panel.frontend->PostWebMessageAsJson(
      utf8_to_wide(message.dump(-1, ' ', false, Json::error_handler_t::replace)).c_str());
}

void RevealSelection(Inspector& panel) {
  if (!panel.overlayReady || panel.selectedNode.is_null()) return;
  Emit(panel, {{"method", "Overlay.inspectNodeRequested"},
      {"params", {{"backendNodeId", std::move(panel.selectedNode)}}}});
  panel.selectedNode = nullptr;
}

void SelectElement(const std::shared_ptr<Inspector>& panel) {
  const auto revision = ++panel->selectionRevision;
  panel->selectedNode = nullptr;
  panel->browser->callDevToolsProtocolMethod("DOM.getNodeForLocation",
      Json{{"x", panel->x}, {"y", panel->y}, {"includeUserAgentShadowDOM", true}}.dump(),
      [weak = std::weak_ptr(panel), revision](HRESULT hr, const std::optional<std::string>& text) {
        const auto active = weak.lock();
        if (!active || active->selectionRevision != revision || FAILED(hr) || !text) return;
        const auto node = Json::parse(*text, nullptr, false);
        if (!node.is_object() || !node.contains("backendNodeId")) return;
        active->selectedNode = node["backendNodeId"];
        RevealSelection(*active);
      });
}

void Resize(Inspector& panel) {
  HWND parent{};
  RECT viewport{};
  if (SUCCEEDED(panel.browser->webViewController->get_ParentWindow(&parent)) &&
      parent && GetClientRect(parent, &viewport)) {
    panel.browser->webViewController->put_Bounds(LayoutBrowserInspector(panel.browser, viewport));
  }
}

bool IsHorizontal(const Inspector& panel) { return panel.dock == Inspector::Dock::bottom; }

LRESULT CALLBACK InspectorHost(HWND window, UINT message, WPARAM wp, LPARAM lp,
    UINT_PTR, DWORD_PTR reference) {
  auto* panel = reinterpret_cast<Inspector*>(reference);
  if (message == kInspectorClose) {
    CloseBrowserInspector(panel->browser);
    return 0;
  }
  if (message == kInspectorDock) {
    panel->dock = static_cast<Inspector::Dock>(wp);
    Resize(*panel);
    return 0;
  }
  if (message == WM_SETCURSOR && LOWORD(lp) == HTCLIENT) {
    SetCursor(LoadCursorW(nullptr, IsHorizontal(*panel) ? IDC_SIZENS : IDC_SIZEWE));
    return TRUE;
  }
  if (message == WM_LBUTTONDOWN) {
    panel->dragging = true;
    SetCapture(window);
    return 0;
  }
  if (message == WM_CAPTURECHANGED || message == WM_LBUTTONUP) {
    panel->dragging = false;
    if (GetCapture() == window) ReleaseCapture();
    return 0;
  }
  if (message == WM_MOUSEMOVE && panel->dragging) {
    const auto parent = GetParent(window);
    RECT viewport{};
    POINT pointer{};
    if (GetClientRect(parent, &viewport) && GetCursorPos(&pointer) && ScreenToClient(parent, &pointer)) {
      const bool horizontal = IsHorizontal(*panel);
      const auto total = horizontal ? viewport.bottom : viewport.right;
      if (total > 0) {
        const auto size = horizontal ? total - pointer.y :
            panel->dock == Inspector::Dock::right ? total - pointer.x : pointer.x;
        (horizontal ? panel->bottomRatio : panel->sideRatio) =
            std::clamp(static_cast<double>(size) / total, .18, .80);
        Resize(*panel);
      }
    }
    return 0;
  }
  if (message == WM_ERASEBKGND) return 1;
  if (message == WM_PAINT) {
    PAINTSTRUCT paint{};
    const auto dc = BeginPaint(window, &paint);
    SetDCBrushColor(dc, panel->dark ? RGB(41, 42, 45) : RGB(246, 248, 252));
    FillRect(dc, &paint.rcPaint, static_cast<HBRUSH>(GetStockObject(DC_BRUSH)));
    EndPaint(window, &paint);
    return 0;
  }
  return DefSubclassProc(window, message, wp, lp);
}

void Connect(const std::shared_ptr<Inspector>& panel) {
  auto weak = std::weak_ptr(panel);
  auto* view = panel->frontend.get();
  if (auto mapping = panel->frontend.try_query<ICoreWebView2_3>()) {
    mapping->SetVirtualHostNameToFolderMapping(L"inspect.ecjtu.invalid", Assets().c_str(),
        COREWEBVIEW2_HOST_RESOURCE_ACCESS_KIND_DENY);
  }
  view->add_NavigationStarting(Callback<ICoreWebView2NavigationStartingEventHandler>(
      [](ICoreWebView2*, ICoreWebView2NavigationStartingEventArgs* args) -> HRESULT {
        wil::unique_cotaskmem_string url;
        if (SUCCEEDED(args->get_Uri(&url)) && url && wcscmp(url.get(), kFrontend) != 0) {
          args->put_Cancel(TRUE);
        }
        return S_OK;
      }).Get(), nullptr);
  view->add_NewWindowRequested(Callback<ICoreWebView2NewWindowRequestedEventHandler>(
      [](ICoreWebView2*, ICoreWebView2NewWindowRequestedEventArgs* args) -> HRESULT {
        args->put_Handled(TRUE);
        return S_OK;
      }).Get(), nullptr);
  view->AddWebResourceRequestedFilter(L"*", COREWEBVIEW2_WEB_RESOURCE_CONTEXT_ALL);
  view->add_WebResourceRequested(Callback<ICoreWebView2WebResourceRequestedEventHandler>(
      [weak](ICoreWebView2*, ICoreWebView2WebResourceRequestedEventArgs* args) -> HRESULT {
        const auto active = weak.lock();
        if (!active) return S_OK;
        wil::com_ptr<ICoreWebView2WebResourceRequest> request;
        wil::unique_cotaskmem_string url;
        if (SUCCEEDED(args->get_Request(&request)) && request &&
            SUCCEEDED(request->get_Uri(&url)) && url &&
            std::wstring_view(url.get()).rfind(kOrigin, 0) == 0) return S_OK;
        wil::com_ptr<ICoreWebView2WebResourceResponse> blocked;
        if (SUCCEEDED(active->browser->webViewEnv->CreateWebResourceResponse(
            nullptr, 403, L"Forbidden", L"", &blocked))) args->put_Response(blocked.get());
        return S_OK;
      }).Get(), nullptr);

  std::ifstream input(Assets() / L"devtools-events.json");
  const auto events = Json::parse(input, nullptr, false);
  if (events.is_array()) for (const auto& item : events) {
    const auto name = item.get<std::string>();
    wil::com_ptr<ICoreWebView2DevToolsProtocolEventReceiver> receiver;
    EventRegistrationToken token{};
    if (FAILED(panel->browser->webView->GetDevToolsProtocolEventReceiver(
        utf8_to_wide(name).c_str(), &receiver)) || !receiver) continue;
    if (SUCCEEDED(receiver->add_DevToolsProtocolEventReceived(
        Callback<ICoreWebView2DevToolsProtocolEventReceivedEventHandler>(
            [weak, name](ICoreWebView2*, ICoreWebView2DevToolsProtocolEventReceivedEventArgs* args) -> HRESULT {
              const auto active = weak.lock();
              wil::unique_cotaskmem_string raw;
              if (!active || FAILED(args->get_ParameterObjectAsJson(&raw)) || !raw) return S_OK;
              auto parameters = Json::parse(wide_to_utf8(raw.get()), nullptr, false);
              if (parameters.is_discarded()) return S_OK;
              Json event{{"method", name}, {"params", std::move(parameters)}};
              if (auto sessionArgs = wil::com_ptr<ICoreWebView2DevToolsProtocolEventReceivedEventArgs>(args)
                  .try_query<ICoreWebView2DevToolsProtocolEventReceivedEventArgs2>()) {
                wil::unique_cotaskmem_string id;
                if (SUCCEEDED(sessionArgs->get_SessionId(&id)) && id && *id.get()) {
                  event["sessionId"] = wide_to_utf8(id.get());
                }
              }
              Emit(*active, event);
              return S_OK;
            }).Get(), &token))) {
      panel->events.emplace_back(receiver, token);
    }
  }
  view->add_WebMessageReceived(Callback<ICoreWebView2WebMessageReceivedEventHandler>(
      [weak](ICoreWebView2*, ICoreWebView2WebMessageReceivedEventArgs* args) -> HRESULT {
        const auto active = weak.lock();
        wil::unique_cotaskmem_string source, raw;
        if (!active || FAILED(args->get_Source(&source)) || !source ||
            wcscmp(source.get(), kFrontend) != 0 ||
            FAILED(args->get_WebMessageAsJson(&raw)) || !raw) return S_OK;
        const auto message = Json::parse(wide_to_utf8(raw.get()), nullptr, false);
        if (!message.is_object()) return S_OK;
        if (message.contains("inspector") && message["inspector"].is_string()) {
          const auto action = message["inspector"].get<std::string>();
          if (action == "close") PostMessageW(active->host, kInspectorClose, 0, 0);
          else if (action == "theme") {
            active->dark = message.contains("dark") && message["dark"] == true;
            InvalidateRect(active->host, nullptr, FALSE);
          }
          else {
            const auto side = action == "left" ? Inspector::Dock::left :
                action == "right" ? Inspector::Dock::right : Inspector::Dock::bottom;
            PostMessageW(active->host, kInspectorDock, static_cast<WPARAM>(side), 0);
          }
          return S_OK;
        }
        if (!message.contains("method") || !message["method"].is_string() ||
            !message.contains("id") || !message["id"].is_number_integer()) return S_OK;
        const auto method = message["method"].get<std::string>();
        const auto id = message["id"];
        std::optional<std::string> session;
        if (message.contains("sessionId") && message["sessionId"].is_string()) {
          session = message["sessionId"].get<std::string>();
        }
        if (method == "Page.bringToFront" || method == "Browser.close" ||
            method == "Target.createTarget" || method == "Target.closeTarget" ||
            method == "Target.activateTarget" || method == "Browser.setWindowBounds") {
          Emit(*active, {{"id", id}, {"result", Json::object()}});
          return S_OK;
        }
        const auto parameters = (method == "Overlay.setShowViewportSizeOnResize"
            ? Json{{"show", false}}
            : message.contains("params") && message["params"].is_object()
            ? message["params"] : Json::object()).dump();
        active->browser->callDevToolsProtocolMethod(method, parameters,
            [weak, id, session, method](HRESULT hr, const std::optional<std::string>& response) {
              const auto active = weak.lock();
              if (!active) return;
              Json reply{{"id", id}};
              if (session) reply["sessionId"] = *session;
              const auto result = response ? Json::parse(*response, nullptr, false) : Json();
              if (SUCCEEDED(hr) && !result.is_discarded()) {
                reply["result"] = result.is_null() ? Json::object() : result;
              } else {
                reply["error"] = {{"code", -32000}, {"message", "Unavailable for this page"}};
              }
              Emit(*active, reply);
              if (!session && method == "Overlay.enable" && SUCCEEDED(hr)) {
                active->overlayReady = true;
                RevealSelection(*active);
              }
            }, session);
        return S_OK;
      }).Get(), nullptr);
  view->AddScriptToExecuteOnDocumentCreated(utf8_to_wide(kSocketBridge).c_str(),
      Callback<ICoreWebView2AddScriptToExecuteOnDocumentCreatedCompletedHandler>(
          [weak](HRESULT hr, LPCWSTR) -> HRESULT {
            if (const auto active = weak.lock(); active && SUCCEEDED(hr)) {
              active->frontend->Navigate(kFrontend);
            }
            return S_OK;
          }).Get());
}
}

RECT LayoutBrowserInspector(InAppWebView* browser, const RECT& viewport) {
  const auto at = inspectors.find(browser);
  if (at == inspectors.end()) return viewport;
  auto& panel = *at->second;
  HWND parent{};
  if (FAILED(browser->webViewController->get_ParentWindow(&parent)) || !parent) return viewport;
  if (GetParent(panel.host) != parent) {
    SetParent(panel.host, parent);
    if (GetParent(panel.host) != parent) return viewport;
    if (panel.controller) panel.controller->NotifyParentWindowPositionChanged();
  }
  if (!panel.ready) return viewport;
  RECT page = viewport, tools = viewport;
  const auto side = static_cast<LONG>((viewport.right - viewport.left) * panel.sideRatio);
  const auto bottom = static_cast<LONG>((viewport.bottom - viewport.top) * panel.bottomRatio);
  if (panel.dock == Inspector::Dock::right)
    page.right = tools.left = viewport.right - side;
  else if (panel.dock == Inspector::Dock::left)
    page.left = tools.right = viewport.left + side;
  else page.bottom = tools.top = viewport.bottom - bottom;
  const auto width = tools.right - tools.left;
  const auto height = tools.bottom - tools.top;
  SetWindowPos(panel.host, HWND_TOP, tools.left, tools.top, width, height, SWP_NOACTIVATE | SWP_SHOWWINDOW);
  const LONG divider = MulDiv(5, GetDpiForWindow(panel.host), 96);
  RECT content{0, 0, width, height};
  if (panel.dock == Inspector::Dock::right) content.left = (std::min)(width, divider);
  else if (panel.dock == Inspector::Dock::left) content.right = (std::max)(0L, width - divider);
  else content.top = (std::min)(height, divider);
  RECT previous{};
  if (FAILED(panel.controller->get_Bounds(&previous)) || !EqualRect(&previous, &content)) {
    panel.controller->put_Bounds(content);
  }
  InvalidateRect(panel.host, nullptr, TRUE);
  BOOL visible = FALSE;
  if (SUCCEEDED(panel.controller->get_IsVisible(&visible)) && !visible) {
    panel.controller->put_IsVisible(TRUE);
  }
  return page;
}

void CloseBrowserInspector(InAppWebView* browser) {
  auto removed = inspectors.extract(browser);
  if (removed.empty()) return;
  auto panel = std::move(removed.mapped());
  for (const auto& [receiver, token] : panel->events) {
    receiver->remove_DevToolsProtocolEventReceived(token);
  }
  browser->callDevToolsProtocolMethod("Overlay.setShowViewportSizeOnResize",
      R"({"show":false})", nullptr);
  browser->callDevToolsProtocolMethod("Overlay.setInspectMode",
      R"({"mode":"none"})", nullptr);
  browser->callDevToolsProtocolMethod("Overlay.hideHighlight", "{}", nullptr);
  ShowWindow(panel->host, SW_HIDE);
  Resize(*panel);
  if (panel->controller) panel->controller->Close();
  DestroyWindow(panel->host);
}

void InspectBrowserElement(InAppWebView* browser, int x, int y) {
  if (auto at = inspectors.find(browser); at != inspectors.end()) {
    at->second->x = x;
    at->second->y = y;
    SelectElement(at->second);
    return;
  }
  HWND parent{};
  if (FAILED(browser->webViewController->get_ParentWindow(&parent)) || !parent) return;
  auto panel = std::make_shared<Inspector>();
  panel->browser = browser;
  panel->x = x;
  panel->y = y;
  panel->host = CreateWindowExW(0, L"Static", nullptr,
      WS_CHILD | WS_CLIPCHILDREN | WS_CLIPSIBLINGS, 0, 0, 0, 0,
      parent, nullptr, GetModuleHandleW(nullptr), nullptr);
  if (!panel->host) return;
  SetWindowSubclass(panel->host, InspectorHost, 1, reinterpret_cast<DWORD_PTR>(panel.get()));
  inspectors.emplace(browser, panel);
  SelectElement(panel);
  const auto hr = browser->webViewEnv->CreateCoreWebView2Controller(panel->host,
      Callback<ICoreWebView2CreateCoreWebView2ControllerCompletedHandler>(
          [weak = std::weak_ptr(panel)](HRESULT hr, ICoreWebView2Controller* controller) -> HRESULT {
            const auto active = weak.lock();
            if (!active) {
              if (controller) controller->Close();
              return S_OK;
            }
            if (FAILED(hr) || !controller ||
                FAILED(controller->get_CoreWebView2(&active->frontend))) {
              CloseBrowserInspector(active->browser);
              return S_OK;
            }
            active->controller = controller;
            active->frontend->add_NavigationCompleted(
                Callback<ICoreWebView2NavigationCompletedEventHandler>(
                    [weak](ICoreWebView2* sender, ICoreWebView2NavigationCompletedEventArgs* args) -> HRESULT {
                      BOOL success = FALSE;
                      wil::unique_cotaskmem_string url;
                      if (const auto ready = weak.lock(); ready &&
                          SUCCEEDED(args->get_IsSuccess(&success)) && success &&
                          SUCCEEDED(sender->get_Source(&url)) && url && wcscmp(url.get(), kFrontend) == 0) {
                        ready->ready = true;
                        Resize(*ready);
                      }
                      return S_OK;
                    }).Get(), nullptr);
            Connect(active);
            return S_OK;
          }).Get());
  if (FAILED(hr)) CloseBrowserInspector(browser);
}
}

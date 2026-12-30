#include "browser_menu.h"
#include "browser_profile.h"
#include "browser_inspector.h"

#include <dwmapi.h>
#include <nlohmann/json.hpp>
#include <wil/com.h>
#include <wil/resource.h>
#include <wrl.h>
#include <algorithm>
#include <cmath>
#include <filesystem>
#include <fstream>
#include <functional>
#include <iterator>
#include <optional>
#include <string>
#include <unordered_map>
#include <utility>
#include <vector>

#include "../in_app_webview/in_app_webview.h"
#include "../in_app_webview/webview_channel_delegate.h"
#include "../utils/strconv.h"

namespace flutter_inappwebview_plugin {
namespace {
using Json = nlohmann::json;
using flutter::EncodableList;
using flutter::EncodableMap;
using flutter::EncodableValue;
using Microsoft::WRL::Callback;
using Reply = std::function<void(const Json&)>;
constexpr auto kWorld = "ecjtu-browser-menu";
constexpr int kInspectInPage = -2;
constexpr int kOpenLinkInTab = -3;
constexpr int kOpenImageInTab = -4;
constexpr int kSelectAll = -5;
constexpr int kOpenLinkInWindow = -6;
thread_local std::vector<InAppWebView*> views;
thread_local std::unordered_map<InAppWebView*, EventRegistrationToken> zoomEvents;
struct ToolbarRequest {
  Reply complete;
  void finish(const Json& selected) {
    if (auto reply = std::exchange(complete, {})) reply(selected);
  }
};
thread_local std::unordered_map<HWND, std::weak_ptr<ToolbarRequest>> toolbarRequests;

void CancelToolbarRequest(HWND owner) {
  if (const auto found = toolbarRequests.find(owner); found != toolbarRequests.end()) {
    auto request = found->second.lock();
    toolbarRequests.erase(found);
    if (request) request->finish(nullptr);
  }
}

std::string ReadBrowserScript(const wchar_t* name) {
  wchar_t path[32768]{};
  GetModuleFileNameW(nullptr, path, ARRAYSIZE(path));
  std::ifstream input(std::filesystem::path(path).parent_path() /
      L"data/flutter_assets/assets/browser" / name, std::ios::binary);
  return std::string(std::istreambuf_iterator<char>(input), {});
}

const std::string& MenuScript() {
  static const auto source = ReadBrowserScript(L"context-menu.js");
  return source;
}

void Call(ICoreWebView2* view, const wchar_t* method, const Json& params, Reply reply) {
  const auto callback = Callback<ICoreWebView2CallDevToolsProtocolMethodCompletedHandler>(
      [reply](HRESULT hr, LPCWSTR value) -> HRESULT {
        auto result = SUCCEEDED(hr) && value
            ? Json::parse(wide_to_utf8(value), nullptr, false) : Json();
        if (result.is_discarded()) result = nullptr;
        reply(result);
        return S_OK;
      });
  if (FAILED(view->CallDevToolsProtocolMethod(method,
      utf8_to_wide(params.dump()).c_str(), callback.Get()))) reply(nullptr);
}

void Evaluate(InAppWebView* browser, const std::string& expression, Reply reply, bool userGesture = false) {
  auto view = browser->webView;
  const auto evaluate = [view, expression, reply, userGesture](int context) {
    Call(view.get(), L"Runtime.evaluate",
             {{"contextId", context}, {"expression", expression},
              {"awaitPromise", true}, {"returnByValue", true}, {"userGesture", userGesture}},
             [reply](const Json& result) {
               if (result.is_object() && result.contains("result") &&
                   result["result"].is_object() && result["result"].contains("value")) {
                 reply(result["result"]["value"]);
               } else {
                 reply(nullptr);
               }
             });
  };
  if (const auto context = browser->userContentController->contentWorldId(kWorld)) {
    evaluate(*context);
    return;
  }
  Call(view.get(), L"Page.createIsolatedWorld",
       {{"frameId", browser->pageFrameId()}, {"worldName", kWorld}},
       [evaluate, reply](const Json& world) {
         if (world.is_object() && world.contains("executionContextId") &&
             world["executionContextId"].is_number_integer()) {
           evaluate(world["executionContextId"].get<int>());
         } else {
           reply(nullptr);
         }
       });
}

Json WebEntries(ICoreWebView2ContextMenuItemCollection* source) {
  Json entries = Json::array();
  UINT32 count = 0;
  source->get_Count(&count);
  for (UINT32 i = 0; i < count; ++i) {
    wil::com_ptr<ICoreWebView2ContextMenuItem> item;
    if (FAILED(source->GetValueAtIndex(i, &item)) || !item) continue;
    COREWEBVIEW2_CONTEXT_MENU_ITEM_KIND kind{};
    item->get_Kind(&kind);
    if (kind == COREWEBVIEW2_CONTEXT_MENU_ITEM_KIND_SEPARATOR) {
      if (!entries.empty() && !entries.back().is_null()) entries.push_back(nullptr);
      continue;
    }
    wil::unique_cotaskmem_string name;
    item->get_Name(&name);
    const std::wstring_view type = name ? name.get() : L"";
    if (type == L"moreTools") continue;
    wil::unique_cotaskmem_string label;
    item->get_Label(&label);
    if (!label) continue;
    std::wstring caption;
    for (size_t index = 0; label.get()[index]; ++index) {
      if (label.get()[index] != L'&' || label.get()[index + 1] == L'&') {
        caption += label.get()[index];
        if (label.get()[index] == L'&') ++index;
      }
    }
    const auto length = caption.size();
    if (length >= 3 && caption[length - 3] == L'(' &&
        caption[length - 2] >= L'A' && caption[length - 2] <= L'Z' &&
        caption.back() == L')') caption.resize(length - 3);
    int command = -1;
    BOOL enabled = TRUE;
    item->get_CommandId(&command);
    item->get_IsEnabled(&enabled);
    if (caption == L"更多工具" || type == L"openLinkInNewWindow" ||
        caption == L"在新窗口中打开链接") continue;
    if (type == L"inspect" || type == L"inspectElement" || caption == L"检查") {
      command = kInspectInPage;
    }
    Json entry{{"id", command}, {"label", wide_to_utf8(caption)},
               {"name", wide_to_utf8(std::wstring(type))}, {"enabled", enabled != FALSE}};
    wil::unique_cotaskmem_string shortcut;
    if (SUCCEEDED(item->get_ShortcutKeyDescription(&shortcut)) && shortcut && *shortcut.get()) {
      entry["shortcut"] = wide_to_utf8(shortcut.get());
    }
    if (kind == COREWEBVIEW2_CONTEXT_MENU_ITEM_KIND_SUBMENU) {
      wil::com_ptr<ICoreWebView2ContextMenuItemCollection> children;
      item->get_Children(&children);
      if (!children) continue;
      entry["children"] = WebEntries(children.get());
      if (entry["children"].empty()) continue;
    }
    if (kind == COREWEBVIEW2_CONTEXT_MENU_ITEM_KIND_CHECK_BOX ||
        kind == COREWEBVIEW2_CONTEXT_MENU_ITEM_KIND_RADIO) {
      BOOL checked = FALSE;
      item->get_IsChecked(&checked);
      entry["kind"] = kind == COREWEBVIEW2_CONTEXT_MENU_ITEM_KIND_RADIO ? "radio" : "checkbox";
      entry["checked"] = checked != FALSE;
    }
    entries.push_back(std::move(entry));
  }
  if (!entries.empty() && entries.back().is_null()) entries.erase(entries.size() - 1);
  return entries;
}

HWND Parent(InAppWebView* view) {
  HWND parent = nullptr;
  if (view->webViewController) view->webViewController->get_ParentWindow(&parent);
  return parent;
}

InAppWebView* ActiveView(HWND source, const POINT& anchor) {
  const HWND root = GetAncestor(source, GA_ROOT);
  InAppWebView* match = nullptr;
  for (auto* view : views) {
    const auto parent = Parent(view);
    if (!parent || GetAncestor(parent, GA_ROOT) != root || !IsWindowVisible(parent)) continue;
    RECT bounds{};
    if (!GetWindowRect(parent, &bounds) || IsRectEmpty(&bounds)) continue;
    if (anchor.x >= bounds.left && anchor.x <= bounds.right &&
        anchor.y >= bounds.top - 48 && anchor.y <= bounds.bottom) {
      const POINT pagePoint{std::clamp(anchor.x, bounds.left, bounds.right - 1),
          std::clamp(anchor.y, bounds.top, bounds.bottom - 1)};
      const HWND foreground = WindowFromPoint(pagePoint);
      if (foreground == parent || IsChild(parent, foreground)) return view;
      if (!match) match = view;
    }
  }
  return match;
}

const EncodableValue& Get(const EncodableMap& map, const char* name) {
  static const EncodableValue empty;
  const auto found = map.find(EncodableValue(name));
  return found == map.end() ? empty : found->second;
}

bool Flag(const EncodableMap& map, const char* name) {
  const auto* value = std::get_if<bool>(&Get(map, name));
  return value && *value;
}

void Show(InAppWebView* browser, double x, double y, const Json& entries,
          Json options, Reply reply) {
  double zoom = 1;
  if (SUCCEEDED(browser->webViewController->get_ZoomFactor(&zoom)) &&
      std::isfinite(zoom) && zoom > 0) {
    options["uiScale"] = 1 / zoom;
  }
  const auto input = Json::array({x, y, entries, options}).dump();
  Evaluate(browser, "globalThis.ecjtuMenu?.open(..." + input + ")", std::move(reply));
}
}

void RegisterBrowserMenu(InAppWebView* browser) {
  if (MenuScript().empty()) return;
  views.push_back(browser);
  static const std::string mainFrameScript = "if (window === window.top) { " + MenuScript() + " }";
  Call(browser->webView.get(), L"Page.addScriptToEvaluateOnNewDocument",
       {{"source", mainFrameScript}, {"worldName", kWorld}, {"runImmediately", true}},
       [](const Json&) {});
  EventRegistrationToken token{};
  if (SUCCEEDED(browser->webViewController->add_ZoomFactorChanged(
      Callback<ICoreWebView2ZoomFactorChangedEventHandler>(
          [browser](ICoreWebView2Controller* controller, IUnknown*) -> HRESULT {
            double zoom = 1;
            if (SUCCEEDED(controller->get_ZoomFactor(&zoom)) &&
                std::isfinite(zoom) && zoom > 0) {
              Evaluate(browser, "globalThis.ecjtuMenu?.showZoom(" + Json(zoom).dump() + ")",
                  [](const Json&) {});
            }
            return S_OK;
          }).Get(), &token))) {
    zoomEvents.emplace(browser, token);
  }
}

void UnregisterBrowserMenu(InAppWebView* browser) {
  CloseBrowserInspector(browser);
  if (const auto entry = zoomEvents.extract(browser); !entry.empty()) {
    browser->webViewController->remove_ZoomFactorChanged(entry.mapped());
  }
  views.erase(std::remove(views.begin(), views.end(), browser), views.end());
}

void OpenBrowserImageDrop(InAppWebView* browser, const std::string& url) {
  if (url.size() > 8192 ||
      (url.rfind("https://", 0) != 0 && url.rfind("http://", 0) != 0)) return;
  const auto parent = Parent(browser);
  if (!parent || !IsWindowVisible(parent)) return;
  POINT cursor{};
  RECT page{};
  if (!GetCursorPos(&cursor) ||
      GetAncestor(WindowFromPoint(cursor), GA_ROOT) != GetAncestor(parent, GA_ROOT) ||
      FAILED(browser->webViewController->get_Bounds(&page))) return;
  MapWindowPoints(parent, nullptr, reinterpret_cast<POINT*>(&page), 2);
  const auto dpi = GetDpiForWindow(parent);
  const RECT tabs{page.left, page.top - MulDiv(83, dpi, 96),
                  page.right, page.top - MulDiv(40, dpi, 96)};
  if (!PtInRect(&tabs, cursor)) return;
  Evaluate(browser, "void window.open(" + Json(url).dump() + ",'_blank','noopener')",
      [](const Json&) {}, true);
}

void DismissBrowserMenu(HWND view) {
  const auto owner = GetAncestor(view, GA_ROOT);
  CancelToolbarRequest(owner);
  for (auto* browser : views) {
    const auto parent = Parent(browser);
    if (parent && GetAncestor(parent, GA_ROOT) == owner && IsWindowVisible(parent)) {
      Evaluate(browser, "globalThis.ecjtuMenu?.close()", [](const Json&) {});
    }
  }
}

void ShowWebViewContextMenu(InAppWebView* browser, ICoreWebView2ContextMenuRequestedEventArgs* args) {
  if (MenuScript().empty()) return;
  wil::com_ptr<ICoreWebView2ContextMenuItemCollection> items;
  wil::com_ptr<ICoreWebView2Deferral> deferral;
  POINT point{};
  if (FAILED(args->get_MenuItems(&items)) || !items ||
      FAILED(args->get_Location(&point))) return;
  auto entries = WebEntries(items.get());
  wil::com_ptr<ICoreWebView2ContextMenuTarget> target;
  wil::unique_cotaskmem_string link, image;
  BOOL editable = FALSE;
  if (SUCCEEDED(args->get_ContextMenuTarget(&target)) && target) {
    BOOL hasLink = FALSE;
    COREWEBVIEW2_CONTEXT_MENU_TARGET_KIND kind{};
    target->get_IsEditable(&editable);
    target->get_HasLinkUri(&hasLink);
    target->get_Kind(&kind);
    if (hasLink) target->get_LinkUri(&link);
    if (kind == COREWEBVIEW2_CONTEXT_MENU_TARGET_KIND_IMAGE) target->get_SourceUri(&image);
  }
  const auto add = [&entries](const char* name, int id, const char* label) {
    if (std::none_of(entries.begin(), entries.end(), [name](const Json& entry) {
          return entry.is_object() && entry.value("name", std::string{}) == name;
        })) {
      Json entry{{"id", id}, {"label", label}, {"enabled", true}};
      if (id == kSelectAll) {
        auto inspect = std::find_if(entries.begin(), entries.end(), [](const Json& item) {
          return item.is_object() && item.value("id", 0) == kInspectInPage;
        });
        if (inspect != entries.begin() && std::prev(inspect)->is_null()) --inspect;
        entries.insert(inspect, std::move(entry));
      } else {
        entries.insert(entries.begin(), std::move(entry));
      }
    }
  };
  const auto webAddress = [](const auto& url) -> std::string {
    if (!url) return {};
    auto value = wide_to_utf8(url.get());
    return value.rfind("https://", 0) == 0 || value.rfind("http://", 0) == 0 ? value : std::string{};
  };
  const auto linkAddress = webAddress(link);
  const auto imageAddress = webAddress(image);
  if (!imageAddress.empty()) add("openImageInNewTab", kOpenImageInTab, "在新标签页中打开图片");
  if (!linkAddress.empty()) {
    add("openLinkInNewWindow", kOpenLinkInWindow, "在新窗口中打开链接");
    add("openLinkInNewTab", kOpenLinkInTab, "在新标签页中打开链接");
  }
  if (editable) add("selectAll", kSelectAll, "全选");
  if (entries.empty() || FAILED(args->GetDeferral(&deferral)) || !deferral) return;
  BOOL dark = FALSE;
  DwmGetWindowAttribute(GetAncestor(Parent(browser), GA_ROOT), 20, &dark, sizeof(dark));
  wil::com_ptr<ICoreWebView2ContextMenuRequestedEventArgs> request(args);
  args->put_Handled(TRUE);
  double zoom = 1;
  browser->webViewController->get_ZoomFactor(&zoom);
  const auto parent = Parent(browser);
  const auto dpi = parent ? GetDpiForWindow(parent) : 0;
  const auto scale = (dpi ? dpi / 96.0 : 1.0) * (zoom > 0 ? zoom : 1.0);
  Show(browser, point.x / scale, point.y / scale, entries,
      {{"dark", dark != FALSE}, {"acrylic", true}, {"pageContext", true}},
      [request, deferral, browser, linkAddress, imageAddress,
       x = static_cast<int>(std::lround(point.x / scale)),
       y = static_cast<int>(std::lround(point.y / scale))](const Json& id) {
        const int selected = id.is_number_integer() ? id.get<int>() : -1;
        if (selected >= 0) request->put_SelectedCommandId(selected);
        deferral->Complete();
        if (std::find(views.begin(), views.end(), browser) == views.end()) return;
        if (selected == kInspectInPage) {
          Evaluate(browser, "globalThis.ecjtuMenu?.inspectCoordinates()", [browser, x, y](const Json& coordinates) {
            if (std::find(views.begin(), views.end(), browser) == views.end()) return;
            if (coordinates.is_array() && coordinates.size() == 2 &&
                coordinates[0].is_number_integer() && coordinates[1].is_number_integer()) {
              InspectBrowserElement(browser, coordinates[0].get<int>(), coordinates[1].get<int>());
            } else {
              InspectBrowserElement(browser, x, y);
            }
          });
        } else if (selected == kOpenLinkInWindow && browser->channelDelegate) {
          browser->channelDelegate->onBrowserOpenWindow(linkAddress);
        } else if (selected == kSelectAll) {
          Evaluate(browser, "document.execCommand('selectAll')", [](const Json&) {});
        } else if (selected == kOpenLinkInTab || selected == kOpenImageInTab) {
          const auto& url = selected == kOpenLinkInTab ? linkAddress : imageAddress;
          if (url.empty()) return;
          Evaluate(browser, "void window.open(" + Json(url).dump() + ",'_blank','noopener')",
              [](const Json&) {}, true);
        }
      });
}

void ShowBrowserToolbarMenu(HWND view, const EncodableMap& args,
    std::unique_ptr<flutter::MethodResult<EncodableValue>> result) {
  const auto* items = std::get_if<EncodableList>(&Get(args, "items"));
  const auto* x = std::get_if<double>(&Get(args, "x"));
  const auto* y = std::get_if<double>(&Get(args, "y"));
  if (!items || !x || !y) {
    result->NotImplemented();
    return;
  }
  const double scale = GetDpiForWindow(view) / 96.0;
  POINT point{static_cast<LONG>(std::lround(*x * scale)),
              static_cast<LONG>(std::lround(*y * scale))};
  ClientToScreen(view, &point);
  auto* browser = ActiveView(view, point);
  if (!browser) {
    result->NotImplemented();
    return;
  }
  Json entries = Json::array();
  std::vector<std::string> recentUrls;
  for (const auto& value : *items) {
    if (value.IsNull()) entries.push_back(nullptr);
    else if (const auto* row = std::get_if<EncodableList>(&value); row && row->size() >= 3) {
      const auto* id = std::get_if<int32_t>(&(*row)[0]);
      const auto* label = std::get_if<std::string>(&(*row)[1]);
      if (!id || !label) continue;
      Json entry{{"id", *id}, {"label", *label}, {"enabled", true}};
      if (const auto* selected = std::get_if<bool>(&(*row)[2]); selected && *selected) {
        entry["kind"] = "radio";
        entry["checked"] = true;
      }
      if (row->size() == 4 && std::get_if<bool>(&(*row)[3]) && std::get<bool>((*row)[3])) {
        const auto visits = ReadBrowserProfile("browserHistory", {}, browser->webView.get());
        Json children = Json::array({Json{{"id", *id}, {"label", "查看全部历史记录"}, {"enabled", true}}});
        for (const auto& visit : visits) {
          const auto& data = std::get<EncodableMap>(visit);
          const auto& url = std::get<std::string>(Get(data, "url"));
          const auto& title = std::get<std::string>(Get(data, "title"));
          const auto& text = title.empty() ? url : title;
          if (std::find(recentUrls.begin(), recentUrls.end(), url) != recentUrls.end()) continue;
          if (recentUrls.empty()) children.push_back(nullptr);
          recentUrls.push_back(url);
          Json recent{{"id", items->size() + recentUrls.size() - 1}, {"label", text},
                      {"enabled", true}, {"siteIcon", true}};
          if (const auto* icon = std::get_if<std::string>(&Get(data, "icon"))) recent["icon"] = *icon;
          children.push_back(std::move(recent));
          if (recentUrls.size() == 5) break;
        }
        entry["children"] = std::move(children);
      }
      entries.push_back(std::move(entry));
    }
  }
  ScreenToClient(Parent(browser), &point);
  double zoom = 1;
  browser->webViewController->get_ZoomFactor(&zoom);
  browser->webViewController->MoveFocus(COREWEBVIEW2_MOVE_FOCUS_REASON_PROGRAMMATIC);
  auto reply = std::shared_ptr(std::move(result));
  const HWND owner = GetAncestor(view, GA_ROOT);
  CancelToolbarRequest(owner);
  auto request = std::make_shared<ToolbarRequest>();
  toolbarRequests[owner] = request;
  request->complete = [reply, firstRecent = items->size(), recentUrls = std::move(recentUrls)](
                          const Json& selected) {
         if (selected.is_number_integer()) {
           const int id = selected.get<int>();
           const auto index = static_cast<size_t>(id) - firstRecent;
           if (id >= 0 && index < recentUrls.size())
             reply->Success(EncodableValue(recentUrls[index]));
           else reply->Success(EncodableValue(id));
         }
         else if (selected.is_boolean() && selected == false) reply->NotImplemented();
         else reply->Success(EncodableValue(-1));
       };
  Show(browser, point.x / (scale * zoom), (std::max)(0L, point.y) / (scale * zoom),
       entries, {{"end", Flag(args, "rightAligned")}, {"dark", Flag(args, "dark")},
                 {"acrylic", Flag(args, "acrylic")}},
       [owner, request](const Json& selected) {
         if (const auto found = toolbarRequests.find(owner);
             found != toolbarRequests.end() && found->second.lock() == request)
           toolbarRequests.erase(found);
         request->finish(selected);
       });
}
}

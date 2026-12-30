#include "../in_app_webview/in_app_webview.h"
#include "../utils/strconv.h"
#include "browser_profile_storage.h"
#include <flutter/encodable_value.h>
#include <algorithm>
#include <filesystem>
#include <fstream>
#include <memory>
#include <thread>
#include <wrl/event.h>
#include <nlohmann/json.hpp>
#include <shellapi.h>
#include <winrt/Windows.System.h>

#pragma comment(lib, "runtimeobject.lib")

namespace flutter_inappwebview_plugin {
namespace {
using Json = nlohmann::json;
using flutter::EncodableList;
using flutter::EncodableMap;
using flutter::EncodableValue;
std::filesystem::path selectedHistory;
}

void SelectBrowserProfile(const std::string* folder) {
  selectedHistory = folder
      ? std::filesystem::path(utf8_to_wide(*folder)) / L"EBWebView" / L"Default" / L"History"
      : std::filesystem::path{};
}

static std::filesystem::path HistoryFor(ICoreWebView2* browser) {
  if (!browser) return selectedHistory;
  wil::com_ptr<ICoreWebView2_13> view;
  wil::com_ptr<ICoreWebView2Profile> profile;
  wil::unique_cotaskmem_string path;
  if (SUCCEEDED(browser->QueryInterface(IID_PPV_ARGS(&view))) &&
      SUCCEEDED(view->get_Profile(&profile)) && profile &&
      SUCCEEDED(profile->get_ProfilePath(&path)) && path) {
    return std::filesystem::path(path.get()) / L"History";
  }
  return {};
}

static wil::com_ptr<ICoreWebView2Profile> BrowserProfile(ICoreWebView2* browser) {
  wil::com_ptr<ICoreWebView2_13> view;
  wil::com_ptr<ICoreWebView2Profile> profile;
  if (browser && SUCCEEDED(browser->QueryInterface(IID_PPV_ARGS(&view)))) {
    view->get_Profile(&profile);
  }
  return profile;
}

static Json BrowserPreferences(const std::filesystem::path& history) {
  if (!history.empty()) {
    std::ifstream file(history.parent_path() / L"ecjtu-browser-settings.json");
    if (file) {
      auto value = Json::parse(file, nullptr, false);
      if (value.is_object()) {
        const auto language = value.find("language");
        if (language == value.end() || (*language != "zh-TW" && *language != "en-US"))
          value["language"] = "zh-CN";
        if (!value.contains("autoSignInConfigured")) value["autoSignIn"] = true;
        return value;
      }
    }
  }
  return {{"engine", "baidu"}, {"language", "zh-CN"},
      {"savePasswords", false}, {"normalBrowser", false}, {"autoSignIn", true}};
}

std::string BrowserSearchEngine() {
  return BrowserPreferences(selectedHistory).value("engine", "baidu");
}

bool BrowserAutoSignIn(ICoreWebView2* browser) {
  const auto settings = BrowserPreferences(HistoryFor(browser));
  const auto choice = settings.find("autoSignIn");
  return choice != settings.end() && choice->is_boolean() && choice->get<bool>();
}

void ApplyBrowserPasswordPreference(ICoreWebView2* browser) {
  const auto profile = BrowserProfile(browser);
  if (!profile) return;
  if (const auto passwords = profile.try_query<ICoreWebView2Profile6>()) {
    passwords->put_IsPasswordAutosaveEnabled(
        BrowserPreferences(HistoryFor(browser)).value("savePasswords", false));
  }
}

void ApplyBrowserLanguage(ICoreWebView2* browser, ICoreWebView2WebResourceRequest* request) {
  wil::com_ptr<ICoreWebView2HttpRequestHeaders> headers;
  if (!request || FAILED(request->get_Headers(&headers)) || !headers) return;
  const auto language = BrowserPreferences(HistoryFor(browser)).value("language", "zh-CN");
  const auto value = language == "zh-CN" ? "zh-CN,zh;q=0.9,en;q=0.7" :
      language + ",en;q=0.7";
  headers->SetHeader(L"Accept-Language", utf8_to_wide(value).c_str());
}

EncodableList ReadBrowserProfile(const std::string& method,
    const EncodableMap& args, ICoreWebView2* browser) {
  return ReadProfileAt(method, args, HistoryFor(browser));
}

bool HandleBrowserLibraryMessage(ICoreWebView2* browser, ICoreWebView2WebMessageReceivedEventArgs* args) {
  wil::unique_cotaskmem_string source;
  if (FAILED(args->get_Source(&source)) || !source) return false;
  constexpr std::wstring_view library = L"https://start.ecjtu.invalid/browser/library.html";
  std::wstring_view address(source.get());
  address = address.substr(0, address.find(L'#'));
  const bool settings = address == L"https://start.ecjtu.invalid/browser/settings.html" ||
      address == L"https://start.ecjtu.invalid/browser/settings.html?theme=dark";
  const bool start = address == L"https://start.ecjtu.invalid/browser/new-tab.html" ||
      address == L"https://start.ecjtu.invalid/browser/new-tab.html?theme=dark";
  if (!settings && !start && address != library &&
      address != L"https://start.ecjtu.invalid/browser/downloads.html" &&
      address != L"https://start.ecjtu.invalid/browser/library.html?theme=dark" &&
      address != L"https://start.ecjtu.invalid/browser/downloads.html?theme=dark")
    return false;
  wil::unique_cotaskmem_string raw;
  if (FAILED(args->get_WebMessageAsJson(&raw)) || !raw) return false;
  using Json = nlohmann::json;
  const auto input = Json::parse(wide_to_utf8(raw.get()), nullptr, false);
  if (!input.is_object() || !input.contains("browserLibrary") ||
      !input["browserLibrary"].is_string()) return false;
  const auto action = input["browserLibrary"].get<std::string>();
  if (settings) {
    const auto history = HistoryFor(browser);
    auto preferences = BrowserPreferences(history);
    bool ok = !history.empty();
    if (action == "clearCookies") {
      const auto profile = BrowserProfile(browser);
      const auto data = profile ? profile.try_query<ICoreWebView2Profile2>() : nullptr;
      if (data) {
        wil::com_ptr<ICoreWebView2> view(browser);
        ok = SUCCEEDED(data->ClearBrowsingData(COREWEBVIEW2_BROWSING_DATA_KINDS_COOKIES,
            Microsoft::WRL::Callback<ICoreWebView2ClearBrowsingDataCompletedHandler>(
                [view](HRESULT result) -> HRESULT {
                  view->PostWebMessageAsJson(SUCCEEDED(result) ?
                      L"{\"cookiesCleared\":true}" : L"{\"cookiesCleared\":false}");
                  return S_OK;
                }).Get()));
        if (ok) return true;
      }
      browser->PostWebMessageAsJson(L"{\"cookiesCleared\":false}");
      return true;
    }
    if (action == "saveSettings" && ok && input.contains("values") && input["values"].is_object()) {
      const auto& values = input["values"];
      const auto updateChoice = [&](const char* name, std::initializer_list<std::string_view> choices) {
        if (!values.contains(name) || !values[name].is_string()) return;
        const auto requested = values[name].get<std::string>();
        if (std::find(choices.begin(), choices.end(), requested) != choices.end())
          preferences[name] = requested;
      };
      updateChoice("engine", {"baidu", "bing", "google", "duckduckgo", "sogou", "yahoo"});
      updateChoice("language", {"zh-CN", "zh-TW", "en-US"});
      for (const auto key : {"normalBrowser", "savePasswords", "autoSignIn"}) {
        if (values.contains(key) && values[key].is_boolean()) preferences[key] = values[key];
      }
      if (values.contains("autoSignIn") && values["autoSignIn"].is_boolean()) {
        preferences["autoSignInConfigured"] = true;
      }
      const auto file = history.parent_path() / L"ecjtu-browser-settings.json";
      const auto temporary = history.parent_path() / L"ecjtu-browser-settings.tmp";
      std::ofstream output(temporary, std::ios::trunc);
      output << preferences.dump();
      output.close();
      ok = !output.fail() && MoveFileExW(temporary.c_str(), file.c_str(),
          MOVEFILE_REPLACE_EXISTING | MOVEFILE_WRITE_THROUGH);
      if (ok) ApplyBrowserPasswordPreference(browser);
      else preferences = BrowserPreferences(history);
    }
    browser->PostWebMessageAsJson(utf8_to_wide(
        Json{{"settings", preferences}, {"ok", ok}}.dump()).c_str());
    return true;
  }
  if (start && action != "topSites") return true;
  if (start && !BrowserPreferences(HistoryFor(browser)).value("normalBrowser", false)) {
    browser->PostWebMessageAsJson(L"{\"topSites\":null}");
    return true;
  }
  const auto query = input.contains("query") && input["query"].is_string()
      ? input["query"].get<std::string>() : "";
  if (action == "reveal") {
    const auto downloads = ReadBrowserProfile("browserDownloads", {
        {EncodableValue("query"), EncodableValue(query)}}, browser);
    for (const auto& entry : downloads) {
      const auto& row = std::get<EncodableMap>(entry);
      const auto& path = std::get<std::string>(row.at(EncodableValue("path")));
      if (path != query) continue;
      const auto file = std::filesystem::path(utf8_to_wide(path));
      const auto folder = file.parent_path();
      std::error_code error;
      if (file.is_absolute() && std::filesystem::is_directory(folder, error))
        ShellExecuteW(nullptr, L"explore", folder.c_str(), nullptr, nullptr, SW_SHOWNORMAL);
      break;
    }
    return true;
  }
  if (!start && action != "history" && action != "downloads") return true;
  if ((action == "downloads") != (address.find(L"/downloads.html") != std::wstring_view::npos))
    return true;
  const auto page = input.contains("page") && input["page"].is_number_integer()
      ? std::clamp(input["page"].get<int64_t>(), int64_t{0}, int64_t{10000}) : 0;
  const auto id = input.contains("id") && input["id"].is_number_integer() ? input["id"] : Json();
  auto read = [start, action, page, query, id, profile = HistoryFor(browser)] {
    auto rows = ReadProfileAt(start ? "browserTopSites" :
        action == "history" ? "browserHistory" : "browserDownloads",
        {{EncodableValue("query"), EncodableValue(query)},
         {EncodableValue("page"), EncodableValue(static_cast<int32_t>(page))}}, profile);
    Json output = Json::array();
    for (const auto& value : rows) {
      if (output.size() == kPageSize) break;
      Json record = Json::object();
      for (const auto& [key, cell] : std::get<EncodableMap>(value)) {
        const auto& name = std::get<std::string>(key);
        if (const auto* text = std::get_if<std::string>(&cell)) record[name] = *text;
        else if (const auto* value32 = std::get_if<int32_t>(&cell)) record[name] = *value32;
        else if (const auto* value64 = std::get_if<int64_t>(&cell)) record[name] = *value64;
      }
      output.push_back(std::move(record));
    }
    return utf8_to_wide((start ? Json{{"topSites", output}} :
        Json{{"id", id}, {"rows", output}, {"hasMore", rows.size() > kPageSize}}).dump());
  };
  if (!start) {
    const auto dispatcher = winrt::Windows::System::DispatcherQueue::GetForCurrentThread();
    if (dispatcher) {
      auto send = [view = wil::com_ptr<ICoreWebView2>(browser),
                   expected = std::wstring(source.get())](const std::wstring& reply) {
        wil::unique_cotaskmem_string current;
        if (SUCCEEDED(view->get_Source(&current)) && current && expected == current.get()) {
          view->PostWebMessageAsJson(reply.c_str());
        }
      };
      std::thread([dispatcher, read, send, id] {
        std::wstring reply;
        try {
          reply = read();
        } catch (...) {
          reply = utf8_to_wide(Json{{"id", id}, {"rows", Json::array()}, {"hasMore", false}}.dump());
        }
        try {
          dispatcher.TryEnqueue([send, reply = std::move(reply)] { send(reply); });
        } catch (const winrt::hresult_error&) {
          // The platform thread may have already shut down.
        }
      }).detach();
      return true;
    }
  }
  browser->PostWebMessageAsJson(read().c_str());
  return true;
}
}

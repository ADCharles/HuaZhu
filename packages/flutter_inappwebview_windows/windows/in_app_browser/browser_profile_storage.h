#pragma once

#include <filesystem>
#include <string>
#include <vector>
#include <flutter/encodable_value.h>

namespace flutter_inappwebview_plugin {

inline constexpr int kPageSize = 40;

flutter::EncodableList ReadProfileAt(const std::string& method,
    const flutter::EncodableMap& args, const std::filesystem::path& profilePath,
    bool (*accept_url)(const std::string&) = nullptr);

void RecordBrowserVisit(const std::filesystem::path& history_path,
    const std::string& url, const std::string& title, int64_t visit_time);
void RecordBrowserFavicon(const std::filesystem::path& history_path,
    const std::string& origin, const std::vector<uint8_t>& png);

}  // namespace flutter_inappwebview_plugin

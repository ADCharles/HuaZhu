#include "browser_profile_storage.h"
#include "../utils/strconv.h"
#include "../utils/base64.h"

#include <algorithm>
#include <chrono>
#include <memory>
#include <sdkddkver.h>

#if defined(NTDDI_WIN11_ZN) && NTDDI_VERSION < NTDDI_WIN11_ZN
// SDK 28000 declares functions using this alias outside its NTDDI guard.
using sqlite3_filename = const char*;
#endif
#include <winsqlite/winsqlite3.h>

namespace flutter_inappwebview_plugin {
namespace {
using flutter::EncodableList;
using flutter::EncodableMap;
using flutter::EncodableValue;

using Db = std::unique_ptr<sqlite3, decltype(&sqlite3_close)>;
using Statement = std::unique_ptr<sqlite3_stmt, decltype(&sqlite3_finalize)>;

std::string Text(sqlite3_stmt* row, int column) {
  const auto* bytes = sqlite3_column_text(row, column);
  return bytes ? reinterpret_cast<const char*>(bytes) : "";
}

std::string Search(const EncodableMap& args) {
  auto found = args.find(EncodableValue("query"));
  const auto* query = found == args.end() ? nullptr : std::get_if<std::string>(&found->second);
  return query ? query->substr(0, 512) : "";
}

constexpr auto kChromiumEpochOffset = 11644473600000000LL;

int Page(const EncodableMap& args) {
  const auto found = args.find(EncodableValue("page"));
  const auto* page = found == args.end() ? nullptr : std::get_if<int32_t>(&found->second);
  return page ? std::clamp(*page, 0, 10000) : 0;
}

std::string ReadOnlyUri(const std::filesystem::path& path, bool immutable) {
  std::string uri = "file:";
  for (const unsigned char byte : wide_to_utf8(path.generic_wstring())) {
    if (byte == '%' || byte == '?' || byte == '#') {
      constexpr char hex[] = "0123456789ABCDEF";
      uri += '%';
      uri += hex[byte >> 4];
      uri += hex[byte & 15];
    } else {
      uri += static_cast<char>(byte);
    }
  }
  // Read the flushed profile without competing with Chromium's exclusive lock.
  uri += immutable ? "?mode=ro&immutable=1" : "?mode=ro";
  return uri;
}

Db OpenProfileDatabase(const std::filesystem::path& path) {
  const auto uri = ReadOnlyUri(path, true);
  sqlite3* raw = nullptr;
  const auto status = sqlite3_open_v2(uri.c_str(), &raw,
      SQLITE_OPEN_READONLY | SQLITE_OPEN_URI | SQLITE_OPEN_NOMUTEX, nullptr);
  Db db(raw, sqlite3_close);
  if (status != SQLITE_OK) db.reset();
  return db;
}

Statement Prepare(sqlite3* db, const char* sql) {
  sqlite3_stmt* statement = nullptr;
  if (db) sqlite3_prepare_v2(db, sql, -1, &statement, nullptr);
  return Statement(statement, sqlite3_finalize);
}

constexpr const char* kFavicon = R"sql(
SELECT image_data FROM icon_mapping JOIN favicon_bitmaps USING(icon_id)
WHERE page_url=?1 AND length(image_data) BETWEEN 1 AND 16384
ORDER BY CASE WHEN width>=16 THEN width-16 ELSE 32-width END LIMIT 1
)sql";
constexpr const char* kShortcutFavicon = R"sql(
SELECT b.image_data FROM icon_mapping m JOIN favicon_bitmaps b USING(icon_id)
JOIN favicons f ON f.id = m.icon_id
WHERE m.page_url IN (?1, ?2, ?2 || '/')
  AND accept_shortcut_url(m.page_url)
  AND (m.page_url = ?1 OR f.url NOT LIKE 'data:%') AND accept_shortcut_url(f.url)
  AND b.width > 0 AND b.height > 0 AND length(b.image_data) BETWEEN 1 AND 65536
ORDER BY
  (m.page_url = ?1) DESC,
  (min(b.width,b.height) >= 24) DESC,
  CASE WHEN min(b.width,b.height) >= 48 THEN min(b.width,b.height) - 48
       ELSE 96 - min(b.width,b.height) END,
  b.last_updated DESC LIMIT 1
)sql";

int RegisterShortcutFilter(sqlite3* db, bool (**accept_url)(const std::string&)) {
  return sqlite3_create_function_v2(db, "accept_shortcut_url", 1,
      SQLITE_UTF8 | SQLITE_DETERMINISTIC, accept_url,
      [](sqlite3_context* context, int, sqlite3_value** values) {
        const auto accept = *static_cast<bool (**)(const std::string&)>(
            sqlite3_user_data(context));
        const auto* address = reinterpret_cast<const char*>(sqlite3_value_text(values[0]));
        sqlite3_result_int(context, address && (!accept || accept(address)));
      }, nullptr, nullptr, nullptr);
}

uint32_t PngEdge(const unsigned char* bytes, int length) {
  if (length < 24 || bytes[0] != 0x89 || bytes[1] != 'P' ||
      bytes[2] != 'N' || bytes[3] != 'G') return 0;
  const auto dimension = [](const unsigned char* field) {
    return (uint32_t{field[0]} << 24) | (uint32_t{field[1]} << 16) |
        (uint32_t{field[2]} << 8) | uint32_t{field[3]};
  };
  return (std::min)(dimension(bytes + 16), dimension(bytes + 20));
}

Db OpenLocalHistoryForWrite(const std::filesystem::path& history_path) {
  sqlite3* raw = nullptr;
  const auto path = wide_to_utf8((history_path.parent_path() / L"ECJTU History").wstring());
  const int result = sqlite3_open_v2(path.c_str(), &raw,
      SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_NOMUTEX, nullptr);
  Db db(raw, sqlite3_close);
  if (result != SQLITE_OK) db.reset();
  else sqlite3_busy_timeout(db.get(), 200);
  return db;
}

std::string Origin(const std::string& url) {
  const auto authority = url.find("://");
  return authority == std::string::npos ? std::string{} :
      url.substr(0, url.find_first_of("/?#", authority + 3));
}

constexpr const char* kSuggest = R"sql(
WITH matches AS (
  SELECT title, url, last_visit_time, typed_count,
         substr(substr(url,instr(url,'://')+3),1,
           instr(substr(url,instr(url,'://')+3)||'/','/')-1) AS site,
         CASE WHEN instr(lower(url),lower(?1))>0 THEN 0 ELSE 1 END AS rank
  FROM urls WHERE hidden=0 AND (url LIKE 'http://%' OR url LIKE 'https://%')
  AND url NOT LIKE 'https://start.ecjtu.invalid/%'
  AND last_visit_time>=?2
  AND (instr(lower(url),lower(?1))>0 OR instr(lower(title),lower(?1))>0)
), ranked AS (
  SELECT *, row_number() OVER (PARTITION BY site
    ORDER BY rank, typed_count DESC, last_visit_time DESC) AS same_site
  FROM matches
)
SELECT title, url, last_visit_time FROM ranked
WHERE same_site<=2 ORDER BY rank, same_site, typed_count DESC, last_visit_time DESC LIMIT 5
)sql";
constexpr std::string_view kHistoryRows = R"sql(
  SELECT urls.title, urls.url, visits.visit_time AS time
  FROM visits JOIN urls ON visits.url=urls.id
  WHERE urls.hidden=0
)sql";
constexpr std::string_view kRecordedHistoryRows = R"sql(
  SELECT title, url, time FROM application_history.visits
)sql";
constexpr std::string_view kHistory = R"sql(
  SELECT title, url, time,
         row_number() OVER (PARTITION BY url,
            strftime('%Y-%m-%d',(time-11644473600000000)/1000000,'unixepoch')
            ORDER BY time DESC) AS daily
  FROM history_rows
  WHERE (url LIKE 'http://%' OR url LIKE 'https://%')
  AND url NOT LIKE 'https://start.ecjtu.invalid/%'
  AND time>=?2
  AND (instr(lower(url),lower(?1))>0 OR instr(lower(title),lower(?1))>0)
)
SELECT title,url,time FROM matching WHERE daily=1
ORDER BY time DESC,url ASC LIMIT ?3 OFFSET ?4
)sql";
constexpr const char* kDownloads = R"sql(
SELECT target_path, COALESCE((SELECT url FROM downloads_url_chains
  WHERE downloads_url_chains.id=downloads.id ORDER BY chain_index DESC LIMIT 1),''),
  start_time, state, received_bytes, total_bytes
FROM downloads WHERE transient=0 AND start_time>=?2 AND instr(lower(target_path),lower(?1))>0
ORDER BY start_time DESC, id DESC LIMIT ?3 OFFSET ?4
)sql";
constexpr std::string_view kTopSites = R"sql(
), ranked AS (
  SELECT title, url, time,
         max(sum(visits) OVER (PARTITION BY url, source), 1) AS frequency,
         row_number() OVER (PARTITION BY url ORDER BY time DESC) AS newest
  FROM candidates
  WHERE visits>0 AND time>=?2
    AND (url LIKE 'http://%' OR url LIKE 'https://%')
    AND url NOT LIKE 'https://start.ecjtu.invalid/%'
    AND url NOT LIKE '%://campus.invalid/%'
    AND accept_shortcut_url(url)
), combined AS (
  SELECT title, url, time, max(frequency) OVER (PARTITION BY url) AS frequency, newest,
         lower(substr(substr(url,instr(url,'://')+3),1,
           instr(substr(url,instr(url,'://')+3)||'/','/')-1)) AS site
  FROM ranked
), sites AS (
  SELECT title, url, time, sum(frequency) OVER (PARTITION BY site) AS site_visits,
         row_number() OVER (PARTITION BY site ORDER BY frequency DESC,time DESC) AS best
  FROM combined WHERE newest=1
)
SELECT title,url,time FROM sites WHERE best=1
ORDER BY site_visits DESC,time DESC LIMIT 48
)sql";
}  // namespace

EncodableList ReadProfileAt(const std::string& method,
    const EncodableMap& args, const std::filesystem::path& profilePath,
    bool (*accept_url)(const std::string&)) {
  if (profilePath.empty()) return {};
  auto db = OpenProfileDatabase(profilePath);
  const bool downloads = method == "browserDownloads";
  const bool topSites = method == "browserTopSites";
  const bool history = method == "browserHistory";
  Statement query(nullptr, sqlite3_finalize);
  const char* sql = downloads ? kDownloads : kSuggest;
  std::string history_sql;
  if (history || topSites) {
    const bool chromium_history = !!Prepare(db.get(), "SELECT id FROM visits LIMIT 0");
    if (!db) {
      sqlite3* memory = nullptr;
      sqlite3_open_v2(":memory:", &memory,
          SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_URI | SQLITE_OPEN_NOMUTEX,
          nullptr);
      db.reset(memory);
    }
    const auto attach = Prepare(db.get(), "ATTACH DATABASE ?1 AS application_history");
    bool app_history = false;
    if (attach) {
      const auto uri = ReadOnlyUri(profilePath.parent_path() / L"ECJTU History", false);
      sqlite3_bind_text(attach.get(), 1, uri.c_str(), -1, SQLITE_TRANSIENT);
      app_history = sqlite3_step(attach.get()) == SQLITE_DONE &&
          !!Prepare(db.get(), "SELECT time FROM application_history.visits LIMIT 0");
    }
    if (!chromium_history && !app_history) return {};
    if (topSites) {
      if (RegisterShortcutFilter(db.get(), &accept_url) != SQLITE_OK) return {};
      history_sql = "WITH candidates AS (";
      if (chromium_history)
        history_sql += "SELECT title,url,last_visit_time AS time,visit_count AS visits,0 AS source FROM urls WHERE hidden=0";
      if (chromium_history && app_history) history_sql += " UNION ALL ";
      if (app_history) {
        history_sql += "SELECT title,url,time,";
        history_sql += Prepare(db.get(), "SELECT visit_count FROM application_history.visits LIMIT 0")
            ? "visit_count" : "1";
        history_sql += " AS visits,1 AS source FROM application_history.visits";
      }
      history_sql += kTopSites;
    } else {
      history_sql = "WITH history_rows AS (";
      if (chromium_history) history_sql += kHistoryRows;
      if (chromium_history && app_history) history_sql += " UNION ALL ";
      if (app_history) history_sql += kRecordedHistoryRows;
      history_sql += "), matching AS (";
      history_sql += kHistory;
    }
    sql = history_sql.c_str();
  }
  if (!query) query = Prepare(db.get(), sql);
  if (!query) return {};
  const auto favicons = downloads ? Db(nullptr, sqlite3_close)
                                  : OpenProfileDatabase(profilePath.parent_path() / L"Favicons");
  const auto icon = Prepare(favicons.get(), kFavicon);
  const auto shortcut_icon = topSites && favicons &&
      RegisterShortcutFilter(favicons.get(), &accept_url) == SQLITE_OK
      ? Prepare(favicons.get(), kShortcutFavicon) : Statement(nullptr, sqlite3_finalize);
  const auto local_icons = downloads ? Db(nullptr, sqlite3_close) :
      OpenProfileDatabase(profilePath.parent_path() / L"ECJTU History");
  const auto origin_icon = Prepare(local_icons.get(), "SELECT png FROM favicons WHERE origin=?1");
  const auto term = Search(args);
  sqlite3_bind_text(query.get(), 1, term.c_str(), static_cast<int>(term.size()), SQLITE_TRANSIENT);
  using namespace std::chrono;
  const auto oldest = system_clock::now() - hours(90 * 24);
  sqlite3_bind_int64(query.get(), 2,
      duration_cast<microseconds>(oldest.time_since_epoch()).count() + kChromiumEpochOffset);
  if (method != "browserSuggestions") {
    sqlite3_bind_int(query.get(), 3, kPageSize + 1);
    sqlite3_bind_int(query.get(), 4, kPageSize * Page(args));
  }
  EncodableList rows;
  while (sqlite3_step(query.get()) == SQLITE_ROW) {
    const auto url = Text(query.get(), 1);
    EncodableMap row{
      {EncodableValue(downloads ? "path" : "title"), EncodableValue(Text(query.get(), 0))},
      {EncodableValue("url"), EncodableValue(url)},
      {EncodableValue("time"), EncodableValue(static_cast<int64_t>(sqlite3_column_int64(query.get(), 2)))},
    };
    if (downloads) {
      row[EncodableValue("state")] = EncodableValue(sqlite3_column_int(query.get(), 3));
      row[EncodableValue("received")] = EncodableValue(static_cast<int64_t>(sqlite3_column_int64(query.get(), 4)));
      row[EncodableValue("total")] = EncodableValue(static_cast<int64_t>(sqlite3_column_int64(query.get(), 5)));
    } else {
      uint32_t icon_edge = 0;
      const auto read_icon = [&row, &icon_edge, topSites](
          sqlite3_stmt* statement, const std::string& key, const std::string& origin = {}) {
        if (!statement || key.empty()) return;
        sqlite3_bind_text(statement, 1, key.c_str(), -1, SQLITE_TRANSIENT);
        if (!origin.empty()) sqlite3_bind_text(statement, 2, origin.c_str(), -1, SQLITE_TRANSIENT);
        if (sqlite3_step(statement) == SQLITE_ROW) {
          const auto* bytes = static_cast<const unsigned char*>(sqlite3_column_blob(statement, 0));
          const int length = sqlite3_column_bytes(statement, 0);
          const auto edge = topSites && bytes ? PngEdge(bytes, length) : 0;
          if (bytes && length > 0 && (!topSites || edge > icon_edge)) {
            row[EncodableValue("icon")] = EncodableValue(base64_encode(bytes, length));
            icon_edge = edge;
          }
        }
        sqlite3_reset(statement);
      };
      const auto origin = Origin(url);
      if (topSites) {
        read_icon(shortcut_icon.get(), url, origin);
        read_icon(origin_icon.get(), url);
        if (icon_edge == 0) read_icon(origin_icon.get(), origin);
      } else {
        read_icon(icon.get(), url);
        if (row.find(EncodableValue("icon")) == row.end()) read_icon(origin_icon.get(), url);
        if (row.find(EncodableValue("icon")) == row.end()) read_icon(origin_icon.get(), origin);
      }
    }
    rows.emplace_back(std::move(row));
  }
  return rows;
}

void RecordBrowserVisit(const std::filesystem::path& history_path,
                        const std::string& url, const std::string& title,
                        int64_t visit_time) {
  const auto db = OpenLocalHistoryForWrite(history_path);
  if (!db) return;
  if (sqlite3_exec(db.get(), R"sql(
      CREATE TABLE IF NOT EXISTS visits(
        url TEXT NOT NULL, title TEXT NOT NULL, time INTEGER NOT NULL,
        day TEXT NOT NULL, visit_count INTEGER NOT NULL DEFAULT 1, PRIMARY KEY(url,day));
      CREATE INDEX IF NOT EXISTS visits_by_time ON visits(time);
      )sql", nullptr, nullptr, nullptr) != SQLITE_OK) return;
  if (!Prepare(db.get(), "SELECT visit_count FROM visits LIMIT 0")) {
    sqlite3_exec(db.get(), "ALTER TABLE visits ADD COLUMN visit_count INTEGER NOT NULL DEFAULT 1",
                 nullptr, nullptr, nullptr);
  }
  const auto insert = Prepare(db.get(), R"sql(
      INSERT INTO visits(url,title,time,day)
      VALUES(?1,?2,?3,strftime('%Y-%m-%d',(?3-11644473600000000)/1000000,'unixepoch'))
      ON CONFLICT(url,day) DO UPDATE SET title=excluded.title,time=excluded.time,
        visit_count=visits.visit_count+(excluded.time>visits.time)
      WHERE excluded.time>=visits.time
      )sql");
  if (!insert) return;
  sqlite3_bind_text(insert.get(), 1, url.c_str(), -1, SQLITE_TRANSIENT);
  sqlite3_bind_text(insert.get(), 2, title.c_str(), -1, SQLITE_TRANSIENT);
  sqlite3_bind_int64(insert.get(), 3, visit_time);
  if (sqlite3_step(insert.get()) != SQLITE_DONE) return;
  const auto prune = Prepare(db.get(), "DELETE FROM visits WHERE time<?1");
  if (!prune) return;
  sqlite3_bind_int64(prune.get(), 1, visit_time - 90LL * 24 * 60 * 60 * 1000000);
  sqlite3_step(prune.get());
}

void RecordBrowserFavicon(const std::filesystem::path& history_path,
                          const std::string& url, const std::vector<uint8_t>& png) {
  const auto origin = Origin(url);
  if (origin.empty() || png.empty() || png.size() > 65536) return;
  const auto db = OpenLocalHistoryForWrite(history_path);
  if (!db || sqlite3_exec(db.get(),
      "CREATE TABLE IF NOT EXISTS favicons(origin TEXT PRIMARY KEY, png BLOB NOT NULL)",
      nullptr, nullptr, nullptr) != SQLITE_OK) return;
  const auto statement = Prepare(db.get(),
      "INSERT OR REPLACE INTO favicons(origin,png) VALUES(?1,?2)");
  if (!statement) return;
  sqlite3_bind_text(statement.get(), 1, url.c_str(), -1, SQLITE_TRANSIENT);
  sqlite3_bind_blob(statement.get(), 2, png.data(), static_cast<int>(png.size()), SQLITE_TRANSIENT);
  sqlite3_step(statement.get());
}

}  // namespace flutter_inappwebview_plugin

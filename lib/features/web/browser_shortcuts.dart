import 'dart:convert';
import 'dart:math';

import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../data/app_models.dart';
import '../../data/service_contract.dart';
import 'web_page_request.dart';

class BrowserShortcut {
  const BrowserShortcut(
    this.id,
    this.name,
    this.icon, {
    this.source = 'builtIn',
    this.launchUrl,
  });

  final String id, name, icon, source;
  final Uri? launchUrl;
  String get key => '$source:$id';

  static const learning = BrowserShortcut('learning', '学习通网页版', 'book');
  static const academic = BrowserShortcut('academic', '教务系统', 'graduation');

  static const defaults = [
    BrowserShortcut('portal', '智慧交大', 'grid'),
    academic,
    BrowserShortcut('smart-work', '智慧学工', 'users'),
    BrowserShortcut('network-teaching', '网络教学', 'book'),
    BrowserShortcut('hall', '服务大厅', 'clipboard'),
    BrowserShortcut('physics', '物理实验', 'physics'),
    BrowserShortcut('card', '校园一卡通', 'wallet'),
    BrowserShortcut('software', '正版软件', 'badge'),
  ];
}

class BrowserShortcuts {
  const BrowserShortcuts(this.accountKey, this.authMode);
  final String accountKey;
  final AuthMode authMode;

  static bool isAuthorizationPage(Uri url) {
    final path = url.path.toLowerCase();
    if (url.host == EcjtuEndpoints.chaoxingSsoOrigin.host &&
        path.startsWith('/local/route1')) return true;
    if (path == '/sso' ||
        path == '/local/route1' ||
        path.startsWith('/local/route2') ||
        path.startsWith('/local/route3')) return true;
    if (url.host == EcjtuEndpoints.casOrigin.host &&
        (path == '/cas' || path.startsWith('/local/route4'))) return true;
    if (url.host == EcjtuEndpoints.mobileOrigin.host ||
        url.host == EcjtuEndpoints.mobileApplicationOrigin.host) {
      return path == '/login' ||
          path.startsWith('/login/') ||
          path.startsWith('/oauth/');
    }
    return url.host == 'campus.invalid' &&
        path.startsWith('/sample/88f4f042d1');
  }

  bool allows(BrowserShortcut shortcut) {
    if (shortcut.source.startsWith('web.')) {
      final url = Uri.tryParse(shortcut.id);
      if (url == null ||
          !const {'http', 'https'}.contains(url.scheme) ||
          url.userInfo.isNotEmpty ||
          (url.host != 'campus.invalid' && !url.host.endsWith('.campus.invalid')) ||
          isAuthorizationPage(url) ||
          WebPageRequest.isAcademicRoot(url) ||
          url == EcjtuEndpoints.jwxtDcpLogin()) return false;
    } else if (shortcut.source == 'builtIn') {
      if (shortcut.key != BrowserShortcut.learning.key &&
          !BrowserShortcut.defaults.any((item) => item.key == shortcut.key)) {
        return false;
      }
    } else if (!shortcut.source.startsWith('campus.') &&
        !shortcut.source.startsWith('mobile.')) {
      return false;
    }
    if (authMode == AuthMode.mobile) return true;
    if (authMode == AuthMode.jwxt) {
      return shortcut.key == 'builtIn:academic' ||
          shortcut.source == 'web.jwxt';
    }
    return !shortcut.source.startsWith('mobile.') &&
        shortcut.source != 'web.mobilePortal' &&
        shortcut.source != 'web.mobileApplication';
  }

  static Uri? publicCatalogAddress(BrowserShortcut shortcut, [MobileApplication? entry]) {
    if (!shortcut.source.startsWith('mobile.') &&
        !shortcut.source.startsWith('campus.')) return null;
    final url = entry?.url ?? shortcut.launchUrl;
    if (url != null && url.userInfo.isEmpty &&
        const {'http', 'https'}.contains(url.scheme) &&
        const {80, 443}.contains(url.port) &&
        (url.host == 'campus.invalid' || url.host.endsWith('.campus.invalid')) &&
        !url.hasQuery && !url.hasFragment && !isAuthorizationPage(url)) {
      if (const {'campus.invalid'}.contains(url.host) &&
          (url.path.isEmpty || url.path == '/')) {
        return Uri.https('campus.invalid', '/');
      }
      if (entry != null && entry.id == shortcut.id &&
          !entry.launch.requiresPortalSession && entry.source != 'smart-work') {
        return url;
      }
    }
    // Older catalog records only stored the display name and directory ID.
    if (shortcut.name.trim() == '交大主页') return Uri.https('campus.invalid', '/');
    return null;
  }

  static bool isPreparedMobileTarget(BrowserShortcut shortcut, WebPageRequest request, Uri target) =>
      shortcut.source.startsWith('mobile.') &&
      request.partition == SessionPartition.mobilePortal &&
      request.isMobileApplication && request.useMobilePortalContainer &&
      target == request.url && target.scheme == 'https' && target.port == 443 &&
      target.userInfo.isEmpty && target.host.endsWith('.campus.invalid') &&
      !isAuthorizationPage(target) &&
      target.queryParameters['verify']?.isNotEmpty == true &&
      target.queryParameters['key'] == target.queryParameters['verify'];

  static String? keyFromLink(Uri url) {
    final address = url.toString();
    if (!WebPageRequest.isBrowserStart(address) ||
        !url.fragment.startsWith('shortcut=')) return null;
    try {
      final key = Uri.decodeQueryComponent(address.split('#').last.substring(9));
      return key.isEmpty || key.length > 512 ? null : key;
    } on FormatException {
      return null;
    }
  }

  String get _key => 'browserShortcuts.$accountKey';

  Future<void> record(BrowserShortcut shortcut) async {
    if (!allows(shortcut)) return;
    final prefs = await SharedPreferences.getInstance();
    final items = _read(prefs);
    final previous = items[shortcut.key];
    items[shortcut.key] = (
      shortcut,
      min((previous?.$2 ?? 0) + 1, 1000),
      DateTime.now().millisecondsSinceEpoch,
    );
    final recent = items.values.toList()..sort((a, b) => b.$3.compareTo(a.$3));
    await prefs.setString(
      _key,
      jsonEncode([
        for (final (item, count, time) in recent.take(80))
          [item.source, item.id, item.name, item.icon, count, time,
            if (item.launchUrl != null) item.launchUrl.toString()],
      ]),
    );
  }

  Future<List<BrowserShortcut>> ranked() async {
    final prefs = await SharedPreferences.getInstance();
    final now = DateTime.now().millisecondsSinceEpoch;
    double score((BrowserShortcut, int, int) item) {
      const twoWeeks = 14 * Duration.millisecondsPerDay;
      return item.$2 / (1 + max(0, now - item.$3) / twoWeeks);
    }

    final used = _read(prefs).values.toList()
      ..sort((a, b) {
        final byScore = score(b).compareTo(score(a));
        return byScore == 0 ? b.$3.compareTo(a.$3) : byScore;
      });
    final names = <String>{};
    final ranked = [
      for (final item in [
        ...used.map((entry) => entry.$1),
        ...BrowserShortcut.defaults,
      ])
        if (allows(item) && names.add(item.name.trim())) item,
    ].take(8).toList();
    final slotsKey = '$_key.slots.${authMode.name}';
    final previous = prefs.getStringList(slotsKey) ?? const <String>[];
    final available = {for (final item in ranked) item.key: item};
    final newcomers = ranked.where((item) => !previous.contains(item.key)).iterator;
    final arranged = <BrowserShortcut>[];
    for (final key in previous.take(ranked.length)) {
      final item = available.remove(key);
      if (item != null) {
        arranged.add(item);
      } else if (newcomers.moveNext()) {
        arranged.add(newcomers.current);
        available.remove(newcomers.current.key);
      }
    }
    arranged.addAll(available.values);
    final keys = arranged.map((item) => item.key).toList();
    if (previous.length != keys.length ||
        keys.asMap().entries.any((entry) => previous[entry.key] != entry.value)) {
      await prefs.setStringList(slotsKey, keys);
    }
    return arranged;
  }

  Future<BrowserShortcut?> find(String key) async {
    final prefs = await SharedPreferences.getInstance();
    final shortcut =
        _read(prefs)[key]?.$1 ??
        (key == BrowserShortcut.learning.key
            ? BrowserShortcut.learning
            : null) ??
        BrowserShortcut.defaults.where((value) => value.key == key).firstOrNull;
    return shortcut != null && allows(shortcut) ? shortcut : null;
  }

  Future<WebPageRequest?> resolveFromStart(
    String key,
    bool Function() isStart,
    Future<WebPageRequest?> Function(BrowserShortcut) resolve,
  ) async {
    if (key.length > 512 || !isStart()) return null;
    final shortcut = await find(key);
    if (shortcut == null) return null;
    final request = await resolve(shortcut);
    return isStart() ? request : null;
  }

  Future<UserScript> startPageScript() async {
    final shortcuts = await ranked();
    final data = jsonEncode([
      for (final item in shortcuts)
        {'key': item.key, 'name': item.name, 'icon': item.icon},
    ]);
    return UserScript(
      source:
          '''
if (location.origin === 'https://start.ecjtu.invalid' &&
    location.pathname === '/browser/new-tab.html') {
  window.ecjtuCampusShortcuts = $data;
}
''',
      injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
      forMainFrameOnly: true,
      allowedOriginRules: const {'https://start.ecjtu.invalid'},
      contentWorld: ContentWorld.PAGE,
    );
  }

  Map<String, (BrowserShortcut, int, int)> _read(SharedPreferences prefs) {
    final entries = <String, (BrowserShortcut, int, int)>{};
    try {
      final decoded = jsonDecode(prefs.getString(_key) ?? '[]');
      if (decoded is! List) return entries;
      for (final row in decoded) {
        if (row case [
          String source,
          String id,
          String name,
          String icon,
          int count,
          int time,
          ...final metadata,
        ]) {
          final item = source == 'builtIn' && id == BrowserShortcut.learning.id
              ? BrowserShortcut.learning
              : BrowserShortcut(id, name, icon, source: source,
                  launchUrl: metadata.firstOrNull is String
                      ? Uri.tryParse(metadata.first as String)
                      : null);
          entries[item.key] = (item, count, time);
        }
      }
    } on FormatException {
      return entries;
    }
    return entries;
  }
}

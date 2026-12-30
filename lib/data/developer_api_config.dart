import 'dart:convert';
import 'dart:io';

import 'package:shared_preferences/shared_preferences.dart';

import 'developer_endpoint_catalog.dart';

class DeveloperApiConfig {
  DeveloperApiConfig._();

  static const _storageKey = 'ecjtu.developer.api_configuration.v1';
  static const desktopDeviceChoices = [
    'Xiaomi 14',
    'Redmi K70',
    'OPPO Find X7',
    'vivo X100',
    'iQOO Neo9',
    'OnePlus 12',
    'Xiaomi 13',
    'Xiaomi 13 Pro',
    'Xiaomi 14 Pro',
    'Xiaomi 15',
    'Xiaomi 15 Pro',
    'Redmi K60',
    'Redmi K60 Pro',
    'Redmi K70 Pro',
    'Redmi K80',
    'Redmi K80 Pro',
    'OPPO Find X6',
    'OPPO Find X6 Pro',
    'OPPO Find X7 Ultra',
    'OPPO Find X8',
    'OPPO Reno12',
    'vivo X90',
    'vivo X100 Pro',
    'vivo X200',
    'vivo X200 Pro',
    'vivo S19',
    'iQOO 12',
    'iQOO 13',
    'iQOO Neo9 Pro',
    'iQOO Neo10',
    'iQOO Z9',
    'OnePlus 11',
    'OnePlus 13',
    'OnePlus Ace 3',
    'OnePlus Ace 3 Pro',
    'OnePlus Ace 5',
    'Xiaomi 12',
    'Xiaomi 12 Pro',
    'Xiaomi 14 Ultra',
    'Redmi Note 12 Turbo',
    'Redmi Note 13 Pro',
    'Redmi K70E',
    'OPPO Reno11',
    'OPPO Reno11 Pro',
    'OPPO Find N3',
    'vivo X90 Pro',
    'vivo X100 Ultra',
    'vivo S18',
    'iQOO 11',
    'iQOO Neo8',
    'iQOO Z8',
    'OnePlus Ace 2',
    'OnePlus Ace 2 Pro',
    'OnePlus Ace 3V',
    'realme GT5',
    'realme GT5 Pro',
    'realme GT Neo6',
    'HONOR 90',
    'HONOR 100',
    'HONOR Magic6',
    'Meizu 20',
    'Meizu 20 Pro',
    'Meizu 21',
  ];
  static const desktopBrands = [
    '小米',
    'Redmi',
    'OPPO',
    'vivo',
    'iQOO',
    '一加',
    'realme',
    '荣耀',
    '魅族',
  ];
  static String brandForDevice(String model) {
    const prefixes = {
      'Xiaomi ': '小米',
      'Redmi ': 'Redmi',
      'OPPO ': 'OPPO',
      'vivo ': 'vivo',
      'iQOO ': 'iQOO',
      'OnePlus ': '一加',
      'realme ': 'realme',
      'HONOR ': '荣耀',
      'Meizu ': '魅族',
    };
    for (final entry in prefixes.entries) {
      if (model.startsWith(entry.key)) return entry.value;
    }
    return model;
  }

  static List<String> devicesForBrand(String brand) => [
    if (brandForDevice(_desktopDevice) == brand &&
        !desktopDeviceChoices.contains(_desktopDevice))
      _desktopDevice,
    ...desktopDeviceChoices.where((model) => brandForDevice(model) == brand),
  ];
  static String _desktopDevice = desktopDeviceChoices.first;
  static String get desktopDevice => _desktopDevice;
  static const defaultMobileVersion = '1.0.1';
  static const defaultMobilePackage = 'org.huazhu.community.dev';
  static const defaultMobilePlatform = 'android';
  static const defaultMobileDevice = 'android';
  static const defaultMobileUserAgent = 'HuaZhu';
  static Map<String, String> _activeRoutes = const {};
  static Map<String, String> _savedRoutes = {};
  static Map<String, String> _activeMobile = const {};
  static Map<String, String> _savedMobile = {};
  static final Set<String> _observed = {};
  static final _observedMethods = <String, Set<String>>{};
  static final _campusRequests = <String>{};

  static List<String> get endpoints => [
    ...{
      ...developerEndpointCatalog,
      ..._observed,
      ..._savedRoutes.keys,
    }.toList()..sort(),
  ];
  static Map<String, String> get savedRoutes => Map.unmodifiable(_savedRoutes);
  static bool wasObserved(String source) => _observed.contains(source);
  static String observedMethods(String source) =>
      (_observedMethods[source] ?? const <String>{}).join(' / ');

  static bool isCampusRequest(String source) =>
      _campusRequests.contains(source) ||
      isCampusPortalUri(Uri.tryParse(source));

  static bool isCampusPortalUri(Uri? uri) =>
      uri?.host == 'campus.invalid';
  static String exportSaved() => const JsonEncoder.withIndent(
    '  ',
  ).convert({'routes': _savedRoutes, 'mobile': _savedMobile});
  static String savedMobileValue(String key) => _mobileValue(key, _savedMobile);
  static String activeMobileValue(String key) => _mobileValue(key, _activeMobile);
  static String _mobileValue(String key, Map<String, String> custom) {
    return custom[key] ?? mobileDefaults[key] ?? '';
  }
  static bool get hasActiveCustomizations =>
      _activeRoutes.isNotEmpty || _activeMobile.isNotEmpty;

  static const mobileDefaults = <String, String>{};

  static Future<void> load() async {
    final preferences = await SharedPreferences.getInstance();
    final raw = preferences.getString(_storageKey);
    _activeRoutes = const {};
    _activeMobile = const {};
    _savedRoutes = {};
    _savedMobile = {};
    if (raw == null || raw.isEmpty) return;
    try {
      final json = jsonDecode(raw) as Map<String, dynamic>;
      _savedRoutes = Map<String, String>.from(json['routes'] as Map? ?? {});
      _savedMobile = Map<String, String>.from(json['mobile'] as Map? ?? {});
      _activeRoutes = Map.unmodifiable(_savedRoutes);
      _activeMobile = Map.unmodifiable(_savedMobile);
    } catch (_) {
      _savedRoutes = {};
      _savedMobile = {};
    }
  }

  static Future<void> selectDesktopDevice(String model) async {
    if (!Platform.isWindows || !desktopDeviceChoices.contains(model)) return;
    _desktopDevice = model;
  }

  static Future<void> saveRoute(String source, String destination) async {
    final value = destination.trim();
    if (value.isEmpty || value == source) {
      _savedRoutes.remove(source);
    } else {
      _savedRoutes[source] = value;
    }
    await _persist();
  }

  static Future<void> saveMobile(String key, String value) async {
    final normalized = value.trim();
    if (normalized.isEmpty || normalized == mobileDefaults[key]) {
      _savedMobile.remove(key);
    } else {
      _savedMobile[key] = normalized;
    }
    await _persist();
  }

  static Future<void> restoreDefaults() async {
    _savedRoutes.clear();
    _savedMobile.clear();
    await _persist();
  }

  static Future<void> _persist() async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(
      _storageKey,
      jsonEncode({'routes': _savedRoutes, 'mobile': _savedMobile}),
    );
  }

  static String keyFor(Uri uri) {
    final base = _withoutQuery(uri);
    if (uri.host == 'campus.invalid' &&
        uri.path == '/sample/0280ca3447') {
      final m = uri.queryParameters['m'];
      final a = uri.queryParameters['a'];
      if (m != null && a != null) return '$base?m=$m&a=$a';
    }
    return base;
  }

  static String _withoutQuery(Uri uri) {
    final value = uri.toString();
    final query = value.indexOf('?');
    final fragment = value.indexOf('#');
    final end = [
      query,
      fragment,
    ].where((index) => index >= 0).fold(value.length, (a, b) => a < b ? a : b);
    return value.substring(0, end);
  }

  static void recordCampusBrowserEvent(Object? data) {
    if (data is! Map || data['request'] is! Map) return;
    final request = data['request'] as Map;
    final url = request['url'];
    if (url is! String) return;
    final uri = Uri.tryParse(url);
    final document = data['documentURL'];
    if (uri == null ||
        !(isCampusPortalUri(uri) ||
            (document is String && isCampusPortalUri(Uri.tryParse(document))))) {
      return;
    }
    final method = request['method'];
    recordRequest(uri, method: method is String ? method : null, campus: true);
  }

  static void recordRequest(Uri uri, {String? method, bool campus = false}) {
    if ((uri.scheme != 'http' && uri.scheme != 'https') ||
        uri.userInfo.isNotEmpty) return;
    final source = keyFor(uri);
    _observed.add(source);
    if (method != null && method.isNotEmpty) {
      _observedMethods.putIfAbsent(source, () => {}).add(method);
    }
    if (campus || isCampusPortalUri(uri)) _campusRequests.add(source);
  }

  static Uri rewrite(Uri uri) {
    if (uri.scheme != 'http' && uri.scheme != 'https') return uri;
    final key = keyFor(uri);

    final origin = uri.origin;
    final replacement =
        _activeRoutes[key] ??
        _activeRoutes[_withoutQuery(uri)] ??
        _activeRoutes[origin];
    var result = uri;
    if (replacement != null) {
      final target = Uri.tryParse(replacement);
      if (target != null && target.hasScheme && target.host.isNotEmpty) {
        final originOnly = replacement == _activeRoutes[origin];
        result = target.replace(
          path: originOnly ? uri.path : target.path,
          queryParameters: {...uri.queryParameters, ...target.queryParameters},
          fragment: uri.hasFragment ? uri.fragment : null,
        );
      }
    }
    if (uri.host == 'campus.invalid' && uri.queryParameters.isNotEmpty) {
      final query = <String, String>{...result.queryParameters};
      for (final entry in _activeMobile.entries) {
        if (query.containsKey(entry.key)) query[entry.key] = entry.value;
      }
      result = result.replace(queryParameters: query);
    }
    return result;
  }
}

import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

class PersonalLink {
  const PersonalLink(
    this.kind,
    this.id,
    this.title, {
    this.source = '',
    this.icon = '',
    this.group = '',
  });
  final String kind, id, title, source, icon, group;
  String get key => jsonEncode([kind, source, id]);
  List<String> get data => [kind, id, title, source];
}

class PersonalSpace {
  PersonalSpace(String account)
    : _key = 'mobile.space.v1.${base64Url.encode(utf8.encode(account))}';
  final String _key;
  bool enabled = true;
  bool favoritesOpen = false;
  final favorites = <String, PersonalLink>{};
  final recent = <String, PersonalLink>{};
  final pins = <String>{};
  static Future<void>? _pending;
  static SharedPreferences? _store;

  static Future<void> prepare() async {
    _store = await SharedPreferences.getInstance();
  }

  bool restoreIfReady() {
    final prefs = _store;
    if (prefs == null || _pending != null) return false;
    return !_read(prefs);
  }

  bool _read(SharedPreferences prefs) {
    final data = jsonDecode(prefs.getString(_key) ?? '{}') as Map;
    favoritesOpen = data['favoritesOpen'] == true;
    enabled = data['enabled'] != false;
    void read(String name, Map<String, PersonalLink> target) {
      target.clear();
      for (final row in data[name] ?? const []) {
        final item = PersonalLink(row[0], row[1], row[2], source: row[3]);
        target[item.key] = item;
      }
    }

    read('favorites', favorites);
    read('recent', recent);
    final oldCount = recent.length;
    recent.removeWhere((_, entry) => entry.kind == 'notice');
    pins
      ..clear()
      ..addAll(List<String>.from(data['pins'] ?? const []));
    return oldCount != recent.length;
  }

  Future<void> update([void Function(PersonalSpace)? change]) {
    final task = (_pending ?? Future<void>.value()).then((_) async {
      final prefs = await SharedPreferences.getInstance();
      final removedLegacy = _read(prefs);
      if (change == null && !removedLegacy) return;
      change?.call(this);
      final encoded = jsonEncode({
          'enabled': enabled,
          'favoritesOpen': favoritesOpen,
          'favorites': favorites.values.map((e) => e.data).toList(),
          'recent': recent.values.map((e) => e.data).toList(),
          'pins': pins.toList(),
        });
      if (encoded != prefs.getString(_key)) await prefs.setString(_key, encoded);
    });
    final tail = task.catchError((Object _) {});
    _pending = tail;
    tail.whenComplete(() {
      if (identical(_pending, tail)) _pending = null;
    });
    return task;
  }

  Future<void> reconcile(Set<String> kinds, Iterable<PersonalLink> available) {
    final current = {for (final link in available) link.key: link};
    return update((space) {
      for (final links in [space.favorites, space.recent]) {
        links.removeWhere((key, link) => kinds.contains(link.kind) && !current.containsKey(key));
        links.updateAll((key, link) => kinds.contains(link.kind) ? current[key]! : link);
      }
      space.pins.removeWhere((key) => !space.favorites.containsKey(key));
    });
  }

  Future<void> removeEntry(PersonalLink item) => update((s) {
    s.favorites.remove(item.key);
    s.recent.remove(item.key);
    s.pins.remove(item.key);
  });

  Future<void> visit(PersonalLink item) => update((s) {
    if (s.favorites.containsKey(item.key)) s.favorites[item.key] = item;
    if (!s.enabled || item.kind == 'notice') return;
    s.recent
      ..remove(item.key)
      ..[item.key] = item;
    while (s.recent.length > 20) {
      s.recent.remove(s.recent.keys.first);
    }
  });
  void star(PersonalLink item) {
    if (favorites.remove(item.key) == null) {
      favorites[item.key] = item;
    } else {
      pins.remove(item.key);
    }
  }

  void pin(PersonalLink item) {
    favorites[item.key] = item;
    if (!pins.add(item.key)) pins.remove(item.key);
  }
}

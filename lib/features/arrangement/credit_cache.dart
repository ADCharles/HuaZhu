import 'dart:async';

import 'package:shared_preferences/shared_preferences.dart';

class CreditCache {
  CreditCache({this.revision});

  final int Function()? revision;
  int? _revision;
  final _reads = <String, Future<Object>>{};
  final _fetchedAt = <String, int>{};
  final _values = <String, Object>{};
  int _generation = 0;
  String? _source;
  SharedPreferences? _storage;
  bool _skipStored = false;

  T? peek<T extends Object>(String key) {
    final latest = revision?.call();
    if (_revision != null && _revision != latest) invalidate();
    _revision = latest;
    final value = _values[key];
    return value is T ? value : null;
  }

  T? peekFresh<T extends Object>(String key) {
    final value = peek<T>(key);
    return _fresh(_fetchedAt[key]) ? value : null;
  }

  bool _persistent = false;
  bool get persistent => _persistent;
  set persistent(bool value) {
    if (_persistent && !value) _dropStamps();
    _persistent = value;
  }

  Duration _lifetime = const Duration(minutes: 5);
  Duration get lifetime => _lifetime;
  set lifetime(Duration value) {
    if (_lifetime > Duration.zero && value <= Duration.zero) {
      _fetchedAt.clear();
      _dropStamps();
    }
    _lifetime = value;
  }

  void _dropStamps() {
    final prefs = _storage;
    if (prefs == null) return;
    for (final key in _values.keys) {
      final stamp = '$key.fetchedAt';
      if (prefs.containsKey(stamp)) {
        unawaited(prefs.remove(stamp).catchError((Object _) => false));
      }
    }
  }

  bool _fresh(Object? stamp) {
    if (stamp is! int || stamp <= 0 || lifetime <= Duration.zero) return false;
    final age = DateTime.now().millisecondsSinceEpoch - stamp;
    return age >= 0 && age < lifetime.inMilliseconds;
  }

  void invalidate({bool force = true}) {
    _generation++;
    _revision = revision?.call();
    _skipStored = force;
    _source = null;
    _storage = null;
    _reads.clear();
    _fetchedAt.clear();
    _values.clear();
  }

  Future<T> read<T extends Object>({
    required String key,
    String? source,
    required T Function(String) parse,
    required Future<String> Function() fetch,
    bool offline = false,
    bool allowStaleOnError = true,
  }) async {
    if (source != null) {
      if (source.trim().isEmpty) throw StateError('暂无学分缓存');
      if (_source != null && _source != source) invalidate(force: false);
    }
    final previous = peek<T>(key);
    if (source != null) _source = source;
    if (offline && previous != null) return previous;
    if (!offline) {
      final pending = _reads[key];
      if (pending != null) return await pending as T;
      if (previous != null && _fresh(_fetchedAt[key])) return previous;
    }
    final current = currentSession();
    Future<T> load() async {
      var prefs = _storage;
      if (prefs == null) {
        try {
          prefs = await SharedPreferences.getInstance();
        } catch (_) {}
      }
      if (!current()) throw StateError('暂无学分缓存');
      _storage = prefs;
      final stampKey = '$key.fetchedAt';
      T? cached() {
        if (!current()) return null;
        final memory = peek<T>(key);
        if (memory != null) return memory;
        final text = prefs?.get(key);
        if (text is! String || text.trim().isEmpty) return null;
        try {
          final value = parse(text);
          _values[key] = value;
          return value;
        } catch (_) {
          return null;
        }
      }

      if (offline) return cached() ?? (throw StateError('暂无学分缓存'));
      if (persistent && !_skipStored && _fresh(prefs?.get(stampKey))) {
        final value = cached();
        if (value != null) {
          _fetchedAt[key] = prefs!.getInt(stampKey)!;
          return value;
        }
      }
      _fetchedAt.remove(key);
      // 仅撤销新鲜度，保留原文供断网或解析失败时回退。
      if (prefs != null && prefs.containsKey(stampKey)) {
        try {
          await prefs.remove(stampKey);
        } catch (_) {}
        if (!current()) throw StateError('暂无学分缓存');
      }
      final String text;
      final T value;
      try {
        text = await fetch();
        if (text.trim().isEmpty) throw StateError('暂无学分缓存');
        value = parse(text);
      } catch (_) {
        if (!allowStaleOnError) rethrow;
        final fallback = cached();
        if (fallback != null) return fallback;
        rethrow;
      }
      if (!current()) return value;
      final stamp = DateTime.now().millisecondsSinceEpoch;
      _values[key] = value;
      if (lifetime > Duration.zero) _fetchedAt[key] = stamp;
      if (prefs != null) {
        try {
          if (await prefs.setString(key, text) &&
              current() &&
              persistent &&
              _fetchedAt[key] == stamp &&
              _fresh(stamp)) {
            await prefs.setInt(stampKey, stamp);
          }
        } catch (_) {}
      }
      return value;
    }

    if (offline) return load();
    final task = load();
    _reads[key] = task;
    try {
      return await task;
    } finally {
      if (identical(_reads[key], task)) _reads.remove(key);
    }
  }

  bool Function() currentSession() {
    final generation = _generation;
    return () => generation == _generation && _revision == revision?.call();
  }
}

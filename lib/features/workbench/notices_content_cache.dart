import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/foundation.dart' show compute;
import 'package:path_provider/path_provider.dart';
import '../update/update_models.dart';

class NoticesContentCache {
  static Future<String> _digest(Uint8List bytes) async =>
      bytes.length < 256 * 1024 ? sha256Bytes(bytes) : await compute(sha256Bytes, bytes);
  NoticesContentCache._({this.handbooks = false, this.chatImages = false});
  final bool handbooks;
  final bool chatImages;
  static final handbookLibrary = NoticesContentCache._(handbooks: true);
  static final instance = NoticesContentCache._();
  final _memory = <String, _ContentRecord>{};
  final _pending = <String, _ContentRequest>{};
  Future<Directory>? _root;
  int _generation = 0;
  Future<void> _diskQueue = Future<void>.value();
  Future<void>? _clearing;
  Timer? _trimTimer;

  Future<void> _enqueueDisk(Future<void> Function() work) {
    final next = _diskQueue.then((_) => work());
    // A failed optional cache write must not poison subsequent writes/clear.
    _diskQueue = next.catchError((Object _) {});
    return next;
  }

  void _persist(String key, Uint8List bytes, DateTime at, int? version) {
    unawaited(
      _enqueueDisk(() async {
        final directory = await _directory();
        final hash = sha256Bytes(utf8.encode(key));
        await File(
          '${directory.path}/$hash.bin',
        ).writeAsBytes(bytes, flush: true);
        await File('${directory.path}/$hash.json').writeAsString(
          jsonEncode({
            'key': key,
            if (version != null) 'version': version,
            'at': at.toIso8601String(),
            'sha256': await _digest(bytes),
          }),
          flush: true,
        );
        if (handbooks) return;
        _trimTimer ??= Timer(const Duration(seconds: 3), () {
          _trimTimer = null;
          unawaited(
            _enqueueDisk(() => _trim(directory)).catchError((Object _) {}),
          );
        });
      }).catchError((Object _) {}),
    );
  }

  Future<Directory> _directory() => _root ??= () async {
    final support = chatImages
        ? await getApplicationCacheDirectory()
        : await getApplicationSupportDirectory();
    return Directory(
      chatImages
          ? '${support.path}/chat-images'
          : handbooks
          ? '${support.path}/handbooks'
          : '${support.path}/cache/notices-content',
    ).create(recursive: true);
  }();

  bool isCurrent(String key, Duration lifetime, Object value, {int? version}) {
    final record = _memory[key];
    if (record == null || record.version != version ||
        !identical(record.value, value)) return false;
    return _fresh(record.at, lifetime);
  }

  static bool _fresh(DateTime at, Duration lifetime) {
    final age = DateTime.now().difference(at);
    return !age.isNegative && age < lifetime;
  }

  Future<T?> peek<T extends Object>(
    String key, {
    required Duration lifetime,
    required bool persistent,
    required T Function(Uint8List bytes) decode,
    bool allowExpired = false,
  }) async {
    if (!allowExpired && lifetime <= Duration.zero) return null;
    final generation = _generation;
    final record = _memory[key];
    if (record != null && (allowExpired || _fresh(record.at, lifetime))) {
      return record.value as T;
    }
    if (!persistent) return null;
    final result = await _readDisk(key, allowExpired ? null : lifetime, decode);
    return generation == _generation ? result?.value : null;
  }

  Future<({T value, DateTime at, int size})?> _readDisk<T extends Object>(
    String key,
    Duration? lifetime,
    T Function(Uint8List bytes) decode, {
    int? version,
  }) async {
    try {
      final barrier = _clearing;
      if (barrier != null) await barrier;
      final directory = await _directory();
      final hash = sha256Bytes(utf8.encode(key));
      final meta = File('${directory.path}/$hash.json');
      final data = File('${directory.path}/$hash.bin');
      if (!await meta.exists() || await meta.length() >= 4096) return null;
      final info =
          jsonDecode(await meta.readAsString()) as Map<String, dynamic>;
      final at = DateTime.parse(info['at'] as String);
      // Legacy page entries have no version. The notice decoder checks their IDs.
      if (info['key'] != key || (info['version'] ?? 0) != (version ?? 0) ||
          (lifetime != null && !_fresh(at, lifetime)) ||
          !await data.exists() || await data.length() > 50 * 1024 * 1024) {
        return null;
      }
      final bytes = await data.readAsBytes();
      if (await _digest(bytes) != info['sha256'] ||
          (lifetime != null && !_fresh(at, lifetime))) {
        return null;
      }
      return (value: decode(bytes), at: at, size: bytes.length);
    } catch (_) {
      return null;
    }
  }

  Future<T> get<T extends Object>(
    String key, {
    required Duration lifetime,
    required bool persistent,
    required Future<T> Function() load,
    required Uint8List Function(T value) encode,
    required T Function(Uint8List bytes) decode,
    bool force = false,
    int? version,
    bool Function(T value)? cacheIf,
  }) async {
    final enabled = lifetime > Duration.zero;
    final active = _pending[key];
    if (active != null && active.version == version) {
      // A refresh may join a network read, but must supersede a disk hit.
      if (force || !enabled) active.skipDisk = true;
      return await active.result as T;
    }
    final record = _memory[key];
    if (!force && enabled && record != null && record.version == version &&
        _fresh(record.at, lifetime)) {
      return record.value as T;
    }
    final request = _ContentRequest(persist: persistent, version: version);
    _pending[key] = request;
    bool current() => identical(_pending[key], request);
    request.result = () async {
      if (!force && enabled && persistent) {
        final disk = await _readDisk(key, lifetime, decode, version: version);
        if (!current()) throw StateError('Cache request invalidated');
        if (disk != null && !request.skipDisk) {
          _remember(key, disk.value, disk.at, disk.size, version);
          return disk.value;
        }
      }
      final value = await load();
      if (enabled && current() && (cacheIf?.call(value) ?? true)) {
        final bytes = value is Uint8List && !request.persist
            ? value
            : encode(value);
        final at = DateTime.now();
        if (bytes.length <= 50 * 1024 * 1024) {
          _remember(key, value, at, bytes.length, version);
          if (request.persist) {
            _persist(key, bytes, at, version);
            if (handbooks) await _diskQueue;
          }
        }
      }
      return value;
    }();
    try {
      return await request.result as T;
    } finally {
      if (current()) _pending.remove(key);
    }
  }

  void _remember(String key, Object value, DateTime at, int size, int? version) {
    _memory.remove(key);
    _memory[key] = _ContentRecord(value, at, size, version);
    while (_memory.length > 48 ||
        _memory.values.fold<int>(0, (n, r) => n + r.size) > 100 * 1024 * 1024) {
      _memory.remove(_memory.keys.first);
    }
  }

  Future<void> _trim(Directory directory) async {
    final files = await directory
        .list(followLinks: false)
        .where((e) => e is File && e.path.endsWith('.bin'))
        .cast<File>()
        .toList();
    final stats = <File, FileStat>{};
    for (final file in files) {
      stats[file] = await file.stat();
    }
    var total = stats.values.fold<int>(0, (n, s) => n + s.size);
    files.sort((a, b) => stats[a]!.modified.compareTo(stats[b]!.modified));
    for (final file in files) {
      if (total <= 200 * 1024 * 1024) break;
      total -= stats[file]!.size;
      await file.delete();
      final meta = File(file.path.replaceFirst(RegExp(r'\.bin$'), '.json'));
      if (await meta.exists()) await meta.delete();
    }
  }

  Future<void> clear({
    String? studentId,
    bool calendarOnly = false,
    bool listOnly = false,
    bool diskOnly = false,
  }) async {
    _generation++;
    _trimTimer?.cancel();
    _trimTimer = null;
    bool matches(String key) {
      if (chatImages) return studentId == null || key.startsWith('$studentId|');
      if (calendarOnly) return key.startsWith('calendar|');
      if (studentId == null) return true;
      if (key.startsWith('list|$studentId|') ||
          key.startsWith('categories|$studentId|') ||
          key.startsWith('preview|$studentId|')) return true;
      return !listOnly && (key.startsWith('detail|$studentId|') ||
          key.startsWith('calendar-detail|$studentId|') ||
          key.startsWith('asset|$studentId|'));
    }
    if (diskOnly) {
      for (final entry in _pending.entries) {
        if (!matches(entry.key)) continue;
        entry.value
          ..skipDisk = true
          ..persist = false;
      }
    } else {
      _memory.removeWhere((key, _) => matches(key));
      _pending.removeWhere((key, _) => matches(key));
    }
    final clearing = _enqueueDisk(() async {
      final directory = await _directory();
      await for (final entity in directory.list(followLinks: false)) {
        if (entity is! File ||
            !entity.path.endsWith('.json') ||
            await entity.length() >= 4096)
          continue;
        try {
          final info =
              jsonDecode(await entity.readAsString()) as Map<String, dynamic>;
          if (!matches(info['key'] as String)) continue;
          final name = entity.uri.pathSegments.last;
          if (!RegExp(r'^[a-f0-9]{64}\.json$').hasMatch(name)) continue;
          final data = File(
            '${directory.path}/${name.replaceFirst('.json', '.bin')}',
          );
          if (await data.exists()) await data.delete();
          await entity.delete();
        } catch (_) {}
      }
    });
    _clearing = clearing;
    try {
      await clearing;
    } finally {
      if (identical(_clearing, clearing)) _clearing = null;
    }
  }
}

class ChatImageCache {
  ChatImageCache._();
  static final instance = ChatImageCache._();
  final _store = NoticesContentCache._(chatImages: true);

  String _hash(String value) => sha256Bytes(utf8.encode(value));
  String _key(String jid, String id) => '${_hash(jid)}|${_hash(id)}';

  Future<Uint8List?> read(String jid, String id) async {
    if (jid.isEmpty || id.isEmpty) return null;
    final key = _key(jid, id);
    final generation = _store._generation;
    await _store._diskQueue;
    if (generation != _store._generation) return null;
    return _store.peek<Uint8List>(
      key,
      lifetime: Duration.zero,
      persistent: true,
      allowExpired: true,
      decode: (bytes) => bytes,
    );
  }

  void save(String jid, String id, Uint8List bytes) {
    if (jid.isEmpty || id.isEmpty || bytes.isEmpty ||
        bytes.length > 20 * 1024 * 1024) return;
    _store._persist(_key(jid, id), bytes, DateTime.now(), null);
  }

  Future<void> remove(String jid, String id) async {
    if (jid.isEmpty || id.isEmpty) return;
    _store._generation++;
    final hash = _hash(_key(jid, id));
    await _store._enqueueDisk(() async {
      final directory = await _store._directory();
      for (final suffix in ['json', 'bin']) {
        final file = File('${directory.path}/$hash.$suffix');
        if (await file.exists()) await file.delete();
      }
    }).catchError((Object _) {});
  }

  Future<void> clear([String? jid]) =>
      _store.clear(studentId: jid == null ? null : _hash(jid))
          .catchError((Object _) {});
}

class _ContentRequest {
  _ContentRequest({required this.persist, this.version});
  final int? version;
  bool persist;
  bool skipDisk = false;
  late final Future<Object> result;
}

class _ContentRecord {
  const _ContentRecord(this.value, this.at, this.size, this.version);
  final int? version;
  final Object value;
  final DateTime at;
  final int size;
}

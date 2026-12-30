import 'dart:async';
import '../../data/client_data.dart';
import 'dart:io';
import '../../app/app_edition.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'update_models.dart';
import 'windows_update_service.dart';

class AndroidUpdateService extends WindowsUpdateService {
  AndroidUpdateService({super.source, super.auth, super.updateClient});
  static final instance = AndroidUpdateService();
  static const channel = MethodChannel('ecjtu/android_files');
  Directory? _cache;
  File? _pending;
  bool _initialized = false;
  Future<void>? _initializing;
  @override
  String get updatePrefix => 'ecjtu.pro.android.update.${source.channel}';
  @override
  bool get hasPending => _pending != null;
  @override
  bool get automaticChoiceMade =>
      preferences?.containsKey('$updatePrefix.automatic') ?? false;
  @override
  String? get offeredVersion => release?.version.version ??
      (hasPending ? preferences?.getString('$updatePrefix.huazhu.version') : null);
  @override
  String get releaseNotes =>
      release?.notes ?? preferences?.getString('$updatePrefix.huazhu.notes') ?? '';
  @override
  String get status => phase == UpdatePhase.ready ? '更新已下载，可以安装' : super.status;
  @override
  Future<void> initialize() async {
    if (useLocalCatalog) return super.initialize();
    if (!supportsAutomatic) return;
    if (_initialized) return;
    if (_initializing != null) return _initializing;
    final future = _initializeAndroid();
    _initializing = future;
    try {
      await future;
    } finally {
      _initializing = null;
    }
  }

  Future<void> _initializeAndroid() async {
    final info = await channel.invokeMapMethod<String, dynamic>('getVersion');
    if (info == null) throw const UpdateFailure('无法读取应用版本');
    final expectedPackage = source.test
        ? 'org.huazhu.community.test'
        : 'org.huazhu.community.pro';
    if (info['packageName'] != null && info['packageName'] != expectedPackage) {
      throw const UpdateFailure('当前安装包版本信息不一致，请重新安装');
    }
    version = UpdateVersion.parse(
      info['version'] as String,
      info['build'] as int,
    );
    AppEdition.versionLabel = version.label;
    architecture = 'android';
    preferences = await SharedPreferences.getInstance();
    automatic = preferences!.getBool('$updatePrefix.automatic') ?? true;
    _cache = Directory('${info['cache']}/updates');
    await _cache!.create(recursive: true);
    if (source.test) login = await auth.login();
    final path = preferences!.getString('$updatePrefix.huazhu.pending');
    if (path != null) {
      try {
        final hash = preferences!.getString('$updatePrefix.huazhu.hash');
        final next = UpdateVersion.parse(
          preferences!.getString('$updatePrefix.huazhu.version') ?? version.version,
          preferences!.getInt('$updatePrefix.huazhu.build') ?? 0,
        );
        if (path == '${_cache!.path}/update.apk' &&
            next.build > version.build &&
            (source.test
                    ? next.compareTo(version)
                    : next.compareProductTo(version)) >
                0 &&
            hash != null &&
            await verifyUpdateFile(path, hash)) {
          _pending = File(path);
          phase = UpdatePhase.ready;
        }
      } on Object {
        // Partial downloads and incomplete preferences must not block a fresh check.
      }
      if (!hasPending) await preferences!.remove('$updatePrefix.huazhu.pending');
    }
    _initialized = true;
    notifyListeners();
  }

  @override
  Future<bool> applyAtStartup() async => false;
  @override
  Future<UpdateRelease?> latestRelease() => client.latestAndroid(version);

  void _failure(Object value) {
    error = value is UpdateFailure ? value.message : '更新失败，请稍后重试';
    phase = value is UpdateFailure && value.needsAuthorization
        ? UpdatePhase.authorization
        : UpdatePhase.failed;
    notifyListeners();
  }

  @override
  Future<void> download() async {
    if (!supportsAutomatic) return;
    if (busy || hasPending || release == null) return;
    try {
      final selected = release!;
      phase = UpdatePhase.downloading;
      notifyListeners();
      final file = File('${_cache!.path}/update.apk');
      progress = 0;
      var lastNotify = DateTime.now();
      await client.download(selected, file, (received, total) {
        progress = received / total;
        if (DateTime.now().difference(lastNotify).inMilliseconds > 150 ||
            received == total) {
          lastNotify = DateTime.now();
          notifyListeners();
        }
      });
      await preferences!.setString('$updatePrefix.huazhu.hash', selected.sha256);
      await preferences!.setString('$updatePrefix.huazhu.notes', selected.notes);
      await preferences!.setInt('$updatePrefix.huazhu.build', selected.version.build);
      await preferences!.setString(
        '$updatePrefix.huazhu.version',
        selected.version.version,
      );
      await preferences!.setString('$updatePrefix.huazhu.pending', file.path);
      _pending = file;
      phase = UpdatePhase.ready;
      notifyListeners();
    } catch (error) {
      _failure(error);
    }
  }

  @override
  Future<bool> install() async {
    if (!supportsAutomatic) return false;
    if (_pending == null || busy) return false;
    try {
      phase = UpdatePhase.installing;
      error = null;
      notifyListeners();
      final hash = preferences!.getString('$updatePrefix.huazhu.hash');
      if (hash == null || !await verifyUpdateFile(_pending!.path, hash)) {
        _pending = null;
        await preferences!.remove('$updatePrefix.huazhu.pending');
        throw const UpdateFailure('安装包校验失败，请重新下载');
      }
      final launched = await channel.invokeMethod<bool>('installUpdate', {
        'path': _pending!.path,
      });
      if (launched != true) {
        throw const UpdateFailure('请允许安装应用后重试');
      }
      phase = UpdatePhase.ready;
      notifyListeners();
      return launched == true;
    } catch (error) {
      _failure(error);
      return false;
    }
  }
}

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../../app/remote_features.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../app/app_edition.dart';
import '../../data/client_data.dart';
import '../../platform/windows_close.dart';
import 'github_update_auth.dart';
import 'github_update_client.dart';
import 'update_models.dart';
import 'update_installer_handshake.dart';

enum UpdatePhase {
  idle,
  checking,
  available,
  downloading,
  ready,
  installing,
  current,
  authorization,
  failed,
}

class WindowsUpdateService extends ChangeNotifier {
  WindowsUpdateService({
    UpdateSource? source,
    GitHubUpdateAuth? auth,
    GitHubUpdateClient? updateClient,
    Directory? cacheDirectory,
  }) : source = source ?? const UpdateSource(test: AppEdition.isTest),
       auth = auth ?? GitHubUpdateAuth(),
       _cacheOverride = cacheDirectory {
    client =
        updateClient ??
        GitHubUpdateClient(source: this.source, accessToken: this.auth.token);
  }
  static final instance = WindowsUpdateService();
  final UpdateSource source;
  final GitHubUpdateAuth auth;
  late final GitHubUpdateClient client;
  UpdateVersion version = UpdateVersion.parse(AppEdition.productVersion, 0);
  String architecture = 'x64';
  UpdatePhase phase = UpdatePhase.idle;
  UpdateRelease? release;
  String? error;
  String? login;
  bool _automatic = true;
  bool get supportsAutomatic =>
      AppEdition.hasUpdateSettings &&
      source.test == AppEdition.isTest &&
      client.source.test == source.test;
  bool get canAutoUpdate =>
      automatic &&
      RemoteFeatures.current.allows(RemoteFeature.automaticUpdates);
  bool get automatic => supportsAutomatic && _automatic;
  set automatic(bool value) => _automatic = value;
  double progress = 0;
  bool _initialized = false;
  Future<void>? _initializing;
  Future<void>? _checking;
  final Directory? _cacheOverride;
  Timer? _timer;
  @protected
  SharedPreferences? preferences;
  Directory? _cache;
  Map<String, dynamic>? _pending;
  @protected
  String get updatePrefix => 'ecjtu.pro.update.${source.channel}';
  bool get busy => [
    UpdatePhase.checking,
    UpdatePhase.downloading,
    UpdatePhase.installing,
  ].contains(phase);
  bool get hasPending => _pending != null;
  bool get automaticChoiceMade =>
      preferences?.containsKey('$updatePrefix.automatic') ?? false;
  String? get offeredVersion =>
      release?.version.version ?? _pending?['version'] as String?;
  String get releaseNotes =>
      release?.notes ?? _pending?['notes'] as String? ?? '';
  String get status => switch (phase) {
    UpdatePhase.idle => '尚未检查更新',
    UpdatePhase.checking => '正在检查更新',
    UpdatePhase.available =>
      '发现新版本 ${release?.version.displayLabel(test: source.test) ?? ''}',
    UpdatePhase.downloading => '正在下载更新 ${(progress * 100).round()}%',
    UpdatePhase.ready => '更新已下载，重启后安装',
    UpdatePhase.installing => '正在准备安装更新',
    UpdatePhase.current => '当前已是最新版本',
    UpdatePhase.authorization => error ?? '请授权 GitHub 以获取测试版更新',
    UpdatePhase.failed => error ?? '更新失败，请重试',
  };

  Future<void> initialize() async {
    if (!supportsAutomatic) return;
    if (useLocalCatalog) {
      if (preferences != null) return;
      preferences = await SharedPreferences.getInstance();
      automatic = preferences!.getBool('$updatePrefix.automatic') ?? true;
      return;
    }
    if (_initializing != null) return _initializing;
    final future = _initialize();
    _initializing = future;
    try {
      await future;
    } finally {
      _initializing = null;
    }
  }

  Future<void> _initialize() async {
    if (_initialized || !Platform.isWindows) return;
    final info = await WindowsClose.channel.invokeMapMethod<String, dynamic>(
      'getVersion',
    );
    if (info == null) throw const UpdateFailure('无法读取当前版本信息');
    if (info['testEdition'] != source.test ||
        (info['edition'] != null && info['edition'] != kEcjtuEdition)) {
      throw const UpdateFailure('当前安装包版本信息不一致，请重新安装');
    }
    version = UpdateVersion.parse(
      info['version'] as String,
      info['build'] as int,
    );
    AppEdition.versionLabel = version.label;
    architecture = info['architecture'] as String;
    preferences = await SharedPreferences.getInstance();
    automatic = preferences!.getBool('$updatePrefix.automatic') ?? true;
    final local = Platform.environment['LOCALAPPDATA'];
    if (local == null) throw const UpdateFailure('无法创建更新目录');
    _cache =
        _cacheOverride ??
        Directory('$local\\HuaZhu Community\\Updates\\${source.channel}');
    await _cache!.create(recursive: true);
    if (source.test) login = await auth.login();
    final raw = preferences!.getString('$updatePrefix.huazhu.pending');
    if (raw != null) {
      try {
        final value = jsonDecode(raw) as Map<String, dynamic>;
        final next = UpdateVersion.parse(
          value['version'] as String,
          value['buildNumber'] as int,
        );
        if (value['repository'] == source.repository &&
            value['architecture'] == architecture &&
            (source.test
                    ? next.compareTo(version)
                    : next.compareProductTo(version)) >
                0 &&
            await _validFile(value)) {
          _pending = value;
          phase = UpdatePhase.ready;
        } else {
          await preferences!.remove('$updatePrefix.huazhu.pending');
        }
      } catch (_) {
        await preferences!.remove('$updatePrefix.huazhu.pending');
      }
    }
    final result = File('${_cache!.path}\\install-result.json');
    if (await result.exists()) {
      try {
        final value =
            jsonDecode((await result.readAsString()).replaceFirst('\uFEFF', ''))
                as Map;
        if (value['success'] != true) {
          phase = UpdatePhase.failed;
          error = '上次更新未完成，请重试';
          _pending = null;
          await preferences!.remove('$updatePrefix.huazhu.pending');
        }
      } catch (_) {
        phase = UpdatePhase.failed;
        error = '上次更新未完成，请重试';
        _pending = null;
        await preferences!.remove('$updatePrefix.huazhu.pending');
      }
      await result.delete();
    }
    _initialized = true;
    notifyListeners();
  }

  Future<bool> applyAtStartup() async {
    if (!canAutoUpdate ||
        _pending == null ||
        (preferences?.getBool('$updatePrefix.huazhu.installSuspended') ?? false))
      return false;
    return install();
  }

  bool _watching = false;
  void startBackgroundChecks() {
    if (!AppEdition.supportsUpdates || !supportsAutomatic || _watching) return;
    _watching = true;
    RemoteFeatures.current.addListener(_onPolicyChange);
    _timer = Timer.periodic(const Duration(minutes: 30), (_) {
      if (canAutoUpdate) unawaited(check(background: true));
    });
  }

  void _onPolicyChange() {
    if (canAutoUpdate && !busy && !hasPending)
      unawaited(check(background: true));
  }

  Future<void> setAutomatic(bool value) async {
    if (!supportsAutomatic) return;
    await initialize();
    automatic = value;
    await preferences!.setBool('$updatePrefix.automatic', value);
    notifyListeners();
    if (canAutoUpdate && !busy && !hasPending) {
      if (release != null) {
        unawaited(download());
      } else {
        unawaited(check(background: true));
      }
    }
  }

  void _failed(Object failure) {
    error = failure is UpdateFailure ? failure.message : '网络连接失败，请稍后重试';
    phase = failure is UpdateFailure && failure.needsAuthorization
        ? UpdatePhase.authorization
        : UpdatePhase.failed;
    notifyListeners();
  }

  Future<void> check({bool background = false}) async {
    if (!supportsAutomatic) return;
    if (background && !canAutoUpdate) return;
    if (_checking != null) return _checking;
    final future = _check(background: background);
    _checking = future;
    try {
      await future;
    } finally {
      _checking = null;
    }
  }

  Future<void> _check({required bool background}) async {
    if (busy || hasPending) return;
    try {
      await initialize();
      if (hasPending || (background && !canAutoUpdate)) return;
      if (background) {
        final last = preferences!.getInt('$updatePrefix.huazhu.lastCheck') ?? 0;
        final elapsed = DateTime.now().millisecondsSinceEpoch - last;
        if (elapsed >= 0 && elapsed < const Duration(hours: 6).inMilliseconds) {
          return;
        }
      }
      phase = UpdatePhase.checking;
      error = null;
      notifyListeners();
      release = useLocalCatalog ? null : await latestRelease();
      phase = release == null ? UpdatePhase.current : UpdatePhase.available;
      notifyListeners();
      if (release != null && canAutoUpdate) await download();
      if (phase == UpdatePhase.current || hasPending) {
        await preferences!.setInt(
          '$updatePrefix.huazhu.lastCheck',
          DateTime.now().millisecondsSinceEpoch,
        );
      } else {
        await preferences!.remove('$updatePrefix.huazhu.lastCheck');
      }
    } catch (failure) {
      _failed(failure);
    }
  }

  @protected
  Future<UpdateRelease?> latestRelease() =>
      client.latest(architecture, version);

  Future<void> download() async {
    if (!supportsAutomatic) return;
    if (busy || release == null || hasPending) return;
    try {
      final selected = release!;
      phase = UpdatePhase.downloading;
      progress = 0;
      notifyListeners();
      final file = File('${_cache!.path}\\${selected.installer.name}');
      var lastNotify = DateTime.now();
      await client.download(selected, file, (received, total) {
        progress = received / total;
        if (DateTime.now().difference(lastNotify).inMilliseconds > 150 ||
            received == total) {
          lastNotify = DateTime.now();
          notifyListeners();
        }
      });
      _pending = {
        'repository': source.repository,
        'architecture': architecture,
        'version': selected.version.version,
        'buildNumber': selected.version.build,
        'asset': selected.installer.name,
        'sha256': selected.sha256,
        'size': selected.installer.size,
        'notes': selected.notes,
      };
      await preferences!.remove('$updatePrefix.huazhu.installSuspended');
      await preferences!.setString(
        '$updatePrefix.huazhu.pending',
        jsonEncode(_pending),
      );
      phase = UpdatePhase.ready;
      notifyListeners();
    } catch (failure) {
      _failed(failure);
    }
  }

  Future<bool> _validFile(Map<String, dynamic> value) async {
    final name = value['asset'] as String;
    if (!validWindowsInstaller(
      name,
      test: source.test,
      architecture: architecture,
      version: UpdateVersion.parse(
        value['version'] as String,
        value['buildNumber'] as int,
      ),
    ))
      return false;
    return verifyUpdateFile(
      '${_cache!.path}\\$name',
      value['sha256'] as String,
      size: value['size'] as int,
    );
  }

  Future<bool> install() async {
    if (!supportsAutomatic) return false;
    if (_pending == null || busy) return false;
    try {
      phase = UpdatePhase.installing;
      notifyListeners();
      if (!await _validFile(_pending!)) {
        _pending = null;
        await preferences!.remove('$updatePrefix.huazhu.pending');
        throw const UpdateFailure('更新包校验失败，请重新检查更新');
      }
      final helper = File('${_cache!.path}\\install-update.ps1');
      await helper.writeAsString(
        await rootBundle.loadString('assets/update/install-update.ps1'),
      );
      final task = File('${_cache!.path}\\install-task.json');
      final acknowledged = File('${_cache!.path}\\install-ready.txt');
      final result = File('${_cache!.path}\\install-result.json');
      if (await acknowledged.exists()) await acknowledged.delete();
      if (await result.exists()) await result.delete();
      final attempt = '${pid}_${DateTime.now().microsecondsSinceEpoch}';
      await task.writeAsString(
        jsonEncode({
          'parentPid': pid,
          'attemptId': attempt,
          'installer': '${_cache!.path}\\${_pending!['asset']}',
          'sha256': _pending!['sha256'],
          'size': _pending!['size'],
          'installDir': File(Platform.resolvedExecutable).parent.path,
          'currentExe': Platform.resolvedExecutable,
          'targetExe': source.test ? 'HuaZhu.Test.exe' : 'HuaZhu.Pro.exe',
          'cacheDir': _cache!.path,
        }),
      );
      final powershell =
          '${Platform.environment['SystemRoot']}\\System32\\WindowsPowerShell\\v1.0\\powershell.exe';
      final helperProcess = await Process.start(powershell, [
        '-NoProfile',
        '-NonInteractive',
        '-WindowStyle',
        'Hidden',
        '-ExecutionPolicy',
        'Bypass',
        '-File',
        helper.path,
        '-TaskFile',
        task.path,
      ], mode: ProcessStartMode.detachedWithStdio);
      // Drain both pipes while this process is alive; the helper records its
      // installation diagnostics independently after the parent exits.
      unawaited(helperProcess.stdout.drain<void>());
      unawaited(helperProcess.stderr.drain<void>());
      // Detached helpers have no exitCode future; their acknowledgement must
      // precede shutting down this process so installation can outlive it.
      if (await waitForUpdateInstaller(
        ready: acknowledged,
        result: result,
        attemptId: attempt,
      )) {
        await WindowsClose.channel.invokeMethod<void>('exit');
        return true;
      }
      throw const UpdateFailure('无法启动更新安装程序，请重试');
    } catch (failure) {
      await preferences?.setBool('$updatePrefix.huazhu.installSuspended', true);
      _failed(failure);
      return false;
    }
  }

  Future<void> authorizationChanged() async {
    if (!supportsAutomatic) return;
    login = await auth.login();
    phase = hasPending ? UpdatePhase.ready : UpdatePhase.idle;
    error = null;
    notifyListeners();
    if (!hasPending) await check();
  }

  @override
  void dispose() {
    if (_watching) RemoteFeatures.current.removeListener(_onPolicyChange);
    _timer?.cancel();
    super.dispose();
  }
}

import '../data/client_data.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import '../features/update/github_update_client.dart';
import '../features/update/update_models.dart';
import '../features/workbench/notices_calendar_body.dart';
import '../platform/windows_close.dart';
import '../widgets/ecjtu_dialog.dart';
import 'app_edition.dart';
import 'business_updates.dart';
import 'notice_document.dart';
import 'notice_keys.dart';
import 'remote_features.dart';
import 'remote_notice_source.dart';
import 'remote_notice_audience.dart';

class RemoteNotices {
  static const source = RemoteNoticeSource(
    AppEdition.channel,
    edition: kEcjtuEdition,
  );
  static Future<Map<String, dynamic>?>? _pending;
  static final _elapsed = Stopwatch();
  static Timer? _poll;
  static AppLifecycleListener? _lifecycle;

  static Future<void> restoreFeatures() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      RemoteFeatures.current.restore(prefs);
      BusinessUpdates.restore(prefs);
    } on Object {
      // Preferences may be unavailable before the first successful sync.
    }
  }

  static Future<Map<String, dynamic>?> start() {
    if (useLocalCatalog) return Future.value(null);
    if (_lifecycle == null) RemoteFeatures.current.addListener(_reschedule);
    _lifecycle ??= AppLifecycleListener(
      onResume: () {
        RemoteFeatures.current.reevaluate();
        final interval = RemoteFeatures.current.hasIncident
            ? const Duration(minutes: 1)
            : const Duration(minutes: 5);
        if (_elapsed.elapsed >= interval) unawaited(_refresh());
      },
    );
    return _refresh();
  }

  static void _reschedule() {
    if (_pending != null) return;
    _poll?.cancel();
    final interval = RemoteFeatures.current.hasIncident
        ? const Duration(minutes: 3)
        : const Duration(minutes: 15);
    _poll = Timer(interval - _elapsed.elapsed, _refresh);
  }

  static Future<Map<String, dynamic>?> _refresh() {
    if (_pending != null) return _pending!;
    _poll?.cancel();
    _elapsed
      ..reset()
      ..start();
    if (AppEdition.isPro) unawaited(BusinessUpdates.refresh());
    return _pending = fetchAtStartup(features: RemoteFeatures.current)
        .catchError((Object _) => null)
        .whenComplete(() {
          _pending = null;
          _reschedule();
        });
  }

  static Future<Map<String, dynamic>?> fetchAtStartup({
    RemoteFeatures? features,
    RemoteNoticeSource noticeSource = source,
    GitHubUpdateClient? updateClient,
    String signer = noticeSigner,
  }) async {
    final preferences = await SharedPreferences.getInstance();
    final active =
        features ??
        RemoteFeatures(
          RemoteNoticeContext(
            channel: noticeSource.channel,
            edition: noticeSource.edition,
            platform: Platform.operatingSystem,
            version: '0.0.0',
            build: 0,
          ),
        );
    final client =
        updateClient ??
        GitHubUpdateClient(source: const UpdateSource(test: false));
    try {
      if (active.source.scope != noticeSource.scope) return null;
      if (active.document == null) active.restore(preferences, signer: signer);
      final bytes = await client.noticeAsset(
        tag: noticeSource.tag,
        signedOnly: (active.document?.timestamp ?? 0) > 0,
      );
      if (bytes != null && base64Encode(bytes) != active.document?.encoded) {
        final doc = NoticeDocument.open(noticeSource, bytes, signer: signer);
        await active.receive(doc, preferences);
      }
    } on Object {
      // A failed refresh leaves the previously authenticated document active.
    } finally {
      client.close();
      if (features == null) active.dispose();
    }
    return active.document?.config;
  }

  static Future<void> showAtStartup(
    Future<Map<String, dynamic>?> pending, {
    Set<String> enabledFeatures = const {},
  }) async {
    final config = await pending;
    if (config == null) return;
    final preferences = await SharedPreferences.getInstance();
    BuildContext? context;
    for (var i = 0; i < 80; i++) {
      final candidate = WindowsClose.navigatorKey.currentContext;
      if (candidate != null &&
          candidate.mounted &&
          !WindowsClose.startupCoverVisible.value) {
        context = candidate;
        break;
      }
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    if (context == null) return;
    final versionParts = AppEdition.versionLabel.split('+');
    final audienceContext = RemoteNoticeContext(
      version: versionParts.first,
      build: int.tryParse(versionParts.length > 1 ? versionParts[1] : '') ?? 0,
      platform: Platform.operatingSystem,
      channel: source.channel,
      edition: kEcjtuEdition,
      locale: Platform.localeName,
      testRevision: AppEdition.isTest ? AppEdition.testRevision : 0,
      enabledFeatures: enabledFeatures,
      features: {
        'calendar',
        'schedule',
        'exams',
        'retakes',
        'experiments',
        'scores',
        'smartWork',
        'communications',
        'ai',
        'smallClassQuery',
        if (Platform.isWindows) 'detachedBrowser',
        if (Platform.isAndroid || Platform.isIOS) 'mobileLayout',
        if (AppEdition.supportsUpdates &&
            (Platform.isAndroid || Platform.isWindows))
          'updates',
      },
    );
    for (final raw in [
      ...config['notices'] as List,
      ...?config['targetedNotices'] as List?,
    ]) {
      final item = raw as Map<String, dynamic>;
      if (item['enabled'] == false || item['id'] == 'startup-test-20261005-1')
        continue;
      if (item.containsKey('audience') &&
          !RemoteNoticeAudience.matches(item['audience'], audienceContext))
        continue;
      final channels = item['channels'] as List?;
      if (channels != null && !channels.contains(source.channel)) continue;
      final platforms = item['platforms'] as List?;
      if (platforms != null && !platforms.contains(audienceContext.platform))
        continue;
      final version = AppEdition.versionLabel.split('+').first;
      if (item['versions'] is List &&
          !(item['versions'] as List).contains(version))
        continue;
      final now = DateTime.now().toUtc();
      if (item['startsAt'] != null &&
          now.isBefore(DateTime.parse(item['startsAt'] as String)))
        continue;
      if (item['endsAt'] != null &&
          !now.isBefore(DateTime.parse(item['endsAt'] as String)))
        continue;
      final id = item['id'] as String;
      final locked = item['closeAfterSeconds'] == null;
      final seenKey = source.seenKey(id);
      if (!locked &&
          item['frequency'] == 'once' &&
          preferences.getBool(seenKey) == true)
        continue;
      if (!context.mounted) return;
      final closed = await showEcjtuDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _RemoteNoticeDialog(item: item),
      );
      if (closed != false && !locked) await preferences.setBool(seenKey, true);
    }
  }
}

class _RemoteNoticeDialog extends StatefulWidget {
  const _RemoteNoticeDialog({required this.item});
  final Map<String, dynamic> item;
  @override
  State<_RemoteNoticeDialog> createState() => _RemoteNoticeDialogState();
}

class _RemoteNoticeDialogState extends State<_RemoteNoticeDialog> {
  Timer? _timer;
  late DateTime _unlockAt;
  late int _remaining;
  final _client = http.Client();
  final Map<Uri, Future<Uint8List>> _assets = {};
  bool get _permanent => widget.item['closeAfterSeconds'] == null;
  bool get _locked => _permanent || _remaining > 0;
  @override
  void initState() {
    super.initState();
    _remaining = widget.item['closeAfterSeconds'] as int? ?? 0;
    _unlockAt = DateTime.now().add(Duration(seconds: _remaining));
    if (!_permanent && _remaining > 0)
      _timer = Timer.periodic(const Duration(milliseconds: 250), (timer) {
        if (!mounted) return;
        setState(
          () => _remaining =
              ((_unlockAt.difference(DateTime.now()).inMilliseconds + 999) ~/
                      1000)
                  .clamp(0, 86400),
        );
        if (_remaining == 0) timer.cancel();
      });
  }

  Future<Uint8List> _loadAsset(Uri uri) => _assets.putIfAbsent(uri, () async {
    if (uri.scheme != 'https' || uri.userInfo.isNotEmpty)
      throw const FormatException('Asset URL');
    final response = await _client
        .send(http.Request('GET', uri))
        .timeout(const Duration(seconds: 20));
    if (response.statusCode != 200)
      throw const FormatException('Asset response');
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in response.stream.timeout(
      const Duration(seconds: 20),
    )) {
      bytes.add(chunk);
      if (bytes.length > 20 * 1024 * 1024)
        throw const FormatException('Asset size');
    }
    return bytes.takeBytes();
  });
  @override
  void dispose() {
    _timer?.cancel();
    _client.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_locked,
    child: EcjtuDialog(
      maxWidth: 840,
      showCloseButton: !_locked,
      onClose: () => Navigator.of(context).pop(true),
      title: Text(widget.item['title'] as String),
      content: NoticeBody(
        onTapUrl: (value) async {
          final uri = Uri.tryParse(value);
          if (uri == null || !['http', 'https'].contains(uri.scheme))
            return true;
          await launchUrl(uri, mode: LaunchMode.externalApplication);
          return true;
        },
        content: widget.item['content'] as String,
        baseUrl: Uri.https('github.com', '/ADCharles/HuaZhu/'),
        loadAsset: _loadAsset,
      ),
      actions: _permanent
          ? const []
          : [
              EcjtuDialogAction(
                label: _remaining > 0 ? '知道了（$_remaining 秒）' : '知道了',
                onPressed: _locked
                    ? null
                    : () => Navigator.of(context).pop(true),
              ),
            ],
    ),
  );
}

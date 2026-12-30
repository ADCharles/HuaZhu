import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'app_edition.dart';
import 'notice_document.dart';
import 'notice_keys.dart';
import 'release_bulletins.dart';
import 'remote_feature_policy.dart';
import 'remote_notice_audience.dart';
import 'remote_notice_source.dart';

export 'remote_feature_policy.dart'
    show RemoteFeature, ServiceNotice, ServiceState;

class RemoteFeatures extends ChangeNotifier {
  RemoteFeatures(this.context, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  static final current = RemoteFeatures(_appContext());
  final RemoteNoticeContext context;
  final DateTime Function() _clock;
  RemoteFeaturePolicy? _policy;
  Set<RemoteFeature> _disabled = const {};
  Set<RemoteFeature> get disabled => _disabled;
  bool get hasIncident =>
      _disabled.isNotEmpty ||
      _statuses.values.any((s) => s.state == ServiceState.degraded);
  Timer? _boundary;
  RemoteNoticeSource get source =>
      RemoteNoticeSource(context.channel, edition: context.edition);
  NoticeDocument? _current;
  NoticeDocument? get document => _current;
  ReleaseBulletins _bulletins = ReleaseBulletins.empty;
  ReleaseBulletins get bulletins => _bulletins;

  bool allows(RemoteFeature feature) => !_disabled.contains(feature);
  Map<RemoteFeature, String> _messages = const {};
  Map<String, String> _prompts = const {};
  Map<RemoteFeature, ServiceNotice> _statuses = const {};
  Map<RemoteFeature, String> _notes = const {};
  ServiceNotice? status(RemoteFeature feature) => _statuses[feature];
  String? note(RemoteFeature feature) => _notes[feature];
  String description(RemoteFeature feature) =>
      _messages[feature] ?? '${feature.label}暂不可用';
  String guidance(String mode) => _prompts[mode] ?? '';
  int _generation = 0;
  int get generation => _generation;

  static bool get chat => current.allows(RemoteFeature.aiChat);
  static bool get agent => current.allows(RemoteFeature.aiAgent);
  static bool get tools => current.allows(RemoteFeature.aiTools);
  static bool get browser => current.allows(RemoteFeature.aiBrowser);
  static bool get connection => current.allows(RemoteFeature.aiConnection);
  static bool get preview => current.allows(RemoteFeature.noticePreview);
  static bool get pdf => current.allows(RemoteFeature.noticePdf);
  static bool get attachments =>
      current.allows(RemoteFeature.noticeAttachments);

  static RemoteNoticeContext _appContext() {
    final parts = AppEdition.versionLabel.split('+');
    return RemoteNoticeContext(
      version: parts.first,
      build: int.tryParse(parts.last) ?? 0,
      platform: Platform.operatingSystem,
      channel: AppEdition.channel,
      edition: kEcjtuEdition,
      testRevision: AppEdition.isTest ? AppEdition.testRevision : 0,
    );
  }

  void restore(SharedPreferences prefs, {String signer = noticeSigner}) {
    try {
      final raw = prefs.getString(source.cacheKey);
      if (raw != null && raw.length < 360000) {
        _receive(
          NoticeDocument.open(source, base64Decode(raw), signer: signer),
        );
      }
    } on Object {
      // Invalid or modified caches are never used for controls.
    }
  }

  bool _receive(NoticeDocument doc) {
    if (doc.source.scope != source.scope ||
        (_current != null && !doc.canReplace(_current!)))
      return false;
    final changed = jsonEncode(_current?.config['releaseNotes']) !=
        jsonEncode(doc.config['releaseNotes']);
    _current = doc;
    if (changed) _bulletins = ReleaseBulletins.parse(doc.config['releaseNotes']);
    final before = _generation;
    final raw = doc.config['featurePolicy'];
    if (raw != null) _accept(raw);
    if (changed && before == _generation) notifyListeners();
    return true;
  }

  Future<void> receive(NoticeDocument doc, SharedPreferences prefs) async {
    if (!_receive(doc)) return;
    if (prefs.getString(source.cacheKey) != doc.encoded)
      await prefs.setString(source.cacheKey, doc.encoded);
  }

  @visibleForTesting
  Future<void> apply(Object? raw, SharedPreferences prefs) async {
    if (raw != null) _accept(raw);
  }

  bool _accept(Object? raw) {
    final RemoteFeaturePolicy next;
    try {
      next = RemoteFeaturePolicy.parse(raw);
    } on FormatException {
      return false;
    }
    if (next.revision <= (_policy?.revision ?? 0)) return false;
    _policy = next;
    reevaluate();
    return true;
  }

  void reevaluate() {
    _boundary?.cancel();
    final policy = _policy;
    if (policy == null) return;
    final now = _clock().toUtc();
    final state = policy.evaluate(context, now);
    if (state.next case final next?) {
      final delay = next.difference(now);
      const limit = Duration(hours: 12);
      _boundary = Timer(delay > limit ? limit : delay, reevaluate);
    }
    if (setEquals(_disabled, state.disabled) &&
        mapEquals(_messages, state.messages) &&
        mapEquals(_prompts, state.prompts) &&
        mapEquals(_statuses, state.statuses) &&
        mapEquals(_notes, state.notes))
      return;
    _statuses = state.statuses;
    _notes = state.notes;
    _messages = state.messages;
    _prompts = state.prompts;
    _disabled = state.disabled;
    _generation++;
    notifyListeners();
  }

  @override
  void dispose() {
    _boundary?.cancel();
    super.dispose();
  }
}

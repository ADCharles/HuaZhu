import 'business_routes.dart';
import '../features/update/update_sources.dart';
import '../data/client_data.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:shared_preferences/shared_preferences.dart';

import '../features/update/github_update_client.dart';
import '../features/arrangement/arrangement_rules.dart';
import '../features/arrangement/score_rules.dart';
import '../features/update/update_models.dart';
import '../features/workbench/smart_work_rules.dart';
import '../features/workbench/notice_aliases.dart';
import 'app_edition.dart';
import 'business_manifest.dart';
import 'business_layout.dart';
import 'notice_document.dart';
import 'notice_keys.dart';
import 'remote_features.dart';
import 'remote_notice_source.dart';

/// A single preference contains both generations. A crash cannot swap the
/// active revision without the authenticated bytes needed to restore it.
final class BusinessFeed {
  BusinessFeed({
    required this.version,
    required this.channel,
    required this.preferences,
    this.signer = noticeSigner,
  });
  final SharedPreferences preferences;
  final UpdateVersion version;
  final String channel, signer;
  static const cacheKey = 'huazhu.stable.business.v1';
  ({NoticeDocument doc, BusinessManifest manifest})? _active;
  SmartWorkRules get smartWork =>
      _active?.manifest.rules ?? SmartWorkRules.defaults;
  UpdateSources get sources =>
      _active?.manifest.sources ?? UpdateSources.defaults;
  BusinessRoutes get routes =>
      _active?.manifest.routes ?? BusinessRoutes.defaults;
  int get revision => _active?.manifest.revision ?? 0;
  ScoreRules get scores => _active?.manifest.scores ?? ScoreRules.defaults;
  NoticeAliases get noticeData =>
      _active?.manifest.noticeData ?? NoticeAliases.defaults;
  ArrangementRules get arrangements =>
      _active?.manifest.arrangements ?? ArrangementRules.defaults;
  BusinessLayouts get layouts =>
      _active?.manifest.layouts ?? BusinessLayouts.defaults;

  ({NoticeDocument doc, BusinessManifest manifest}) _read(Uint8List data) {
    final doc = NoticeDocument.open(
      const RemoteNoticeSource('stable'),
      data,
      signer: signer,
      business: true,
    );
    final manifest = BusinessManifest.parse(doc.config);
    if (!manifest.supports(version)) {
      throw const FormatException('Incompatible host');
    }
    return (doc: doc, manifest: manifest);
  }

  void restore() {
    if (channel != 'stable') return;
    final generations = preferences.get(cacheKey);
    if (generations is! List) return;
    for (final encoded in generations.take(2)) {
      try {
        if (encoded is! String || encoded.length > 350208) continue;
        final candidate = _read(base64Decode(encoded));
        if (candidate.manifest.revision > revision) _active = candidate;
      } on Object {
        continue;
      }
    }
  }

  Future<bool>? _pending;
  Future<bool> refresh({
    required Future<Uint8List> Function() primary,
    Future<Uint8List> Function()? mirror,
    required bool Function() allowed,
  }) {
    if (channel != 'stable' || !allowed()) return Future.value(false);
    return _pending ??= _refresh(
      primary,
      mirror,
      allowed,
    ).whenComplete(() => _pending = null);
  }

  Future<bool> _refresh(
    Future<Uint8List> Function() primary,
    Future<Uint8List> Function()? mirror,
    bool Function() allowed,
  ) async {
    for (final origin in sources.hotfix) {
      final load = origin == UpdateOrigin.cnb ? mirror : primary;
      if (load == null) continue;
      if (!allowed()) return false;
      try {
        final wire = await load();
        if (!allowed()) return false;
        final previous = _active?.doc;
        if (wire.isEmpty || wire.length > 262656) continue;
        if (previous != null && base64Encode(wire) == previous.encoded) {
          return true;
        }
        final candidate = _read(wire);
        if (candidate.manifest.revision <= revision ||
            candidate.doc.timestamp <= (previous?.timestamp ?? 0)) {
          continue;
        }
        // SharedPreferences updates its in-memory cache before the platform
        // write completes. Restore it as well if persistence is interrupted.
        final backup = preferences.get(cacheKey);
        try {
          final saved = await preferences.setStringList(cacheKey, [
            candidate.doc.encoded,
            ?previous?.encoded,
          ]);
          if (!saved || !allowed()) throw StateError('Update interrupted');
        } on Object {
          if (backup is List && backup.every((e) => e is String)) {
            await preferences.setStringList(cacheKey, backup.cast<String>());
          } else {
            await preferences.remove(cacheKey);
          }
          return false;
        }
        _active = candidate;
        return true;
      } on Object {
        continue;
      }
    }
    return false;
  }
}

abstract final class BusinessUpdates {
  static BusinessFeed? _feed;
  static final _last = Stopwatch();
  static BusinessRoutes get routes => _feed?.routes ?? BusinessRoutes.defaults;
  static ScoreRules get scores => _feed?.scores ?? ScoreRules.defaults;
  static NoticeAliases get noticeData =>
      _feed?.noticeData ?? NoticeAliases.defaults;
  static ArrangementRules get arrangements =>
      _feed?.arrangements ?? ArrangementRules.defaults;
  static BusinessPageLayout layout(String page) =>
      _feed?.layouts[page] ?? BusinessPageLayout.defaults;
  static SmartWorkRules get smartWork =>
      _feed?.smartWork ?? SmartWorkRules.defaults;

  static void restore(SharedPreferences prefs) {
    if (!AppEdition.isPro || useLocalCatalog) return;
    final parts = AppEdition.versionLabel.split('+');
    _feed = BusinessFeed(
      version: UpdateVersion.parse(parts.first, 0),
      channel: AppEdition.channel,
      preferences: prefs,
    )..restore();
    UpdateSources.current = _feed!.sources;
  }

  static Future<void> refresh() async {
    final feed = _feed;
    if (!AppEdition.isPro ||
        feed == null ||
        (_last.isRunning && _last.elapsed < const Duration(minutes: 15))) {
      return;
    }
    bool allowed() =>
        identical(_feed, feed) &&
        RemoteFeatures.current.allows(RemoteFeature.automaticUpdates) &&
        feed.preferences.get(
              Platform.isAndroid
                  ? 'ecjtu.pro.android.update.stable.automatic'
                  : 'ecjtu.pro.update.stable.automatic',
            ) !=
            false;
    if (!allowed()) return;
    _last
      ..reset()
      ..start();
    final client = GitHubUpdateClient(source: const UpdateSource(test: false));
    try {
      await feed.refresh(
        primary: () => client.businessAsset(),
        mirror: client.hasMirror
            ? () => client.businessAsset(mirror: true)
            : null,
        allowed: allowed,
      );
      UpdateSources.current = feed.sources;
    } finally {
      client.close();
    }
  }
}

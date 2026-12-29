import 'package:flutter/foundation.dart';
import 'release_bulletins.dart';
import 'remote_feature_policy.dart';

export 'remote_feature_policy.dart' show RemoteFeature, ServiceNotice, ServiceState;

class RemoteFeatures extends ChangeNotifier {
  static final current = RemoteFeatures();
  final Map<RemoteFeature, ServiceNotice> _notices = {};
  final bulletins = ReleaseBulletins.empty;
  ServiceNotice? status(RemoteFeature feature) => _notices[feature];
  String? note(RemoteFeature feature) => status(feature)?.message;
  bool allows(RemoteFeature feature) => switch (status(feature)?.state) {
    ServiceState.outage || ServiceState.maintenance => false,
    _ => true,
  };
  String description(RemoteFeature feature) => note(feature) ?? '${feature.label}暂不可用';

  static bool get chat => current.allows(RemoteFeature.aiChat);
  static bool get agent => current.allows(RemoteFeature.aiAgent);
  static bool get tools => current.allows(RemoteFeature.aiTools);
  static bool get browser => current.allows(RemoteFeature.aiBrowser);
  static bool get connection => current.allows(RemoteFeature.aiConnection);
  static bool get preview => current.allows(RemoteFeature.noticePreview);
  static bool get pdf => current.allows(RemoteFeature.noticePdf);
  static bool get attachments =>
      current.allows(RemoteFeature.noticeAttachments);

}

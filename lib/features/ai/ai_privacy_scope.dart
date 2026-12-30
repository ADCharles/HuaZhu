import 'dart:async';

import 'ai_privacy.dart';

class AiPrivacyScope {
  static final Object _key = Object();
  static AiPrivacyPolicy? get current => Zone.current[_key] as AiPrivacyPolicy?;

  static T run<T>(AiPrivacyPolicy policy, T Function() body) =>
      runZoned(body, zoneValues: {_key: policy});
}

import 'dart:async';

import 'ai_network_attribution.dart';
import 'ai_school_chat_request_policy.dart';

class AiNativeNetwork {
  static AiNetworkAttribution? attribution;

  static Future<T> run<T>(
    String feature,
    FutureOr<T> Function() operation,
  ) async {
    final network = attribution;
    if (network == null) return operation();
    return network.protect(operation, feature: feature);
  }

  static Future<T> navigate<T>(
    String feature,
    Uri uri,
    FutureOr<T> Function() dispatch,
  ) => run(feature, () async {
    await attribution?.beforeNavigation(feature, uri);
    return dispatch();
  });

  static Future<T> runChat<T>(FutureOr<T> Function() operation) =>
      run('messages', () => AiSchoolChatRequestPolicy.run(operation));

  static Future<T> dispatchChat<T>(FutureOr<T> Function() dispatch) =>
      runChat(() {
        attribution?.scope.validateFreeRequest();
        return dispatch();
      });
}

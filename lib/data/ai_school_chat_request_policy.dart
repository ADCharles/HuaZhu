import 'dart:async';

import 'app_models.dart';

class AiSchoolChatRequestPolicy {
  static final Object _chatKey = Object();
  static bool get isChatOperation => Zone.current[_chatKey] == true;

  static Future<T> run<T>(FutureOr<T> Function() operation) =>
      runZoned(() => Future<T>.sync(operation), zoneValues: {_chatKey: true});

  static bool isPortalRequest(Uri uri, SessionPartition? partition) =>
      partition == SessionPartition.mobilePortal &&
      {'http', 'https'}.contains(uri.scheme) &&
      uri.host.toLowerCase() == 'campus.invalid' &&
      uri.path == '/sample/0280ca3447';

  static bool isContactRequest(Uri uri, SessionPartition? partition) {
    if (!isPortalRequest(uri, partition)) return false;
    final query = uri.queryParameters;
    return switch ((query['m'], query['a'])) {
      ('orginfo', 'getOrgInfo') => query['auth_type'] != '5',
      ('authority', 'searchAuthorityInfo') => true,
      ('orginfo', 'getUserInfo') => (query['otheraid'] ?? '').isNotEmpty,
      _ => false,
    };
  }

  static bool isFreeRequest(
    Uri uri,
    SessionPartition? partition, {
    String method = 'GET',
  }) {
    if (method == 'GET' && isContactRequest(uri, partition)) return true;
    if (!isChatOperation || !isPortalRequest(uri, partition)) return false;
    // These session calls supply easep/jid to the chat SDK. Notice APIs share
    // the same router, so a chat zone alone cannot exempt a request.
    return {'GET', 'POST'}.contains(method) &&
        const {
          ('user', 'userLogin'),
          ('user', 'checkVerifyImageCode'),
          ('confInfo', 'getSchoolInfo'),
        }.contains((uri.queryParameters['m'], uri.queryParameters['a']));
  }
}

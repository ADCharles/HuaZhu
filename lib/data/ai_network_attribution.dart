import 'dart:async';
import 'dart:io';

import '../features/ai/ai_network_quota.dart';
import 'app_models.dart';
import 'ai_calendar_request_policy.dart';
import 'ai_notice_request_policy.dart';
import 'ai_school_chat_request_policy.dart';

class AiNetworkAttribution {
  AiNetworkAttribution(this.scope);
  final AiNetworkScope scope;
  AiNetworkTicket? _pageTicket;
  Set<String> _pageFeatures = const {};

  void bindPage({Iterable<String>? features}) {
    _pageTicket = scope.capture();
    _pageFeatures =
        features?.toSet() ?? _relatedFeatures(_pageTicket?.featureId);
  }

  void manualInteraction() {
    _pageTicket = null;
    _pageFeatures = const {};
  }

  Future<T> protect<T>(FutureOr<T> Function() operation, {String? feature}) =>
      scope.reenter(
        AiNetworkScope.isManualOperation
            ? null
            : scope.capture() ??
                  (feature == null || _pageFeatures.contains(feature)
                      ? _pageTicket
                      : null),
        operation,
      );

  static Set<String> _relatedFeatures(String? feature) =>
      switch (feature?.split('.').first) {
        'calendar' => {
          'calendar',
          'academic_session',
          'authentication',
          'mobile_session',
        },
        'scores' => {
          'scores',
          'scoreDetails',
          'academic_session',
          'authentication',
          'mobile_session',
        },
        'curriculum' => {
          'curriculum',
          'academic_session',
          'authentication',
          'mobile_session',
        },
        'schedule' => {
          'schedule',
          'exams',
          'experiments',
          'classrooms',
          'academic_session',
          'authentication',
          'mobile_session',
        },
        'smart_work' || 'leave' => {
          'smart_work',
          'notice_assets',
          'authentication',
          'mobile_session',
        },
        'notices' => {
          'notices',
          'calendar',
          'notice_assets',
          'authentication',
          'mobile_session',
        },
        'mobile_apps' => {'mobile_apps', 'mobile_session', 'authentication'},
        'enhancements' => {
          'electricity',
          'campus_network',
          'smart_work',
          'mobile_session',
          'authentication',
        },
        'messages' => {
          'messages',
          'contacts',
          'notice_assets',
          'mobile_session',
          'authentication',
        },
        _ => {},
      };

  Future<void> beforeRequest(
    String feature, {
    Uri? uri,
    SessionPartition? partition,
    String method = 'GET',
  }) {
    if (AiNetworkScope.isLocalRead)
      return scope.beforeRequest(featureId: feature);
    if (uri != null &&
        (!isRemoteUri(uri) ||
            AiSchoolChatRequestPolicy.isFreeRequest(
              uri,
              partition,
              method: method,
            ))) {
      scope.validateFreeRequest();
      return Future.value();
    }
    if (AiNoticeRequestPolicy.isSearch) {
      scope.validateFreeRequest();
      return Future.value();
    }
    final date = AiCalendarRequestPolicy.currentDate;
    if (date != null && AiCalendarRequestPolicy.isNearby(date)) {
      scope.validateFreeRequest();
      return Future.value();
    }
    return scope.beforeRequest(featureId: date == null ? feature : 'calendar');
  }

  // Legacy preparation callers have no evidence of a network dispatch yet.
  Future<void> reserveNative(String feature) =>
      protect(() {}, feature: feature);

  Future<void> beforeNavigation(String feature, Uri uri) => protect(() {
    if (!isRemoteUri(uri)) return Future<void>.value();
    final date = AiCalendarRequestPolicy.currentDate;
    if (AiNoticeRequestPolicy.isSearch ||
        (date != null && AiCalendarRequestPolicy.isNearby(date))) {
      scope.validateFreeRequest();
      return Future<void>.value();
    }
    return scope.beforeRequest(featureId: date == null ? feature : 'calendar');
  }, feature: feature);

  static bool isRemoteUri(Uri uri) {
    if (!{'http', 'https'}.contains(uri.scheme) || uri.host.isEmpty)
      return false;
    final host = uri.host.toLowerCase();
    if (host == 'localhost' || host.endsWith('.localhost')) return false;
    return InternetAddress.tryParse(host)?.isLoopback != true;
  }

  static String featureFor(Uri uri, SessionPartition partition) {
    final path = uri.path.toLowerCase();
    final host = uri.host.toLowerCase();
    if (AiSchoolChatRequestPolicy.isPortalRequest(uri, partition)) {
      if (AiSchoolChatRequestPolicy.isContactRequest(uri, partition)) {
        return 'contacts';
      }
      final query = uri.queryParameters;
      if (query['m'] == 'notice' ||
          const {
            'reSendMsgInfo',
            'getMsgInfo',
            'setMsgReadState',
            'sendAuthMsgInfo',
            'getUsrAuthority',
          }.contains(query['a'])) {
        return 'messages';
      }
    }
    if (path.contains('detailscore')) return 'scoreDetails';
    if (path.contains('scoreque')) {
      return 'scores';
    }
    if (path.contains('eduscheme') || path.contains('credit'))
      return 'curriculum';
    if (path.contains('experiment')) return 'experiments';
    if (path.contains('stubkexam')) return 'retakes';
    if (path.contains('exam')) return 'exams';
    if (path.contains('otherqueryservlet') &&
        uri.queryParameters['type'] == '1') {
      return 'classrooms';
    }
    if (path.contains('weekcalendar') ||
        path.contains('otherqueryservlet') ||
        path.contains('/jdxl') ||
        path.contains('calendar'))
      return 'calendar';
    if (path.contains('kongclass') || path.contains('classroom'))
      return 'classrooms';
    if (path.contains('schedule') || path.contains('xkstu_')) return 'schedule';
    if (host.startsWith('zhxg') || partition == SessionPartition.smartWork)
      return 'smart_work';
    if (path.contains('/notice') || path.contains('/pim')) return 'notices';
    if (path.contains('msg') || path.contains('message')) return 'messages';
    if (host.startsWith('ecard') || path.contains('electricity'))
      return 'electricity';
    if (path.contains('opening') || path.contains('apphome'))
      return 'mobile_apps';
    if (partition == SessionPartition.jwxt) return 'academic_session';
    if (host.startsWith('mobile')) return 'mobile_session';
    if (host.contains('login') ||
        path.contains('cas/') ||
        path.contains('oauth'))
      return 'authentication';
    return 'campus_network';
  }
}

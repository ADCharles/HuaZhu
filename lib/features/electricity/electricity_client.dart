import 'dart:convert';
import 'dart:math';

import '../../data/app_models.dart';
import '../../data/school_http_client.dart';
import '../../data/service_contract.dart';
import '../../data/session_store.dart';
import '../mobile_apps/mobile_application_directory_client.dart';
import '../web/web_page_request.dart';
import 'electricity_crypto.dart';
import 'electricity_models.dart';

typedef MobilePortalSessionEnsurer =
    Future<AccountIdentity> Function(String studentId, {bool force});

class ElectricityClient {
  ElectricityClient({
    required this.http,
    required this.sessions,
    required this.directory,
    required this.ensureMobileSession,
  });

  final SchoolHttpClient http;
  final SessionStore sessions;
  final MobileApplicationDirectoryClient directory;
  final MobilePortalSessionEnsurer ensureMobileSession;
  final Random _random = Random.secure();


  static const iosWechatReturnScheme = 'campus.invalid';




  Future<ElectricityRechargeState> loadState({
    required String studentId,
    Map<String, String> selectedValues = const <String, String>{},
  }) => throw StateError('暂无本地数据');

  Future<ElectricityPaymentResult> createPayment({
    required String studentId,
    required Map<String, String> location,
    required String amount,
    required String payCode,
    bool iosAppReturn = false,
  }) => throw StateError('暂无本地数据');

  Future<ElectricityPaymentStatus> paymentStatus({
    required String studentId,
    required String payCode,
    required String partnerJourno,
  }) => throw StateError('暂无本地数据');
























































}





const _alipayUserAgent =
    'Mozilla/5.0 (Linux; Android 15; Mobile) AppleWebKit/537.36 '
    '(KHTML, like Gecko) Chrome/151.0.0.0 Mobile Safari/537.36';

String buildAlipayCashierUrl(Map<String, String> parameters) => '';

extension on String? {
  bool get isNullOrEmpty => this == null || this!.isEmpty;
}

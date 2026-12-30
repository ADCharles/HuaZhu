import 'dart:convert';
import 'dart:math';

import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import '../../data/app_models.dart';
import '../../data/service_contract.dart';
import 'web_page_request.dart';

class BrowserLogin {
  BrowserLogin._();

  static bool isCasLogin(Uri url) => false;

  static String cefInstallSource(Uri url, String token, {required bool authorize}) => '';

  static String cefResultSource(String token, {String? account, String? password, String? error}) => '';

  static Future<void> install({
    required InAppWebViewController controller,
    required Uri url,
    required AccountIdentity account,
    required bool Function() isCurrent,
    required Future<bool> Function() enabled,
    required Future<String?> Function(AuthMode mode) password,
    required Future<WebPageRequest> Function() academicAuthorization,
    required Future<bool> Function(
      WebPageRequest request,
      Future<bool> Function() stillCurrent,
    )
    navigate,
  }) => Future.value();

}

import 'dart:convert';
import 'dart:typed_data';

import 'package:html/parser.dart' as html_parser;

import '../../data/app_models.dart';
import '../../data/school_http_client.dart';
import '../../data/service_contract.dart';
import '../../data/session_store.dart';
import 'authentication_copy.dart';
import 'jwxt_password_cipher.dart';

class CaptchaChallenge {
  const CaptchaChallenge({required this.bytes, required this.contentType});

  final Uint8List bytes;
  final String contentType;
}

enum JwxtLoginStatus {
  success,
  needsCaptcha,
  passwordResetRequired,
  captchaFailed,
  authenticationFailed,
}

class JwxtLoginResult {
  const JwxtLoginResult({
    required this.status,
    required this.message,
    this.identity,
  });

  final JwxtLoginStatus status;
  final String message;
  final AccountIdentity? identity;

  bool get isSuccess => status == JwxtLoginStatus.success;
}

class JwxtAuthenticationClient {
  JwxtAuthenticationClient({
    required this.http,
    required this.sessions,
    this.onVerifyStart,
    this.onVerifyEnd,
  });

  final SchoolHttpClient http;
  final SessionStore sessions;
  final void Function()? onVerifyStart;
  final void Function()? onVerifyEnd;

  Future<CaptchaChallenge> prepare(String studentId) => throw StateError('暂无本地数据');

  Future<JwxtLoginResult> submit({
    required String studentId,
    required String encodedPassword,
    required String captcha,
  }) => throw StateError('暂无本地数据');

  Future<JwxtLoginResult> submitPassword({
    required String studentId,
    required String password,
    required String captcha,
  }) => throw StateError('暂无本地数据');

  Future<JwxtLoginResult> verifySession(String studentId) => throw StateError('暂无本地数据');

}

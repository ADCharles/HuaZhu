import '../../data/app_models.dart';
import 'jwxt_authentication_client.dart';

enum AuthenticationStatus {
  idle,
  restoring,
  authenticating,
  authenticated,
  offline,
  needsLogin,
  needsCaptcha,
  failed,
}

class AuthenticationSnapshot {
  const AuthenticationSnapshot({
    this.status = AuthenticationStatus.idle,
    this.account,
    this.preferredAccount,
    this.message = '',
  });

  final AuthenticationStatus status;
  final AccountIdentity? account;
  final AccountIdentity? preferredAccount;
  final String message;

  bool get isAuthenticated =>
      status == AuthenticationStatus.authenticated && account != null;

  bool get isOffline =>
      status == AuthenticationStatus.offline && account != null;

  bool get hasLocalAccess => isAuthenticated || isOffline;
}

class AuthenticationException implements Exception {
  const AuthenticationException(
    this._message, {
    this.code = 'AUTH_FAILED',
    this.captcha,
  });

  final String _message;
  String get message => _message
      .replaceAll(
        RegExp(
          r'[，,；;。\s]*(?:请)?联系(?:客服)?\s*QQ\s*群?(?:[：:\s]*\d+)?',
          caseSensitive: false,
        ),
        '',
      )
      .trim();
  final String code;
  final CaptchaChallenge? captcha;

  @override
  String toString() => message;
}

class AccountIdentityReconciliation {
  const AccountIdentityReconciliation({
    required this.identity,
    this.aliasStudentId = '',
  });

  final AccountIdentity identity;
  final String aliasStudentId;

  bool get mergedAlias => aliasStudentId.isNotEmpty;
}

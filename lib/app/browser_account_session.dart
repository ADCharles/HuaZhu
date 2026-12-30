import 'dart:async';
import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../data/app_models.dart';
import '../data/service_contract.dart';
import '../features/authentication/account_store.dart';
import '../features/web/browser_login.dart';
import '../features/web/web_page_request.dart';
import '../platform/windows_web_pane.dart';
import 'runtime_services.dart';
import 'app_edition.dart';

String browserProfile(AccountIdentity? account) {
  final identity = account == null
      ? 'default'
      : '${account.authMode.name}|${account.studentId}';
  return sha256.convert(utf8.encode('${AppEdition.channel}|$identity')).toString();
}

Future<AccountIdentity?> browserAccount() async {
  await (await SharedPreferences.getInstance()).reload();
  final store = AccountStore();
  final a = await store.active();
  return a == null || await store.isSignedOut(a.studentId) ? null : a;
}

Future<void> syncCampusSession(
  AppRuntimeServices runtime,
  AccountIdentity account,
  Set<SessionPartition> ready,
  bool Function() current,
) async {
  final profile = browserProfile(account);
  if (!current() || ready.isEmpty) return;

  final cookies = <Map<String, Object?>>[];
  for (final partition in ready) {
    final target = switch (partition) {
      SessionPartition.mobilePortal => EcjtuEndpoints.mobileOrigin,
      SessionPartition.jwxt => EcjtuEndpoints.jwxtIndex(),
      SessionPartition.cas => EcjtuEndpoints.portalHome(),
      SessionPartition.smartWork => EcjtuEndpoints.smartWorkAppUrl,
      _ => null,
    };
    if (target == null) continue;
    final request = WebPageRequest(
      url: target,
      title: '',
      backTitle: '',
      studentId: account.studentId,
      partition: partition,
      authorizationHosts: partition == SessionPartition.cas
          ? WebPageRequest.campusPortalAuthorizationHosts
          : {target.host},
      useMobilePortalContainer: partition == SessionPartition.mobilePortal,
      webToken: partition == SessionPartition.smartWork
          ? runtime.sessions.read(account.studentId, partition).values['token']
          : null,
    );
    cookies.addAll(browserCookies(runtime, request, target));
  }
  if (cookies.isEmpty) return;
  for (var attempt = 0; attempt < 5 && current(); attempt++) {
    try {
      await WindowsWebPane.developmentBrowserRequest('syncCampusSession', {
        'profile': profile,
        'cookies': cookies,
      });
      return;
    } on PlatformException catch (e) {
      if (e.code != 'browser_not_running' && e.code != 'browser_unavailable')
        return;
      await Future<void>.delayed(Duration(milliseconds: 150 << attempt));
    } on TimeoutException {
      return;
    }
  }
}

List<Map<String, Object?>> browserCookies(
  AppRuntimeServices _runtime,
  WebPageRequest request,
  Uri target,
) {
  final sessionBridge = _runtime.webSessionBridge;
  final portal = EcjtuEndpoints.portalHome();
  final sources = [
    sessionBridge.desktopPayload(request, '', url: target),
    if (request.usesBrowserAcademicSession &&
        _runtime.activeAccount?.authMode == AuthMode.cas &&
        target == EcjtuEndpoints.jwxtDcpLogin())
      sessionBridge.desktopPayload(
        WebPageRequest.browserNavigation(portal, request.studentId),
        '',
        url: portal,
      ),
  ];
  return [
    for (final payload in sources)
      for (final cookie
          in (payload['cookies'] as List).cast<Map<String, Object?>>())
        {
          ...cookie,
          if (DateTime.tryParse('${cookie['expires'] ?? ''}')
              case final expiry?)
            'expiryMs': expiry.millisecondsSinceEpoch,
        },
  ];
}

Future<void> handleBrowserSignIn(
  AppRuntimeServices _runtime,
  Map event,
  bool Function() valid,
  Future<WebPageRequest> Function(AccountIdentity) prepare,
) async {
  if (event case {
    'url': final String address,
    'tab': final String tab,
    'token': final String token,
    'kind': final String kind,
  }) {
    final url = Uri.tryParse(address);
    final account = _runtime.activeAccount;
    if (url == null || account == null || !valid()) return;
    final cas = BrowserLogin.isCasLogin(url);
    if (!cas && !WebPageRequest.isAcademicBrowserUrl(url)) return;
    final authorize = !cas && account.authMode != AuthMode.jwxt;

    bool current() =>
        valid() &&
        _runtime.activeAccount?.studentId == account.studentId &&
        _runtime.activeAccount?.authMode == account.authMode;
    final page = {'tab': tab, 'token': token};
    Future<void> result({String? password, String? error}) async {
      if (!current()) return;
      await WindowsWebPane.developmentBrowserRequest('signInResult', {
        ...page,
        'script': BrowserLogin.cefResultSource(
          token,
          account: account.studentId,
          password: password,
          error: error,
        ),
      });
    }

    try {
      if (kind == 'document') {
        await WindowsWebPane.developmentBrowserRequest('signInInstall', {
          ...page,
          'script': BrowserLogin.cefInstallSource(
            url,
            token,
            authorize: authorize,
          ),
        });
      } else if (kind == 'requested') {
        if (authorize) {
          final request = await prepare(account);
          if (!current()) return;
          final target = Uri.parse(request.initialUrl);
          await WindowsWebPane.developmentBrowserRequest('signInNavigate', {
            ...page,
            'url': target.toString(),
            'cookies': browserCookies(_runtime, request, target),
          });
        } else {
          final password = await _runtime.authentication.readSavedPassword(
            account.studentId,
            cas ? AuthMode.cas : AuthMode.jwxt,
          );
          await result(
            password: password,
            error: password == null ? '请手动输入账号和密码。' : null,
          );
        }
      }
    } on PlatformException {
      // The browser discards replies after navigation or an account change.
    } catch (_) {
      if (kind == 'requested') {
        try {
          await result(error: '登录失败，请重试。');
        } on PlatformException {
          // The login document may have been replaced.
        }
      }
    }
  }
}

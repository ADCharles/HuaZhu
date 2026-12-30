import '../../data/network_diagnostics.dart';
import '../../data/service_contract.dart';
import 'web_page_request.dart';

class BrowserNavigationRecovery {
  BrowserNavigationRecovery({
    required this.request,
    required this.load,
    this.physicalNavigation,
    this.smartWorkNavigation,
    this.mobileApplicationNavigation,
    this.prepareLearningReconnect,
  });
  final WebPageRequest Function() request;
  final Future<void> Function(Uri url) load;
  final Future<Uri?> Function(Uri current)? physicalNavigation;
  final Future<Uri?> Function(Uri current, Uri target)? smartWorkNavigation;
  final Future<Uri?> Function(Uri current, Uri target, bool fallbackAttempted)?
  mobileApplicationNavigation;
  final Future<Uri> Function(bool manual)? prepareLearningReconnect;
  bool _physicalNavigationBusy = false;
  bool _physicalAuthorizationAttempted = false;
  Uri? _learningRedirectFrom;
  bool _learningReconnectAttempted = false;
  Future<bool> Function()? _returnToSchoolLogin;
  bool _mobileApplicationFallbackAttempted = false;

  final _handledPhysicalUrls = <String>{};
  final _handledMobileApplicationUrls = <String>{};

  Future<bool> recover(Uri currentUrl) async {
    if (currentUrl.scheme == 'http' &&
        !currentUrl.hasPort &&
        currentUrl.userInfo.isEmpty &&
        ((currentUrl.host == EcjtuEndpoints.chaoxingSsoOrigin.host &&
                currentUrl.path == '/local/route1') ||
            (_isLearningPortal(currentUrl) &&
                const {
                  '/local/route2',
                  '/portal',
                }.contains(currentUrl.path)))) {
      return _redirectLearning(
        currentUrl,
        Uri.parse(currentUrl.toString().replaceFirst('http://', 'https://')),
      );
    }
    final physical = physicalNavigation;
    final smartWork = smartWorkNavigation;
    final mobileApplication = mobileApplicationNavigation;
    if (physical == null && smartWork == null && mobileApplication == null) {
      return false;
    }
    // A replacement navigation also passes through this callback. Cancelling
    // everything while authenticating cancels that replacement itself.
    if (_physicalNavigationBusy ||
        (physical != null && _physicalAuthorizationAttempted)) {
      return false;
    }
    final key = currentUrl.toString();
    final handledUrls = mobileApplication == null
        ? _handledPhysicalUrls
        : _handledMobileApplicationUrls;
    if (handledUrls.contains(key)) return false;
    _physicalNavigationBusy = true;
    try {
      final replacement = mobileApplication != null
          ? await mobileApplication(
              currentUrl,
              Uri.parse(request().initialUrl),
              _mobileApplicationFallbackAttempted,
            )
          : physical != null
          ? await physical(currentUrl)
          : await smartWork!(currentUrl, Uri.parse(request().initialUrl));
      if (replacement == null || replacement.toString() == key) return false;
      await load(replacement);
      if (mobileApplication != null) _mobileApplicationFallbackAttempted = true;
      handledUrls.add(key);
      if (physical != null) _physicalAuthorizationAttempted = true;
      return true;
    } catch (_) {
      return false;
    } finally {
      _physicalNavigationBusy = false;
    }
  }

  Future<bool> _redirectLearning(Uri from, Uri to) async {
    if (_learningRedirectFrom == from) return true;
    _learningRedirectFrom = from;
    try {
      await load(to);
      return true;
    } catch (_) {
      _learningRedirectFrom = null;
      return false;
    }
  }

  static bool _isLearningPortal(Uri url) => url.host == 'ecjtu.fy.chaoxing.com';

  static const learningSpaceRedirect = r'''
    (() => {
      if (location.protocol !== 'https:' ||
          location.hostname !== 'ecjtu.fy.chaoxing.com' ||
          location.pathname !== '/portal' ||
          /[账帐]号未认证/.test(document.body?.innerText ?? '')) return false;
      location.replace('https://campus.invalid/');
      return true;
    })()
  ''';

  Future<LearningNavigationResult> completeLearningNavigation(
    Uri url,
    Future<Object?> Function(String source) evaluate,
    bool Function() isCurrent,
  ) async {
    if (url.host == 'campus.invalid' && url.path == '/space/index') {
      _learningReconnectAttempted = false;
      _learningRedirectFrom = null;
      _returnToSchoolLogin = null;
      NetworkDiagnostics.portalHop('learning.ready', url.toString());
      return LearningNavigationResult.unchanged;
    }
    if (!_isLearningPortal(url)) {
      return LearningNavigationResult.unchanged;
    }
    if (url.path == '/local/route2' || url.path == '/portal') {
      final Object? rejected;
      try {
        rejected = await evaluate(r'''
        (() => {
          if (location.hostname !== 'ecjtu.fy.chaoxing.com' ||
              !['/local/route2', '/portal'].includes(location.pathname)) return false;
          const text = document.body?.innerText ?? '';
          return /[账帐]号未认证/.test(text);
        })()
        ''');
      } catch (_) {
        return LearningNavigationResult.unchanged;
      }
      if (!isCurrent()) return LearningNavigationResult.unchanged;
      if (rejected == true) {
        NetworkDiagnostics.portalHop('learning.rejected', url.toString());
        _returnToSchoolLogin = () async =>
            await evaluate(r'''
              (() => {
                if (location.hostname !== 'ecjtu.fy.chaoxing.com' ||
                    !['/local/route2', '/portal'].includes(location.pathname)) return false;
                const link = Array.from(document.links).find(
                  node => node.textContent.trim() === '返回统一认证登录');
                if (!link) return false;
                link.click();
                return true;
              })()
            ''') ==
            true;
        if (!_learningReconnectAttempted) {
          try {
            await reconnectLearning();
            return LearningNavigationResult.navigating;
          } catch (_) {
            return LearningNavigationResult.rejected;
          }
        }
        return LearningNavigationResult.rejected;
      }
    }
    if (request().openChaoxingLearningSpace &&
        url.scheme == 'https' &&
        url.path == '/portal') {
      if (_learningRedirectFrom == url)
        return LearningNavigationResult.navigating;
      _learningRedirectFrom = url;
      try {
        final replaced = await evaluate(learningSpaceRedirect);
        if (replaced == true) return LearningNavigationResult.navigating;
      } catch (_) {
        // A closed tab has no document to replace.
      }
      _learningRedirectFrom = null;
    }
    return LearningNavigationResult.unchanged;
  }

  Future<void> reconnectLearning({bool manual = false}) async {
    _learningReconnectAttempted = true;
    _learningRedirectFrom = null;
    if (await _returnToSchoolLogin?.call() == true) return;
    final prepare = prepareLearningReconnect;
    if (prepare != null) {
      await load(await prepare(manual));
      return;
    }
    throw StateError('学习通暂时无法重新连接');
  }
}

enum LearningNavigationResult { unchanged, navigating, rejected }

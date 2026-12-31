import 'package:huazhu/widgets/ecjtu_text_field.dart';
import 'package:huazhu/widgets/ecjtu_text_context_menu.dart';
import 'dart:math' as math;
import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, TargetPlatform;
import 'package:flutter/services.dart';

import '../../app/app_edition.dart';
import '../../data/app_models.dart';
import '../../platform/windows_password_ime.dart';
import '../../platform/mobile_login_chrome.dart';
import '../../theme/ecjtu_theme.dart';
import '../../theme/ecjtu_glass.dart';
import '../../widgets/ecjtu_widgets.dart';
import '../../widgets/ecjtu_edition_badge.dart';
import 'authentication_copy.dart';
import 'authentication_legal_documents.dart';
import 'authentication_models.dart';
import 'jwxt_authentication_client.dart';
import 'login_captcha_image.dart';

typedef AuthenticationLoginCallback =
    Future<AccountIdentity> Function({
      required String studentId,
      required AuthMode authMode,
      required String password,
      required String captcha,
      required bool remember,
      bool preserveSavedCredentials,
    });

typedef AuthenticationCaptchaCallback =
    Future<CaptchaChallenge> Function(String studentId);

class AuthenticationPage extends StatefulWidget {
  const AuthenticationPage({
    super.key,
    required this.status,
    required this.savedAccounts,
    this.preferredAccount,
    this.message = '',
    this.onLogin,
    this.onPrepareCaptcha,
    this.onRefreshMobileCaptcha,
  });

  final AuthenticationStatus status;
  final List<AccountIdentity> savedAccounts;
  final AccountIdentity? preferredAccount;
  final String message;
  final AuthenticationLoginCallback? onLogin;
  final AuthenticationCaptchaCallback? onPrepareCaptcha;
  final AuthenticationCaptchaCallback? onRefreshMobileCaptcha;

  @override
  State<AuthenticationPage> createState() => _AuthenticationPageState();
}

class _AuthenticationPageState extends State<AuthenticationPage> {
  late final TextEditingController _studentIdController;
  late final TextEditingController _passwordController;
  late final TextEditingController _captchaController;
  late final FocusNode _legalFocusNode;
  late final FocusNode _studentIdFocusNode;
  late final FocusNode _passwordFocusNode;
  late final FocusNode _captchaFocusNode;
  late AuthMode _authMode;
  Uint8List? _captchaBytes;
  String _captchaImageLabel = AuthenticationCopy.jwxtCaptcha;
  String _error = '';
  bool _passwordVisible = false;
  bool _showLoginSystems = false;
  int _loginSystemTaps = 0;

  bool get _testInput => AppEdition.isDevelopment &&
      !_showLoginSystems && !AuthModeDetails.originalLoginSystem &&
      widget.savedAccounts.isEmpty && widget.preferredAccount == null &&
      _studentIdController.text == '1111' && _passwordController.text.isEmpty;

  void _resetTestTaps() {
    if (_loginSystemTaps != 0 && !_testInput) _loginSystemTaps = 0;
  }

  void _pressLogin() {
    if (!_testInput) {
      _loginSystemTaps = 0;
      _submit();
      return;
    }
    if (++_loginSystemTaps < 10) return;
    _loginSystemTaps = 0;
    _studentIdFocusNode.unfocus();
    _studentIdController.clear();
    setState(() {
      _error = '';
      _showLoginSystems = true;
    });
  }
  bool _remember = true;
  bool _legalAccepted = false;
  bool _loading = false;
  bool _captchaLoading = false;
  bool _mobileCaptchaRequired = false;
  bool get _requiresCaptcha =>
      _authMode == AuthMode.jwxt ||
      (_authMode == AuthMode.mobile && _mobileCaptchaRequired);
  int _captchaRequestRevision = 0;

  @override
  void initState() {
    super.initState();
    unawaited(MobileLoginChrome.setActive(true));
    final preferred = widget.preferredAccount;
    _studentIdController = TextEditingController(
      text: preferred?.studentId ?? '',
    );
    _passwordController = TextEditingController();
    if (AppEdition.isDevelopment) {
      _studentIdController.addListener(_resetTestTaps);
      _passwordController.addListener(_resetTestTaps);
    }
    _captchaController = TextEditingController();
    _legalFocusNode = FocusNode();
    _studentIdFocusNode = FocusNode();
    _passwordFocusNode = FocusNode();
    _captchaFocusNode = FocusNode();
    _passwordFocusNode.addListener(_onPasswordFocusChanged);
    _authMode = AuthModeDetails.originalLoginSystem ? (preferred?.authMode ?? AuthMode.mobile) : AuthMode.mobile;
    _error = widget.message;
    if (_authMode == AuthMode.jwxt) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _refreshCaptcha());
    }
  }

  @override
  void didUpdateWidget(covariant AuthenticationPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldPreferred = oldWidget.preferredAccount;
    final preferred = widget.preferredAccount;
    if (preferred != null &&
        (oldPreferred?.studentId != preferred.studentId ||
            oldPreferred?.authMode != preferred.authMode)) {
      _studentIdController.text = preferred.studentId;
      _authMode = AuthModeDetails.originalLoginSystem ? (preferred.authMode) : AuthMode.mobile;
      _passwordController.clear();
      _captchaController.clear();
      _captchaBytes = null;
      _mobileCaptchaRequired = false;
      ++_captchaRequestRevision;
      _captchaLoading = false;
      _error = '';
    }
    if (widget.message != oldWidget.message && widget.message.isNotEmpty) {
      _error = widget.message;
    }
    if (widget.status == AuthenticationStatus.needsCaptcha &&
        oldWidget.status != AuthenticationStatus.needsCaptcha &&
        _authMode == AuthMode.jwxt) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _refreshCaptcha());
    }
  }

  @override
  void dispose() {
    unawaited(MobileLoginChrome.setActive(false));
    _studentIdController.dispose();
    _passwordController.dispose();
    _captchaController.dispose();
    _legalFocusNode.dispose();
    _studentIdFocusNode.dispose();
    _passwordFocusNode.dispose();
    _captchaFocusNode.dispose();
    super.dispose();
  }

  void _onPasswordFocusChanged() {
    if (_passwordFocusNode.hasFocus) {
      WindowsPasswordIme.preferLatin();
    }
  }

  TextStyle _loginFont(TextStyle style) {
    // Single choke point for every hand-written style on this page. Fonts are
    // inherited from the app theme here so no text can fall back to a serif
    // system face; the font family itself stays configurable app-wide.
    final themeText = Theme.of(context).textTheme;
    return style.copyWith(
      fontFamily: style.fontFamily ?? themeText.bodyLarge?.fontFamily,
      fontFamilyFallback:
          style.fontFamilyFallback ?? themeText.bodyLarge?.fontFamilyFallback,
      fontWeight: style.fontWeight ?? FontWeight.w400,
      letterSpacing: style.letterSpacing ?? 0,
      decoration: TextDecoration.none,
      decorationColor: Colors.transparent,
      height: style.height,
      leadingDistribution: TextLeadingDistribution.even,
    );
  }

  @override
  Widget build(BuildContext context) {
    final mobile = [
      TargetPlatform.android,
      TargetPlatform.iOS,
    ].contains(Theme.of(context).platform);
    final titleInset = MediaQuery.paddingOf(context).top;
    // iPadOS 16 在深色模式下仍会沿用白色状态栏：手机登录页必须让状态栏
    // 颜色跟随页面底色，而不是固定白色。
    final mobileChrome = _isDark
        ? EcjtuGlass.of(context).content
        : Colors.white;
    final mobileStatusStyle = SystemUiOverlayStyle(
      statusBarColor: mobileChrome,
      statusBarIconBrightness: _isDark ? Brightness.light : Brightness.dark,
      statusBarBrightness: _isDark ? Brightness.dark : Brightness.light,
      systemStatusBarContrastEnforced: false,
    );
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: mobile ? mobileStatusStyle : SystemUiOverlayStyle.dark,
      child: Theme(
        data: Theme.of(context).copyWith(
          visualDensity: VisualDensity.standard,
          splashFactory: NoSplash.splashFactory,
          textTheme: Theme.of(context).textTheme.copyWith(
            bodyLarge: _inputStyle,
            bodyMedium: _inputStyle,
            bodySmall: _inputStyle,
          ),
          inputDecorationTheme: InputDecorationTheme(
            hintStyle: _inputStyle.copyWith(
              color: EcjtuColors.mutedFrom(
                context,
                _isDark ? const Color(0xFF7F8DA3) : const Color(0xFF98A2B3),
              ),
            ),
          ),
          textButtonTheme: TextButtonThemeData(
            style: ButtonStyle(
              textStyle: WidgetStatePropertyAll(
                TextStyle(
                  fontFamily: Theme.of(
                    context,
                  ).textTheme.labelLarge?.fontFamily,
                  fontFamilyFallback: Theme.of(
                    context,
                  ).textTheme.labelLarge?.fontFamilyFallback,
                ),
              ),
            ),
          ),
        ),
        child: Material(
          color: mobile ? mobileChrome : EcjtuGlass.of(context).panel,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Padding(
                padding: EdgeInsets.only(top: titleInset),
                child: MediaQuery.removePadding(
                  context: context,
                  removeTop: true,
                  child: SafeArea(
                    top: false,
                    bottom: false,
                    child: mobile
                        ? AnnotatedRegion<SystemUiOverlayStyle>(
                            value: mobileStatusStyle,
                            child: _buildMobileLogin(),
                          )
                        : _buildScopedPage(),
                  ),
                ),
              ),
              if (!mobile &&
                  !EcjtuMetrics.isCompact(MediaQuery.sizeOf(context)) &&
                  (_loading ||
                      widget.status == AuthenticationStatus.authenticating))
                Positioned.fill(child: _buildLoginWait(overlay: true)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMobileLogin() => LayoutBuilder(
    builder: (context, viewport) {
      final waiting =
          _loading || widget.status == AuthenticationStatus.authenticating;
      return ColoredBox(
        color: _isDark ? EcjtuGlass.of(context).content : Colors.white,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Visibility(
              visible: !waiting,
              maintainState: true,
              child: SingleChildScrollView(
                key: const ValueKey('mobile-login-form-scroll'),
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                // 键盘开合时不再切换顶部留白，避免整页先上跳再下移。
                padding: EdgeInsets.only(
                  top: 20,
                  bottom: 24 + MediaQuery.paddingOf(context).bottom,
                ),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: math.max(
                      0,
                      viewport.maxHeight -
                          20 -
                          24 -
                          MediaQuery.paddingOf(context).bottom,
                    ),
                  ),
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: _buildForm(),
                  ),
                ),
              ),
            ),
            Positioned.fill(
              child: Theme.of(context).platform == TargetPlatform.iOS
                  ? IgnorePointer(
                      ignoring: !waiting,
                      child: AnimatedSlide(
                        offset: waiting ? Offset.zero : const Offset(0, .02),
                        duration: MediaQuery.disableAnimationsOf(context)
                            ? Duration.zero
                            : const Duration(milliseconds: 220),
                        curve: const Cubic(.2, .8, .2, 1),
                        child: AnimatedOpacity(
                          opacity: waiting ? 1 : 0,
                          duration: MediaQuery.disableAnimationsOf(context)
                              ? Duration.zero
                              : const Duration(milliseconds: 220),
                          curve: const Cubic(.2, .8, .2, 1),
                          child: ExcludeSemantics(
                            excluding: !waiting,
                            child: TickerMode(
                              enabled: waiting,
                              key: waiting
                                  ? const ValueKey('authentication-wait')
                                  : null,
                              child: _buildLoginWait(),
                            ),
                          ),
                        ),
                      ),
                    )
                  : AnimatedSwitcher(
                      duration: MediaQuery.disableAnimationsOf(context)
                          ? Duration.zero
                          : const Duration(milliseconds: 220),
                      switchInCurve: const Cubic(.2, .8, .2, 1),
                      switchOutCurve: const Cubic(.2, .8, .2, 1),
                      transitionBuilder: (child, animation) => FadeTransition(
                        opacity: animation,
                        child: SlideTransition(
                          position: Tween<Offset>(
                            begin: const Offset(0, .02),
                            end: Offset.zero,
                          ).animate(animation),
                          child: child,
                        ),
                      ),
                      child: waiting
                          ? KeyedSubtree(
                              key: const ValueKey('authentication-wait'),
                              child: _buildLoginWait(),
                            )
                          : const SizedBox.shrink(
                              key: ValueKey('authentication-form'),
                            ),
                    ),
            ),
          ],
        ),
      );
    },
  );

  Widget _buildScopedPage() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = MediaQuery.sizeOf(context);
        final compact = EcjtuMetrics.isCompact(size);
        final waiting =
            _loading || widget.status == AuthenticationStatus.authenticating;
        if (!compact) {
          return _buildLandscapeLayout(waiting: waiting);
        }

        final availableWidth = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : size.width;
        final shellWidth = availableWidth;
        const shellMinHeight = 600.0;
        final shell = Container(
          width: shellWidth,
          constraints: BoxConstraints(minHeight: shellMinHeight),
          clipBehavior: Clip.antiAlias,
          decoration: _shellDecoration(compact),
          child: Stack(
            children: [
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [_buildHeader(), _buildForm()],
              ),
              Positioned.fill(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  switchInCurve: const Cubic(.2, .8, .2, 1),
                  switchOutCurve: const Cubic(.2, .8, .2, 1),
                  transitionBuilder: (child, animation) {
                    final slide = Tween<Offset>(
                      begin: const Offset(0, .02),
                      end: Offset.zero,
                    ).animate(animation);
                    return FadeTransition(
                      opacity: animation,
                      child: SlideTransition(position: slide, child: child),
                    );
                  },
                  child: waiting
                      ? KeyedSubtree(
                          key: const ValueKey('authentication-wait'),
                          child: _buildLoginWait(),
                        )
                      : const SizedBox.shrink(
                          key: ValueKey('authentication-form'),
                        ),
                ),
              ),
            ],
          ),
        );

        final viewportHeight = constraints.hasBoundedHeight
            ? constraints.maxHeight
            : size.height;
        return ColoredBox(
          color: EcjtuColors.surfaceFrom(
            context,
            EcjtuGlass.of(context).content,
          ),
          child: SingleChildScrollView(
            padding: EdgeInsets.zero,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: math.max(shellMinHeight, viewportHeight),
              ),
              child: Align(alignment: Alignment.topCenter, child: shell),
            ),
          ),
        );
      },
    );
  }

  Widget _buildLandscapeLayout({required bool waiting}) {
    final dark = _isDark;
    return ColoredBox(
      color: EcjtuColors.surfaceFrom(context, EcjtuGlass.of(context).content),
      child: Column(
        children: [
          _buildLandscapeHeader(),
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                LayoutBuilder(
                  builder: (context, viewport) {
                    return SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(0, 0, 0, 30),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          minHeight: math.max(0, viewport.maxHeight - 30),
                        ),
                        child: Align(
                          alignment: Alignment.center,
                          child: _buildForm(landscape: true),
                        ),
                      ),
                    );
                  },
                ),
                Positioned.fill(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 220),
                    switchInCurve: const Cubic(.2, .8, .2, 1),
                    switchOutCurve: const Cubic(.2, .8, .2, 1),
                    transitionBuilder: (child, animation) {
                      final slide = Tween<Offset>(
                        begin: const Offset(0, .02),
                        end: Offset.zero,
                      ).animate(animation);
                      return FadeTransition(
                        opacity: animation,
                        child: SlideTransition(position: slide, child: child),
                      );
                    },
                    child: waiting
                        ? KeyedSubtree(
                            key: const ValueKey(
                              'authentication-landscape-wait',
                            ),
                            child: _buildLoginWait(backgroundOnly: true),
                          )
                        : const SizedBox.shrink(
                            key: ValueKey('authentication-landscape-form'),
                          ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  BoxDecoration _shellDecoration(bool compact) {
    final dark = _isDark;
    return BoxDecoration(
      color: EcjtuColors.surfaceFrom(context, EcjtuGlass.of(context).content),
      border: compact ? null : Border.all(color: const Color(0xFFCDDDEA)),
      borderRadius: BorderRadius.circular(compact ? 0 : 8),
      boxShadow: compact
          ? const []
          : const [
              BoxShadow(
                color: Color(0x240475CC),
                blurRadius: 46,
                offset: Offset(0, 18),
              ),
            ],
    );
  }

  Widget _buildHeader() {
    return _buildLoginHeader();
  }

  Widget _buildLandscapeHeader() {
    return _buildLoginHeader();
  }

  Widget _buildLoginHeader() {
    final mobile =
        Theme.of(context).platform == TargetPlatform.android ||
        Theme.of(context).platform == TargetPlatform.iOS;
    final narrow = MediaQuery.sizeOf(context).width < 600;
    return Container(
      width: double.infinity,
      height: mobile ? 46 : 53,
      padding: EdgeInsets.symmetric(horizontal: mobile ? 16 : 28),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: EcjtuGlass.of(context).panel,
        border: Border(
          bottom: BorderSide(color: EcjtuGlass.of(context).contentOutline),
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Align(
            alignment: mobile ? Alignment.center : Alignment.centerLeft,
            child: _buildBrand(
              color: EcjtuGlass.of(context).chromeText,
              badgeBackground: Colors.transparent,
              badgeBorder: const Color(0x59FFFFFF),
              wordFontSize: mobile && narrow ? 17 : 23,
              brandFontSize: mobile && narrow ? 17 : 22,
              badgeFontSize: mobile ? 9 : 10,
              brandGap: mobile && narrow ? 4 : 8,
              brandFontWeight: FontWeight.w800,
              badgePadding: EdgeInsets.symmetric(
                horizontal: mobile ? 4 : 6,
                vertical: mobile ? 2 : 3,
              ),
              badgeRadius: 5,
            ),
          ),
          if (!mobile || !narrow)
            Align(
              alignment: Alignment.centerRight,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  AuthenticationCopy.byline,
                  style: _loginFont(
                    TextStyle(
                      color: EcjtuGlass.of(context).muted,
                      fontSize: mobile && narrow ? 10 : 12,
                      fontWeight: FontWeight.w700,
                      height: 1.2,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildBrand({
    required Color color,
    required Color badgeBackground,
    required Color badgeBorder,
    double wordFontSize = 23,
    double brandFontSize = 22,
    double badgeFontSize = 9,
    double brandGap = 8,
    FontWeight brandFontWeight = FontWeight.w800,
    EdgeInsets badgePadding = const EdgeInsets.symmetric(
      horizontal: 6,
      vertical: 3,
    ),
    double badgeRadius = 5,
  }) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text(
          AuthenticationCopy.brandWord,
          style: _loginFont(
            TextStyle(
              color: color,
              fontSize: wordFontSize,
              fontWeight: FontWeight.w800,
              height: 1,
            ),
          ),
        ),
        SizedBox(width: brandGap),
        Text(
          AuthenticationCopy.brand,
          style: _loginFont(
            TextStyle(
              color: color,
              fontSize: brandFontSize,
              fontWeight: brandFontWeight,
              height: 1,
            ),
          ),
        ),
        SizedBox(width: brandGap),
        EcjtuEditionBadge(
          label: AuthenticationCopy.proBadge,
          fontSize: badgeFontSize,
          padding: badgePadding,
          color: color,
          borderOpacity: .45,
        ),
      ],
    );
  }

  Widget _buildForm({bool landscape = false}) {
    final mobile =
        Theme.of(context).platform == TargetPlatform.android ||
        Theme.of(context).platform == TargetPlatform.iOS;
    const fieldHeight = 42.0;
    final gap = mobile ? 8.0 : 15.0;
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: landscape ? 440 : 390),
        child: SizedBox(
          width: double.infinity,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              mobile ? 16 : 28,
              mobile ? 16 : (landscape ? 28 : 30),
              mobile ? 16 : 28,
              mobile ? 16 : 34,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  AuthenticationCopy.title,
                  style: _loginFont(
                    TextStyle(
                      color: _titleColor,
                      fontSize:
                          Theme.of(context).platform ==
                                  TargetPlatform.android ||
                              Theme.of(context).platform == TargetPlatform.iOS
                          ? 22
                          : 25,
                      fontWeight: FontWeight.w800,
                      height: 1.2,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                if (AuthModeDetails.originalLoginSystem || _showLoginSystems) ...[
                  SizedBox(height: gap),
                  _buildModeSelector(),
                  SizedBox(height: gap),
                  _buildAuthHint(),
                  const SizedBox(height: 7),
                  _buildAuthInfoButton(),
                ] else
                  _buildAuthHint(message: AuthenticationCopy.defaultLoginHint),
                SizedBox(height: gap),
                _buildLabeledField(
                  label: AuthenticationCopy.studentId,
                  controller: _studentIdController,
                  keyboardType: defaultTargetPlatform == TargetPlatform.iOS
                      ? TextInputType.visiblePassword
                      : TextInputType.text,
                  textInputAction: TextInputAction.next,
                  enabled: !_loading,
                  onChanged: (_) {
                    if (_mobileCaptchaRequired) {
                      setState(() {
                        _mobileCaptchaRequired = false;
                        _captchaBytes = null;
                        _captchaController.clear();
                        _captchaLoading = false;
                        ++_captchaRequestRevision;
                      });
                    }
                    _clearError();
                  },
                  height: fieldHeight,
                  focusNode: _studentIdFocusNode,
                ),
                SizedBox(height: gap),
                _buildPasswordField(height: fieldHeight),
                SizedBox(height: gap),
                _buildRememberRow(),
                SizedBox(height: gap),
                _buildConsentRow(),
                if (_requiresCaptcha) ...[
                  SizedBox(height: gap),
                  _buildCaptchaField(),
                ],
                SizedBox(height: gap),
                if (_error.isNotEmpty) ...[
                  _buildErrorBox(),
                  SizedBox(height: gap),
                ],
                _buildSubmitButton(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildModeSelector() {
    final modes = AuthMode.values;
    return IgnorePointer(
      ignoring: _loading,
      child: EcjtuSlidingSegments(
        items: [for (final mode in modes) mode.displayName],
        thumbShadow: false,
        selectedIndex: modes.indexOf(_authMode),
        onChanged: (index) {
          if (!_loading) _selectMode(modes[index]);
        },
      ),
    );
  }

  Widget _buildAuthHint({String? message}) {
    final text = message ?? switch (_authMode) {
      AuthMode.mobile => AuthenticationCopy.mobileHint,
      AuthMode.cas => AuthenticationCopy.casHint,
      AuthMode.jwxt => AuthenticationCopy.jwxtHint,
    };
    return SizedBox(
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 16),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              text,
              style: _loginFont(
                TextStyle(
                  color: _isDark
                      ? const Color(0xFF91A5BF)
                      : const Color(0xFF667085),
                  fontSize: 12,
                  fontWeight: FontWeight.w400,
                  height: 1.45,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildAuthInfoButton() {
    final infoColor = EcjtuColors.mutedFrom(
      context,
      _isDark ? const Color(0xFF9BB3CD) : const Color(0xFF536B7E),
    );
    return Align(
      alignment: Alignment.centerLeft,
      child: TextButton(
        onPressed: () => _showAuthGuide(),
        style: TextButton.styleFrom(
          minimumSize: Size.zero,
          padding: const EdgeInsets.symmetric(vertical: 3),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          foregroundColor: infoColor,
          overlayColor: Colors.transparent,
          textStyle: _loginFont(
            const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              height: 1.4,
            ),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _LoginInfoIcon(color: infoColor),
            const SizedBox(width: 6),
            Text(
              AuthenticationCopy.loginModeDescription,
              style: _loginFont(
                TextStyle(
                  color: infoColor,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  height: 1.4,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLabeledField({
    required String label,
    required TextEditingController controller,
    required TextInputType keyboardType,
    required TextInputAction textInputAction,
    required bool enabled,
    required double height,
    ValueChanged<String>? onChanged,
    FocusNode? focusNode,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(label, style: _fieldLabelStyle),
        const SizedBox(height: 7),
        _inputChrome(
          focusNode: focusNode,
          child: EcjtuTextField(
            controller: controller,
            focusNode: focusNode,
            enabled: enabled,
            keyboardType: keyboardType,
            autocorrect: defaultTargetPlatform == TargetPlatform.iOS
                ? false
                : true,
            enableSuggestions: defaultTargetPlatform != TargetPlatform.iOS,
            autofillHints: defaultTargetPlatform == TargetPlatform.iOS
                ? const [AutofillHints.username]
                : null,
            textInputAction: textInputAction,
            onChanged: onChanged,
            style: _inputStyle,
            strutStyle: _inputStrutStyle,
            cursorWidth: 1,
            cursorHeight: 16,
            cursorColor: _inputStyle.color,
            cursorOpacityAnimates: false,
            textAlignVertical: TextAlignVertical.center,
            smartDashesType: SmartDashesType.disabled,
            smartQuotesType: SmartQuotesType.disabled,
            decoration: _bareInputDecoration(),

            contextMenuBuilder: buildEcjtuPlatformTextContextMenu,
          ),
        ),
      ],
    );
  }

  Widget _buildPasswordField({required double height}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(AuthenticationCopy.password, style: _fieldLabelStyle),
        const SizedBox(height: 7),
        _inputChrome(
          focusNode: _passwordFocusNode,
          child: Row(
            children: [
              Expanded(
                child: EcjtuTextField(
                  controller: _passwordController,
                  focusNode: _passwordFocusNode,
                  enabled: !_loading,
                  obscureText: !_passwordVisible,
                  obscuringCharacter: '•',
                  keyboardType: TextInputType.visiblePassword,
                  enableSuggestions: false,
                  autocorrect: false,
                  enableIMEPersonalizedLearning: false,
                  autofillHints: const [AutofillHints.password],
                  onTap: WindowsPasswordIme.preferLatin,
                  textInputAction: _requiresCaptcha
                      ? TextInputAction.next
                      : TextInputAction.done,
                  onSubmitted: _requiresCaptcha ? null : (_) => _submit(),
                  style: _passwordVisible
                      ? _inputStyle
                      : _inputStyle.copyWith(
                          letterSpacing: 2.2,
                          fontSize: 14,
                          height: 1.2,
                        ),
                  strutStyle: _passwordVisible
                      ? _inputStrutStyle
                      : const StrutStyle(
                          fontSize: 14,
                          height: 1.2,
                          forceStrutHeight: true,
                        ),
                  cursorWidth: 1,
                  cursorHeight: 16,
                  cursorColor: _inputStyle.color,
                  cursorOpacityAnimates: false,
                  textAlignVertical: TextAlignVertical.center,
                  smartDashesType: SmartDashesType.disabled,
                  smartQuotesType: SmartQuotesType.disabled,
                  decoration: _bareInputDecoration(),

                  contextMenuBuilder: buildEcjtuPlatformTextContextMenu,
                ),
              ),
              SizedBox(
                width: 40,
                height: 42,
                child: IconButton(
                  onPressed: _loading
                      ? null
                      : () => setState(
                          () => _passwordVisible = !_passwordVisible,
                        ),
                  padding: EdgeInsets.zero,
                  splashRadius: 16,
                  tooltip: _passwordVisible
                      ? AuthenticationCopy.hidePassword
                      : AuthenticationCopy.showPassword,
                  icon: EcjtuVisibilityGlyph(
                    visible: _passwordVisible,
                    size: 17,
                    color: EcjtuColors.mutedFrom(
                      context,
                      _isDark
                          ? const Color(0xFF9BB3CD)
                          : const Color(0xFF667085),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildRememberRow() {
    return _buildCheckRow(
      value: _remember,
      label: AuthenticationCopy.rememberPassword,
      textStyle: _rememberTextStyle,
      onChanged: _loading
          ? null
          : (value) => setState(() => _remember = value ?? true),
    );
  }

  Widget _buildConsentRow() {
    return Focus(
      focusNode: _legalFocusNode,
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        runSpacing: 5,
        children: [
          _buildCheckRow(
            value: _legalAccepted,
            label: AuthenticationCopy.legalConsent,
            textStyle: _consentCheckTextStyle,
            onChanged: _loading
                ? null
                : (value) => setState(() => _legalAccepted = value ?? false),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildLegalLink(AuthenticationCopy.terms, () => _showTerms()),
              const SizedBox(width: 4),
              Text(AuthenticationCopy.and, style: _legalTextStyle),
              const SizedBox(width: 4),
              _buildLegalLink(AuthenticationCopy.privacy, () => _showPrivacy()),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCheckRow({
    required bool value,
    required String label,
    required TextStyle textStyle,
    required ValueChanged<bool?>? onChanged,
  }) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 15,
          height: 15,
          child: Checkbox(
            value: value,
            onChanged: onChanged,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            visualDensity: const VisualDensity(horizontal: -4, vertical: -4),
            side: BorderSide(
              color: _isDark
                  ? const Color(0xFF667B95)
                  : const Color(0xFF98A7B5),
            ),
            fillColor: WidgetStateProperty.resolveWith(
              (states) => states.contains(WidgetState.selected)
                  ? Theme.of(context).colorScheme.primary
                  : Colors.transparent,
            ),
            checkColor: Theme.of(context).colorScheme.onPrimary,
          ),
        ),
        const SizedBox(width: 8),
        Text(label, style: textStyle),
      ],
    );
  }

  Widget _buildLegalLink(String label, VoidCallback onPressed) {
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        minimumSize: Size.zero,
        padding: EdgeInsets.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        foregroundColor: const Color(0xFF0475CC),
        overlayColor: Colors.transparent,
        textStyle: _legalTextStyle,
      ),
      child: Text(label),
    );
  }

  Widget _buildCaptchaField() {
    final border = EcjtuColors.borderFrom(
      context,
      _isDark ? const Color(0xFF344A63) : const Color(0xFFCBD9E4),
    );
    final fill = EcjtuColors.surfaceFrom(
      context,
      _isDark ? const Color(0xFF101B2C) : const Color(0xFFF7FAFC),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(AuthenticationCopy.captcha, style: _fieldLabelStyle),
        const SizedBox(height: 7),
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: _inputChrome(
                focusNode: _captchaFocusNode,
                child: EcjtuTextField(
                  controller: _captchaController,
                  focusNode: _captchaFocusNode,
                  enabled: !_loading,
                  keyboardType: TextInputType.number,
                  textInputAction: TextInputAction.done,
                  onChanged: (_) => _clearError(),
                  onSubmitted: (_) => _submit(),
                  style: _inputStyle,
                  strutStyle: _inputStrutStyle,
                  cursorWidth: 1,
                  cursorHeight: 16,
                  cursorColor: _inputStyle.color,
                  cursorOpacityAnimates: false,
                  textAlignVertical: TextAlignVertical.center,
                  smartDashesType: SmartDashesType.disabled,
                  smartQuotesType: SmartQuotesType.disabled,
                  decoration: _bareInputDecoration(),

                  contextMenuBuilder: buildEcjtuPlatformTextContextMenu,
                ),
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              width: _authMode == AuthMode.mobile ? 140 : 120,
              height: _authMode == AuthMode.mobile ? 56 : 42,
              child: Semantics(
                label: AuthenticationCopy.refreshCaptcha,
                button: true,
                child: MouseRegion(
                  cursor: _captchaLoading || _loading
                      ? SystemMouseCursors.basic
                      : SystemMouseCursors.click,
                  child: GestureDetector(
                    onTap: _captchaLoading || _loading ? null : _refreshCaptcha,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: fill,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: border, width: 1),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(5),
                        child: Opacity(
                          opacity: _captchaLoading ? 0.58 : 1,
                          child: Center(
                            child: _captchaBytes == null
                                ? const SizedBox(width: 120, height: 35)
                                : LoginCaptchaImage(
                                    mode: _authMode,
                                    child: Image.memory(
                                      _captchaBytes!,
                                      width: _authMode == AuthMode.mobile
                                          ? 140
                                          : 120,
                                      height: _authMode == AuthMode.mobile
                                          ? 56
                                          : 35,
                                      fit: BoxFit.contain,
                                      alignment: Alignment.center,
                                      gaplessPlayback: true,
                                      filterQuality: FilterQuality.low,
                                      semanticLabel: _authMode == AuthMode.mobile
                                          ? '${AuthMode.mobile.displayName}验证码'
                                          : _captchaImageLabel,
                                      errorBuilder: (_, _, _) =>
                                          const SizedBox(width: 120, height: 35),
                                    ),
                                  ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildErrorBox() {
    return Semantics(
      liveRegion: true,
      container: true,
      label: _error,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 18),
        child: Align(
          alignment: Alignment.centerLeft,
          child: Text(
            _error,
            style: _loginFont(
              const TextStyle(
                color: Color(0xFFC43245),
                fontSize: 12,
                fontWeight: FontWeight.w400,
                height: 1.5,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSubmitButton() {
    return SizedBox(
      height: 42,
      child: TextButton(
        onPressed: _loading ? null : _pressLogin,
        style: TextButton.styleFrom(
          minimumSize: Size.zero,
          padding: EdgeInsets.zero,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          foregroundColor: Theme.of(context).colorScheme.onPrimary,
          backgroundColor: Theme.of(context).colorScheme.primary,
          disabledBackgroundColor: Theme.of(context).colorScheme.primary,
          disabledForegroundColor: Theme.of(context).colorScheme.onPrimary,
          overlayColor: Colors.transparent,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
          shadowColor: defaultTargetPlatform == TargetPlatform.iOS
              ? const Color(0x260475CC)
              : const Color(0x330475CC),
          elevation: defaultTargetPlatform == TargetPlatform.iOS ? 2 : 7,
          textStyle: _loginFont(
            const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              height: 1,
            ),
          ),
        ),
        child: const Text(AuthenticationCopy.login),
      ),
    );
  }

  Widget _buildSavedAccounts() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = (constraints.maxWidth - 7) / 2;
        return Wrap(
          spacing: 7,
          runSpacing: 7,
          children: [
            for (final account in widget.savedAccounts)
              SizedBox(
                width: width,
                child: TextButton(
                  onPressed: _loading ? null : () => _selectAccount(account),
                  style: TextButton.styleFrom(
                    minimumSize: Size.zero,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 8,
                    ),
                    alignment: Alignment.centerLeft,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    foregroundColor: _isDark
                        ? const Color(0xFFE5EFFF)
                        : const Color(0xFF075FA5),
                    backgroundColor: EcjtuColors.surfaceFrom(
                      context,
                      _isDark
                          ? const Color(0xFF131E32)
                          : const Color(0xFFF4FAFF),
                    ),
                    disabledForegroundColor: _isDark
                        ? const Color(0xFFE5EFFF)
                        : const Color(0xFF075FA5),
                    overlayColor: Colors.transparent,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(6),
                      side: BorderSide(
                        color: EcjtuColors.borderFrom(
                          context,
                          _isDark
                              ? const Color(0xFF34445F)
                              : const Color(0xFFCFE1EF),
                        ),
                      ),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        account.studentName.isEmpty
                            ? account.studentId
                            : account.studentName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: _loginFont(
                          const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            height: 1.2,
                          ),
                        ),
                      ),
                      Text(
                        AuthModeDetails.originalLoginSystem ? '${account.studentId} · ${account.authMode.displayName}' : account.studentId,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: _loginFont(
                          TextStyle(
                            color: _isDark
                                ? const Color(0xFFAEBED2)
                                : const Color(0xFF667085),
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            height: 1.2,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _buildLoginWait({bool overlay = false, bool backgroundOnly = false}) {
    final dark = _isDark;
    final detail = switch (_authMode) {
      AuthMode.cas => AuthenticationCopy.completingCasAuthentication,
      AuthMode.mobile || AuthMode.jwxt => '',
    };
    final title = AuthenticationCopy.loginWaitTitle(_authMode);
    final mobile = [
      TargetPlatform.android,
      TargetPlatform.iOS,
    ].contains(Theme.of(context).platform);
    return ColoredBox(
      color: overlay
          ? Colors.transparent
          : EcjtuColors.surfaceFrom(
              context,
              dark ? const Color(0xFF0D161D) : Colors.white,
            ),
      child: backgroundOnly
          ? const SizedBox.expand()
          : Align(
              alignment: mobile ? const Alignment(0, -.12) : Alignment.center,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _buildBrand(
                      color: dark
                          ? const Color(0xFFEAF4FF)
                          : const Color(0xFF0668B4),
                      badgeBackground: EcjtuColors.surfaceFrom(
                        context,
                        dark
                            ? const Color(0xFF173457)
                            : const Color(0xFFEDF7FF),
                      ),
                      badgeBorder: dark
                          ? const Color(0xFF4D78A5)
                          : const Color(0xFF8FC5E8),
                      wordFontSize: 23,
                      brandFontSize: 23,
                    ),
                    const SizedBox(height: 14),
                    Text(
                      title,
                      style: _loginFont(
                        TextStyle(
                          color: dark
                              ? const Color(0xFFF4F7FF)
                              : const Color(0xFF163A57),
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          height: 1.2,
                        ),
                      ),
                    ),
                    if (detail.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      Text(
                        detail,
                        style: _loginFont(
                          TextStyle(
                            color: EcjtuColors.mutedFrom(
                              context,
                              dark
                                  ? const Color(0xFFA9B8D0)
                                  : const Color(0xFF667085),
                            ),
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            height: 1.6,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),
                    const _AuthenticationSpinner(),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _inputChrome({
    required Widget child,
    Color? background,
    FocusNode? focusNode,
  }) {
    Widget content() => Builder(
      builder: (context) {
        final focused = focusNode?.hasFocus ?? Focus.of(context).hasFocus;
        final dark = _isDark;
        final border = focused
            ? const Color(0xFF0475CC)
            : (EcjtuColors.borderFrom(
                context,
                dark ? const Color(0xFF34445F) : const Color(0xFFCBD9E4),
              ));
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: focusNode == null ? null : focusNode.requestFocus,
          child: Container(
            width: double.infinity,
            height: 42,
            alignment: Alignment.centerLeft,
            decoration: BoxDecoration(
              color:
                  background ??
                  (EcjtuColors.surfaceFrom(
                    context,
                    dark ? const Color(0xFF131E32) : Colors.white,
                  )),
              borderRadius: BorderRadius.circular(7),
              border: Border.all(color: border, width: 1),
              boxShadow: focused
                  ? [
                      BoxShadow(
                        color: const Color(0x1A0475CC),
                        blurRadius: defaultTargetPlatform == TargetPlatform.iOS
                            ? 4
                            : 0,
                        spreadRadius:
                            defaultTargetPlatform == TargetPlatform.iOS ? 1 : 3,
                      ),
                    ]
                  : null,
            ),
            child: child,
          ),
        );
      },
    );
    return Focus(
      child: focusNode == null
          ? content()
          : ListenableBuilder(
              listenable: focusNode,
              builder: (context, _) => content(),
            ),
    );
  }

  InputDecoration _bareInputDecoration() {
    return const InputDecoration(
      isCollapsed: true,
      isDense: true,
      filled: false,
      border: InputBorder.none,
      enabledBorder: InputBorder.none,
      disabledBorder: InputBorder.none,
      focusedBorder: InputBorder.none,
      errorBorder: InputBorder.none,
      focusedErrorBorder: InputBorder.none,
      contentPadding: EdgeInsets.symmetric(horizontal: 11),
    );
  }

  void _clearError() {
    if (_error.isNotEmpty) setState(() => _error = '');
  }

  void _selectAccount(AccountIdentity account) {
    setState(() {
      _mobileCaptchaRequired = false;
      ++_captchaRequestRevision;
      _captchaLoading = false;
      _studentIdController.text = account.studentId;
      _authMode = AuthModeDetails.originalLoginSystem ? (account.authMode) : AuthMode.mobile;
      _passwordController.clear();
      _captchaController.clear();
      _captchaBytes = null;
      _captchaImageLabel = AuthenticationCopy.jwxtCaptcha;
      _error = '';
    });
    if (_authMode == AuthMode.jwxt) _refreshCaptcha();
  }

  void _selectMode(AuthMode mode) {
    if (_authMode == mode) return;
    setState(() {
      _mobileCaptchaRequired = false;
      ++_captchaRequestRevision;
      _captchaLoading = false;
      _authMode = mode;
      _error = '';
      _passwordController.clear();
      _captchaController.clear();
      _captchaBytes = null;
      _captchaImageLabel = AuthenticationCopy.jwxtCaptcha;
    });
    if (mode == AuthMode.jwxt) _refreshCaptcha();
  }

  Future<void> _refreshCaptcha() async {
    final mode = _authMode;
    final callback = mode == AuthMode.mobile
        ? widget.onRefreshMobileCaptcha
        : widget.onPrepareCaptcha;
    if (callback == null || !_requiresCaptcha) {
      return;
    }
    final revision = ++_captchaRequestRevision;
    setState(() {
      _captchaLoading = true;
      _captchaController.clear();
      _captchaImageLabel = AuthenticationCopy.captchaLoading;
      _error = '';
    });
    try {
      final challenge = await callback(_studentIdController.text.trim());
      if (!mounted || revision != _captchaRequestRevision || _authMode != mode)
        return;
      setState(() {
        _captchaBytes = challenge.bytes;
        _captchaLoading = false;
        _captchaImageLabel = AuthenticationCopy.jwxtCaptcha;
        _captchaController.clear();
      });
    } catch (error) {
      if (!mounted || revision != _captchaRequestRevision || _authMode != mode)
        return;
      setState(() {
        _captchaLoading = false;
        _captchaImageLabel = AuthenticationCopy.captchaLoadFailed;
        final message = error.toString().replaceFirst('Bad state: ', '');
        _error = message.isEmpty
            ? AuthenticationCopy.captchaLoadFailed
            : message;
      });
    }
  }

  Future<void> _submit() async {
    final callback = widget.onLogin;
    if (callback == null || _loading) return;
    if (_studentIdController.text.trim().isEmpty ||
        _passwordController.text.isEmpty) {
      setState(
        () => _error = _studentIdController.text.trim().isEmpty
            ? '请输入学号'
            : '请输入密码',
      );
      return;
    }
    if (_requiresCaptcha && (_captchaLoading || _captchaBytes == null)) return;
    if (_authMode == AuthMode.mobile &&
        _mobileCaptchaRequired &&
        _captchaController.text.trim().length != 4) {
      setState(() => _error = '请输入四位验证码');
      return;
    }
    if (!_legalAccepted) {
      setState(() => _error = AuthenticationCopy.acceptLegal);
      _legalFocusNode.requestFocus();
      return;
    }
    final studentId = _studentIdController.text.trim();
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _loading = true;
      _error = '';
    });
    try {
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
      await callback(
        studentId: studentId,
        authMode: _authMode,
        password: _passwordController.text,
        captcha: _captchaController.text.trim(),
        remember: _remember,
      );
    } catch (error) {
      if (!mounted) return;
      if (_authMode == AuthMode.mobile &&
          error is AuthenticationException &&
          error.code == 'MOBILE_CAPTCHA_REQUIRED') {
        setState(() {
          _loading = false;
          _mobileCaptchaRequired = true;
          _captchaBytes = error.captcha?.bytes;
          _captchaController.clear();
          _error = error.message;
        });
        if (_captchaBytes == null) unawaited(_refreshCaptcha());
        return;
      }
      setState(() {
        _loading = false;
        _error = error.toString().replaceFirst('Bad state: ', '');
      });
      if (_authMode == AuthMode.jwxt) _refreshCaptcha();
    }
  }

  Future<T?> _showAnimatedDialog<T>({
    required WidgetBuilder builder,
    Color barrierColor = const Color(0x7A091826),
  }) {
    const cardCurve = Cubic(0.2, 0.8, 0.2, 1.0);
    return showGeneralDialog<T>(
      context: context,
      useRootNavigator: !EcjtuPaneDialogScope.contains(context),
      barrierDismissible: true,
      barrierLabel: AuthenticationCopy.close,
      barrierColor: Colors.transparent,
      transitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (dialogContext, _, _) {
        final media = MediaQuery.of(dialogContext);
        return MediaQuery(
          data: media.copyWith(
            padding: EdgeInsets.zero,
            viewPadding: EdgeInsets.zero,
            viewInsets: EdgeInsets.zero,
          ),
          child: DefaultTextStyle.merge(
            style: _loginFont(
              const TextStyle(
                height: 1.65,
                leadingDistribution: TextLeadingDistribution.even,
              ),
            ),
            child: builder(dialogContext),
          ),
        );
      },
      transitionBuilder: (dialogContext, animation, _, child) {
        if (animation.status == AnimationStatus.reverse) {
          return const SizedBox.shrink();
        }
        final fade = CurvedAnimation(
          parent: animation,
          curve: const Interval(0, 180 / 220, curve: Curves.easeOut),
        );
        final card = CurvedAnimation(parent: animation, curve: cardCurve);
        return Stack(
          fit: StackFit.expand,
          children: [
            FadeTransition(
              opacity: fade,
              child: GestureDetector(
                onTap: () => Navigator.of(dialogContext).maybePop(),
                child: ColoredBox(color: barrierColor),
              ),
            ),
            AnimatedBuilder(
              animation: card,
              child: child,
              builder: (context, cardChild) {
                final value = card.value;
                return Opacity(
                  opacity: value.clamp(0.0, 1.0),
                  child: Align(
                    alignment: Alignment.center,
                    child: Transform.translate(
                      offset: Offset(0, 8 * (1 - value)),
                      child: cardChild,
                    ),
                  ),
                );
              },
            ),
          ],
        );
      },
    );
  }

  Future<void> _showAuthGuide() {
    return _showAnimatedDialog(
      builder: (context) {
        final dark = Theme.of(context).brightness == Brightness.dark;
        final size = MediaQuery.sizeOf(context);
        final width = math.min(420.0, math.max(1.0, size.width - 44));
        final height = math.min(560.0, math.max(1.0, size.height - 44));
        return Align(
          alignment: Alignment.center,
          widthFactor: 1,
          heightFactor: 1,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 22),
            child: Material(
              color: EcjtuColors.surfaceFrom(
                context,
                dark ? const Color(0xFF111D2F) : Colors.white,
              ),
              surfaceTintColor: Colors.transparent,
              elevation: 18,
              shadowColor: const Color.fromRGBO(17, 52, 78, 0.24),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
                side: BorderSide(
                  color: EcjtuColors.borderFrom(
                    context,
                    dark ? const Color(0xFF30445C) : const Color(0xFFCDDDEA),
                  ),
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: SizedBox(
                width: width,
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: height),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        constraints: const BoxConstraints(minHeight: 52),
                        padding: const EdgeInsets.symmetric(horizontal: 18),
                        decoration: BoxDecoration(
                          border: Border(
                            bottom: BorderSide(
                              color: EcjtuColors.borderFrom(
                                context,
                                dark
                                    ? const Color(0xFF30445C)
                                    : const Color(0xFFDBE5ED),
                              ),
                            ),
                          ),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                AuthenticationCopy.loginModeDescription,
                                style: _loginFont(
                                  TextStyle(
                                    color: EcjtuColors.textFrom(
                                      context,
                                      dark
                                          ? const Color(0xFFEDF5FF)
                                          : const Color(0xFF17344C),
                                    ),
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                    height: 1.3,
                                    leadingDistribution:
                                        TextLeadingDistribution.even,
                                  ),
                                ),
                                strutStyle: _lockedStrut(
                                  const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                    height: 1.3,
                                  ),
                                ),
                              ),
                            ),
                            Semantics(
                              label: AuthenticationCopy.close,
                              button: true,
                              child: TextButton(
                                onPressed: () => Navigator.of(context).pop(),
                                style: TextButton.styleFrom(
                                  minimumSize: const Size(32, 32),
                                  padding: EdgeInsets.zero,
                                  foregroundColor: EcjtuColors.mutedFrom(
                                    context,
                                    dark
                                        ? const Color(0xFF9BB3CD)
                                        : const Color(0xFF62768A),
                                  ),
                                  overlayColor: Colors.transparent,
                                ),
                                child: const Text(
                                  '×',
                                  style: TextStyle(fontSize: 20, height: 1),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Flexible(
                        child: ScrollConfiguration(
                          behavior: ScrollConfiguration.of(
                            context,
                          ).copyWith(scrollbars: false),
                          child: ListView(
                            shrinkWrap: true,
                            padding: const EdgeInsets.fromLTRB(18, 4, 18, 18),
                            children: [
                              _guideSection(
                                context,
                                AuthenticationCopy.mobile,
                                AuthenticationCopy.mobileGuide,
                              ),
                              _guideSection(
                                context,
                                AuthenticationCopy.cas,
                                AuthenticationCopy.casGuide,
                              ),
                              _guideSection(
                                context,
                                AuthenticationCopy.jwxt,
                                AuthenticationCopy.jwxtGuide,
                                last: true,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _guideSection(
    BuildContext context,
    String title,
    String body, {
    bool last = false,
  }) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: BoxDecoration(
        border: last
            ? null
            : Border(
                bottom: BorderSide(
                  color: EcjtuColors.borderFrom(
                    context,
                    dark ? const Color(0xFF30445C) : const Color(0xFFE3EBF1),
                  ),
                ),
              ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: _loginFont(
              TextStyle(
                color: EcjtuColors.textFrom(
                  context,
                  dark ? const Color(0xFFEDF5FF) : const Color(0xFF17344C),
                ),
                fontSize: 15,
                fontWeight: FontWeight.w700,
                height: 1.45,
                leadingDistribution: TextLeadingDistribution.even,
              ),
            ),
            strutStyle: _lockedStrut(
              const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                height: 1.45,
              ),
            ),
          ),
          const SizedBox(height: 5),
          Text(
            body,
            style: _loginFont(
              TextStyle(
                color: dark ? const Color(0xFFAEBED2) : const Color(0xFF5E7182),
                fontSize: 14,
                fontWeight: FontWeight.w500,
                height: 1.65,
                leadingDistribution: TextLeadingDistribution.even,
              ),
            ),
            strutStyle: _lockedStrut(
              const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                height: 1.65,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showTerms() =>
      _showLegalDocument(authenticationLegalDocuments['terms']!);

  Future<void> _showPrivacy() =>
      _showLegalDocument(authenticationLegalDocuments['privacy']!);

  Future<void> _showLegalDocument(AuthenticationLegalDocument document) {
    return _showAnimatedDialog(
      barrierColor: const Color(0x7A081828),
      builder: (dialogContext) {
        final size = MediaQuery.sizeOf(dialogContext);
        final dark = Theme.of(dialogContext).brightness == Brightness.dark;
        final compact = EcjtuMetrics.isCompact(size);
        final maxHeight = math.min(
          compact ? 576.0 : 720.0,
          math.max(1.0, size.height - (compact ? 24.0 : 48.0)),
        );
        final border = EcjtuColors.borderFrom(
          context,
          dark ? const Color(0xFF293851) : const Color(0xFFE4E7EC),
        );
        final surface = EcjtuColors.surfaceFrom(
          context,
          EcjtuGlass.of(context).content,
        );
        return Align(
          alignment: Alignment.center,
          widthFactor: 1,
          heightFactor: 1,
          child: Padding(
            padding: EdgeInsets.all(compact ? 12 : 24),
            child: Material(
              color: surface,
              surfaceTintColor: Colors.transparent,
              elevation: 24,
              shadowColor: dark
                  ? const Color.fromRGBO(0, 0, 0, 0.42)
                  : const Color.fromRGBO(17, 52, 78, 0.24),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
                side: BorderSide(color: border),
              ),
              clipBehavior: Clip.hardEdge,
              child: SizedBox(
                width: math.min(
                  compact ? 400.0 : 920.0,
                  math.max(1.0, size.width - (compact ? 24.0 : 48.0)),
                ),
                height: maxHeight,
                child: Column(
                  children: [
                    _buildLegalDialogHeader(
                      dialogContext,
                      document.title,
                      dark,
                    ),
                    Expanded(
                      child: ScrollConfiguration(
                        behavior: ScrollConfiguration.of(
                          context,
                        ).copyWith(scrollbars: false),
                        child: EcjtuDocumentScrollView(
                          padding: EdgeInsets.fromLTRB(
                            compact ? 16 : 22,
                            compact ? 16 : 20,
                            compact ? 16 : 22,
                            compact ? 16 : 26,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              RepaintBoundary(
                                child: _buildLegalLead(
                                  document.subtitle,
                                  dark,
                                  compact,
                                ),
                              ),
                              const SizedBox(height: 18),
                              RepaintBoundary(
                                child: _buildLegalLead(
                                  document.lead,
                                  dark,
                                  compact,
                                ),
                              ),
                              for (
                                var sectionIndex = 0;
                                sectionIndex < document.sections.length;
                                sectionIndex++
                              ) ...[
                                const SizedBox(height: 18),
                                RepaintBoundary(
                                  child: _buildLegalSection(
                                    document.sections[sectionIndex],
                                    dark,
                                    compact,
                                    sectionIndex == 0,
                                    sectionIndex ==
                                        document.sections.length - 1,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildLegalDialogHeader(
    BuildContext context,
    String title,
    bool dark,
  ) {
    final border = EcjtuColors.borderFrom(
      context,
      dark ? const Color(0xFF293851) : const Color(0xFFE4E7EC),
    );
    final ink = EcjtuColors.textFrom(
      context,
      dark ? const Color(0xFFEDF4FF) : const Color(0xFF101828),
    );
    final muted = EcjtuColors.mutedFrom(
      context,
      dark ? const Color(0xFF9EACC3) : const Color(0xFF667085),
    );
    return Container(
      padding: const EdgeInsets.fromLTRB(22, 20, 12, 20),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: border)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: _loginFont(
                TextStyle(
                  color: ink,
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  height: 1.3,
                  leadingDistribution: TextLeadingDistribution.even,
                ),
              ),
              strutStyle: _lockedStrut(
                const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  height: 1.3,
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Semantics(
            label: AuthenticationCopy.close,
            button: true,
            child: TextButton(
              onPressed: () => Navigator.of(context).pop(),
              style: TextButton.styleFrom(
                foregroundColor: muted,
                minimumSize: const Size(34, 34),
                padding: EdgeInsets.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                shape: const CircleBorder(),
                overlayColor: Colors.transparent,
              ),
              child: const Text(
                '×',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w400,
                  height: 1,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLegalLead(String text, bool dark, bool compact) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
      decoration: BoxDecoration(
        border: Border(
          left: BorderSide(
            color: dark ? const Color(0xFF61ADFF) : const Color(0xFF1976B8),
            width: 3,
          ),
        ),
        color: EcjtuColors.surfaceFrom(
          context,
          dark ? const Color(0xFF122942) : const Color(0xFFF2F8FC),
        ),
      ),
      child: Text(
        text,
        style: _loginFont(
          TextStyle(
            color: EcjtuColors.mutedFrom(
              context,
              dark ? const Color(0xFFC3D7E8) : const Color(0xFF36596F),
            ),
            fontSize: 13,
            fontWeight: FontWeight.w500,
            height: 1.78,
            leadingDistribution: TextLeadingDistribution.even,
          ),
        ),
        strutStyle: _lockedStrut(
          const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w500,
            height: 1.78,
          ),
        ),
      ),
    );
  }

  Widget _buildLegalSection(
    AuthenticationLegalSection section,
    bool dark,
    bool compact,
    bool first,
    bool last,
  ) {
    final border = EcjtuColors.borderFrom(
      context,
      dark ? const Color(0xFF2B4058) : const Color(0xFFDCE7EF),
    );
    final titleColor = EcjtuColors.textFrom(
      context,
      dark ? const Color(0xFFDDECFA) : const Color(0xFF173F5F),
    );
    final bodyColor = dark ? const Color(0xFFBDCDDD) : const Color(0xFF4A6071);
    final children = <Widget>[
      Text(
        section.title,
        style: _loginFont(
          TextStyle(
            color: titleColor,
            fontSize: compact ? 14 : 15,
            fontWeight: FontWeight.w700,
            height: 1.45,
            leadingDistribution: TextLeadingDistribution.even,
          ),
        ),
        strutStyle: _lockedStrut(
          TextStyle(
            fontSize: compact ? 14 : 15,
            fontWeight: FontWeight.w700,
            height: 1.45,
          ),
        ),
      ),
    ];
    for (final block in section.blocks) {
      if (block.type == AuthenticationLegalBlockType.paragraph) {
        if (children.length > 1) children.add(const SizedBox(height: 11));
        children.add(
          Text(
            block.text,
            style: _loginFont(
              TextStyle(
                color: bodyColor,
                fontSize: compact ? 12 : 13,
                fontWeight: FontWeight.w500,
                height: 1.82,
                leadingDistribution: TextLeadingDistribution.even,
              ),
            ),
            strutStyle: _lockedStrut(
              TextStyle(
                fontSize: compact ? 12 : 13,
                fontWeight: FontWeight.w500,
                height: 1.82,
              ),
            ),
          ),
        );
      } else if (block.type == AuthenticationLegalBlockType.list) {
        children.add(const SizedBox(height: 11));
        children.add(
          Padding(
            padding: const EdgeInsets.only(left: 22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var index = 0; index < block.items.length; index++) ...[
                  if (index > 0) const SizedBox(height: 8),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '•',
                        style: _loginFont(
                          TextStyle(
                            color: bodyColor,
                            fontSize: compact ? 12 : 13,
                            height: 1.75,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          block.items[index],
                          style: _loginFont(
                            TextStyle(
                              color: bodyColor,
                              fontSize: compact ? 12 : 13,
                              fontWeight: FontWeight.w500,
                              height: 1.75,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        );
      } else {
        children.add(const SizedBox(height: 11));
        children.add(_buildLegalTable(block, dark, compact));
      }
    }
    return Container(
      padding: EdgeInsets.only(
        top: first ? 0 : (compact ? 17 : 20),
        left: 1,
        right: 1,
        bottom: last ? 0 : (compact ? 17 : 20),
      ),
      decoration: BoxDecoration(
        border: last ? null : Border(bottom: BorderSide(color: border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }

  Widget _buildLegalTable(
    AuthenticationLegalBlock block,
    bool dark,
    bool compact,
  ) {
    final border = EcjtuColors.borderFrom(
      context,
      dark ? const Color(0xFF2D435A) : const Color(0xFFD8E3EB),
    );
    final wrapBorder = EcjtuColors.borderFrom(
      context,
      dark ? const Color(0xFF30475F) : const Color(0xFFCEDDE8),
    );
    final headerColor = dark
        ? const Color(0xFFDCECFF)
        : const Color(0xFF214A66);
    final firstColor = EcjtuColors.textFrom(
      context,
      dark ? const Color(0xFFD4E6F7) : const Color(0xFF294C63),
    );
    final bodyColor = dark ? const Color(0xFFC7D7E7) : const Color(0xFF40586A);
    final rowColor = EcjtuColors.surfaceFrom(
      context,
      dark ? const Color(0xFF101D30) : Colors.white,
    );
    final headerBackground = EcjtuColors.surfaceFrom(
      context,
      dark ? const Color(0xFF162C45) : const Color(0xFFEEF6FB),
    );
    return RepaintBoundary(
      child: Container(
        width: double.infinity,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          border: Border.all(color: wrapBorder),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Table(
          defaultColumnWidth: const FlexColumnWidth(),
          border: TableBorder(
            horizontalInside: BorderSide(color: border),
            verticalInside: BorderSide(color: border),
          ),
          defaultVerticalAlignment: TableCellVerticalAlignment.top,
          children: [
            TableRow(
              decoration: BoxDecoration(color: headerBackground),
              children: [
                for (final column in block.columns)
                  _buildLegalTableCell(
                    column,
                    headerColor,
                    compact,
                    bold: true,
                  ),
              ],
            ),
            for (final row in block.rows)
              TableRow(
                decoration: BoxDecoration(color: rowColor),
                children: [
                  for (var index = 0; index < block.columns.length; index++)
                    _buildLegalTableCell(
                      index < row.length ? row[index] : '',
                      index == 0 ? firstColor : bodyColor,
                      compact,
                      bold: index == 0,
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildLegalTableCell(
    String text,
    Color color,
    bool compact, {
    required bool bold,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
      child: Text(
        text,
        softWrap: true,
        overflow: TextOverflow.visible,
        style: _loginFont(
          TextStyle(
            color: color,
            fontSize: compact ? 11 : 12,
            fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
            height: 1.65,
          ),
        ),
      ),
    );
  }

  bool get _isDark => Theme.of(context).brightness == Brightness.dark;

  Color get _titleColor => EcjtuColors.textFrom(
    context,
    _isDark ? const Color(0xFFF4F7FF) : const Color(0xFF172B3A),
  );

  TextStyle get _fieldLabelStyle => _loginFont(
    TextStyle(
      color: EcjtuColors.mutedFrom(
        context,
        _isDark ? const Color(0xFFC5D2E5) : const Color(0xFF344054),
      ),
      fontSize: 14,
      fontWeight: FontWeight.w600,
      height: 1.2,
    ),
  );

  TextStyle get _rememberTextStyle => _loginFont(
    TextStyle(
      color: EcjtuColors.mutedFrom(
        context,
        _isDark ? const Color(0xFFC5D2E5) : const Color(0xFF475467),
      ),
      fontSize: 14,
      fontWeight: FontWeight.w400,
      height: 1.4,
    ),
  );

  TextStyle get _consentCheckTextStyle => _loginFont(
    TextStyle(
      color: EcjtuColors.mutedFrom(
        context,
        _isDark ? const Color(0xFFC5D2E5) : const Color(0xFF475467),
      ),
      fontSize: 14,
      fontWeight: FontWeight.w400,
      height: 1.4,
    ),
  );

  TextStyle get _legalTextStyle => _loginFont(
    TextStyle(
      color: EcjtuColors.mutedFrom(
        context,
        _isDark ? const Color(0xFFC5D2E5) : const Color(0xFF667085),
      ),
      fontSize: 12,
      fontWeight: FontWeight.w400,
      height: 1.4,
    ),
  );

  TextStyle get _inputStyle => _loginFont(
    TextStyle(
      color: EcjtuColors.textFrom(
        context,
        _isDark ? const Color(0xFFEAF1FF) : const Color(0xFF1F2937),
      ),
      fontSize: 15,
      fontWeight: FontWeight.w600,
      letterSpacing: 0,
      leadingDistribution: TextLeadingDistribution.even,
    ),
  );

  StrutStyle get _inputStrutStyle => StrutStyle(
    fontSize: 15,
    fontWeight: FontWeight.w600,
    height: 1.2,
    leading: 0,
    forceStrutHeight: true,
    leadingDistribution: TextLeadingDistribution.even,
  );

  StrutStyle _lockedStrut(TextStyle style) => StrutStyle(
    fontSize: style.fontSize,
    fontWeight: style.fontWeight,
    height: style.height,
    leading: 0,
    forceStrutHeight: true,
    leadingDistribution: TextLeadingDistribution.even,
  );
}

class _LoginInfoIcon extends StatelessWidget {
  const _LoginInfoIcon({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 15,
      height: 15,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: color, width: 1),
      ),
      child: Text(
        'i',
        style: TextStyle(
          color: color,
          fontSize: 9,
          fontWeight: FontWeight.w700,
          height: 1,
          fontFamilyFallback: const ['NotoSansSC', 'Microsoft YaHei'],
        ),
      ),
    );
  }
}

class _AuthenticationSpinner extends StatefulWidget {
  const _AuthenticationSpinner();

  @override
  State<_AuthenticationSpinner> createState() => _AuthenticationSpinnerState();
}

class _AuthenticationSpinnerState extends State<_AuthenticationSpinner>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 800),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return RotationTransition(
      turns: _controller,
      child: CustomPaint(
        size: const Size(26, 26),
        painter: _AuthenticationSpinnerPainter(
          track: dark ? const Color(0xFF29445F) : const Color(0xFFD8EAF7),
          accent: const Color(0xFF0475CC),
        ),
      ),
    );
  }
}

class _AuthenticationSpinnerPainter extends CustomPainter {
  const _AuthenticationSpinnerPainter({
    required this.track,
    required this.accent,
  });

  final Color track;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 3.0;
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) - stroke) / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);
    final trackPaint = Paint()
      ..color = track
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.butt
      ..isAntiAlias = true;
    canvas.drawCircle(center, radius, trackPaint);
    final accentPaint = Paint()
      ..color = accent
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.butt
      ..isAntiAlias = true;
    canvas.drawArc(rect, -math.pi / 2, math.pi / 2, false, accentPaint);
  }

  @override
  bool shouldRepaint(covariant _AuthenticationSpinnerPainter oldDelegate) {
    return oldDelegate.track != track || oldDelegate.accent != accent;
  }
}

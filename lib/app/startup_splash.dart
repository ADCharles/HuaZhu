import 'package:liquid_glass_widgets/kyant_backdrop.dart' show NativeBackdrop;
import '../theme/source_han_fonts.dart';
import '../platform/ios_platform.dart';
import '../widgets/ecjtu_ios_navigation.dart';
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import '../widgets/mobile_chrome_shader_warm_up.dart';

import 'package:flutter/gestures.dart'
    show PointerEvent, PointerSignalEvent, PointerPanZoomStartEvent;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';
import 'package:tdesign_flutter/tdesign_flutter.dart' show TDTheme;

import '../platform/windows_close.dart';
import '../platform/windows_web_pane.dart';
import '../theme/ecjtu_theme.dart';
import '../theme/ecjtu_glass.dart';
import '../widgets/ecjtu_icon.dart';

class StartupSplashHost extends StatefulWidget {
  const StartupSplashHost({super.key, required this.child});

  final Widget child;

  static void contentReady(BuildContext context, {bool nativeTabs = false}) {
    context.findAncestorStateOfType<_StartupSplashHostState>()?._contentLaidOut(
      nativeTabs: nativeTabs,
    );
  }

  @override
  State<StartupSplashHost> createState() => _StartupSplashHostState();
}

class _StartupSplashHostState extends State<StartupSplashHost> {
  bool _visible = true;
  bool _firstFrameDeferred = false;
  bool _assetsReady = false;
  bool _contentReady = false;
  bool _waitingForTabs = false;
  bool _finishing = false;
  Future<void>? _chromeIcons;
  bool _warmingChrome = false;

  @override
  void initState() {
    super.initState();
    if (Platform.isAndroid) NativeBackdrop.beginStartup();
    WindowsClose.startupCoverVisible.value = true;
    WindowsClose.startupCoverOpacity.value = 1;
    if (Platform.isIOS) {
      IosPlatform.nativeTabBarHeight.addListener(_tryFinish);
    }
    if (Platform.isAndroid || Platform.isIOS) {
      WidgetsBinding.instance.deferFirstFrame();
      _firstFrameDeferred = true;
    }
  }

  bool _preparing = false;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_preparing) return;
    _preparing = true;
    unawaited(_prepare());
  }

  Future<void> _prepare() async {
    try {
      await EcjtuIconPictures.load('huazhu_startup');
    } catch (error, stack) {
      FlutterError.reportError(FlutterErrorDetails(exception: error, stack: stack));
    } finally {
      _releaseFirstFrame();
    }
    if (!mounted) return;
    final icons = _warmIcons();
    if (Platform.isAndroid || Platform.isIOS) {
      // TDCell parses both scheme maps synchronously on its first build.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) TDTheme.defaultData();
      });
    }
    if (Platform.isAndroid && !ui.ImageFilter.isShaderFilterSupported) {
      _chromeIcons = icons;
      unawaited(
        const MobileChromeShaderWarmUp().execute().catchError(_chromeError),
      );
    }
    if (IosPlatform.usesNativeTabs) {
      try {
        await IosNavigationIcons.prepare();
      } catch (error, stack) {
        FlutterError.reportError(FlutterErrorDetails(exception: error, stack: stack));
      }
    }
    if (!mounted) return;
    _assetsReady = true;
    _tryFinish();
  }

  Future<void> _warmIcons() async {
    try {
      await EcjtuIconPictures.prepare();
    } catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'startup icon preparation',
        ),
      );
    }
  }

  void _contentLaidOut({required bool nativeTabs}) {
    if (!_visible || _contentReady) return;
    _waitingForTabs = nativeTabs;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _contentReady = true;
      _tryFinish();
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _tryFinish() {
    if (!mounted ||
        !_visible ||
        _finishing ||
        !_assetsReady ||
        !_contentReady ||
        (_waitingForTabs && IosPlatform.nativeTabBarHeight.value == null)) {
      return;
    }
    _finishing = true;
    if (Platform.isAndroid) {
      unawaited(_finishAndroid());
      return;
    }
    if (!Platform.isIOS) {
      _dismiss();
      return;
    }
    unawaited(() async {
      // UIKit platform views must be attached to measure their actual height.
      // Keep the native window cover above those frames until layout settles.
      await WidgetsBinding.instance.waitUntilFirstFrameRasterized;
      await WidgetsBinding.instance.endOfFrame;
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
      await IosPlatform.finishStartup();
      if (mounted) _dismiss();
    }());
  }

  Future<void> _finishAndroid() async {
    // The texture producer can only submit its first buffer after layout.
    await WidgetsBinding.instance.waitUntilFirstFrameRasterized;
    if (!mounted) return;
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    await NativeBackdrop.settleStartup().timeout(
      const Duration(seconds: 3),
      onTimeout: NativeBackdrop.cancelStartup,
    );
    if (!mounted) return;
    await WidgetsBinding.instance.endOfFrame;
    if (mounted) _dismiss();
  }

  void _dismiss() {
    WindowsClose.startupCoverOpacity.value = 0;
    WindowsClose.startupCoverVisible.value = false;
    setState(() => _visible = false);

    final icons = _chromeIcons;
    if (icons == null) return;
    _chromeIcons = null;
    final binding = WidgetsBinding.instance;
    _warmingChrome = true;
    binding.pointerRouter.addGlobalRoute(_onPointer);
    binding.addPostFrameCallback((_) {
      unawaited(
        icons
            .then((_) async {
              if (!mounted || !_warmingChrome) return;
              await const MobileChromeShaderWarmUp().warmTransitions(
                pixelRatio: View.of(context).devicePixelRatio,
                canRun: () =>
                    _warmingChrome &&
                    binding.lifecycleState == AppLifecycleState.resumed,
              );
            })
            .catchError(_chromeError)
            .whenComplete(_stopWarmUp),
      );
    });
  }

  static void _chromeError(Object error, StackTrace trace) {
    FlutterError.reportError(
      FlutterErrorDetails(
        exception: error,
        stack: trace,
        library: 'mobile chrome warm up',
      ),
    );
  }

  void _onPointer(PointerEvent event) {
    if (event.down ||
        event is PointerSignalEvent ||
        event is PointerPanZoomStartEvent) {
      _stopWarmUp();
    }
  }

  void _stopWarmUp() {
    if (!_warmingChrome) return;
    _warmingChrome = false;
    WidgetsBinding.instance.pointerRouter.removeGlobalRoute(_onPointer);
  }

  @override
  void dispose() {
    _stopWarmUp();
    if (Platform.isAndroid) NativeBackdrop.cancelStartup();
    _releaseFirstFrame();
    IosPlatform.nativeTabBarHeight.removeListener(_tryFinish);
    super.dispose();
  }

  void _releaseFirstFrame() {
    if (!_firstFrameDeferred) return;
    _firstFrameDeferred = false;
    WidgetsBinding.instance.allowFirstFrame();
  }

  @override
  Widget build(BuildContext context) {
    if (Platform.isWindows) return widget.child;
    if (Platform.isIOS) {
      return IgnorePointer(ignoring: _visible, child: widget.child);
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        ExcludeSemantics(
          excluding: _visible,
          child: IgnorePointer(ignoring: _visible, child: widget.child),
        ),
        if (_visible) const RepaintBoundary(child: StartupSplashView()),
      ],
    );
  }
}

class StartupSplashView extends StatelessWidget {
  const StartupSplashView({super.key});

  @override
  Widget build(BuildContext context) {
    if (Platform.isWindows) {
      return ValueListenableBuilder<double?>(
        valueListenable: WindowsWebPane.visibleClientWidth,
        child: const _StartupSplashContent(),
        builder: (context, width, child) => Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: width ?? double.infinity,
            height: double.infinity,
            child: child,
          ),
        ),
      );
    }
    return const _StartupSplashContent();
  }
}

class _StartupSplashContent extends StatelessWidget {
  const _StartupSplashContent();

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final surface = dark
        ? (EcjtuMetrics.phoneLayout(context)
              ? EcjtuGlass.mobileChromeFor(Brightness.dark)
              : const Color(0xFF0A0A0A))
        : Colors.white;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: surface,
        statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
        statusBarBrightness: dark ? Brightness.dark : Brightness.light,
        systemNavigationBarColor: surface,
        systemNavigationBarIconBrightness: dark
            ? Brightness.light
            : Brightness.dark,
      ),
      child: ColoredBox(
        key: const ValueKey('startup-cover-surface'),
        color: surface,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final landscape = constraints.maxWidth > constraints.maxHeight;
            final shortest = constraints.maxWidth < constraints.maxHeight
                ? constraints.maxWidth
                : constraints.maxHeight;
            final reference = landscape ? shortest : constraints.maxWidth;
            final scale = (reference / 360).clamp(0.86, 1.18);
            final iconSize = (72 * scale).clamp(62.0, 86.0);
            final titleSize = (16 * scale).clamp(14.0, 19.0);
            final gap = (12 * scale).clamp(10.0, 15.0);
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  EcjtuIcon.original('huazhu_startup', size: iconSize),
                  SizedBox(height: gap),
                  Text(
                    'HuaZhu',
                    style: TextStyle(
                      color: dark ? Colors.white : EcjtuColors.textPrimary,
                      fontFamily: switch (defaultTargetPlatform) {
                        TargetPlatform.android =>
                          bundleSourceHan ? 'StartupSourceHanBold' : null,
                        TargetPlatform.iOS => null,
                        _ => 'SourceHanSansCN',
                      },
                      fontWeight:
                          bundleSourceHan && defaultTargetPlatform == TargetPlatform.android
                          ? FontWeight.w400
                          : FontWeight.w700,
                      fontSize: titleSize,
                      height: 1.2,
                      decoration: TextDecoration.none,
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:window_manager/window_manager.dart';

import 'app/app_shell.dart';
import 'features/settings/local_settings.dart';
import 'platform/ios_platform.dart';
import 'platform/windows_close.dart';
import 'theme/ecjtu_desktop_theme.dart';
import 'theme/ecjtu_glass.dart';
import 'theme/ecjtu_theme.dart';
import 'theme/source_han_fonts.dart';
import 'widgets/ecjtu_back_to_top.dart';
import 'widgets/ecjtu_desktop_shell.dart';
import 'widgets/ecjtu_icon.dart';
import 'widgets/ecjtu_ios_keyboard_inset.dart';
import 'widgets/ecjtu_scaled_surface.dart';
import 'widgets/ecjtu_scroll_behavior.dart';
import 'widgets/ecjtu_window_caption.dart';
import 'widgets/mobile_sheet.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (Platform.isWindows) {
    await windowManager.ensureInitialized();
    await windowManager.setTitleBarStyle(TitleBarStyle.hidden);
    WindowsClose.initialize();
  }
  if (Platform.isIOS) await IosPlatform.initialize();
  if (!Platform.isIOS) await loadSourceHanSans();
  await EcjtuIconPictures.prepare();
  final settings = await SettingsStorage().read();
  runApp(HuaZhu(settings: settings));
}

class HuaZhu extends StatefulWidget {
  const HuaZhu({super.key, this.settings = const AppSettings()});
  final AppSettings settings;
  @override
  State<HuaZhu> createState() => _HuaZhuState();
}

class _HuaZhuState extends State<HuaZhu> {
  late AppSettings _settings = widget.settings;
  final _storage = SettingsStorage();
  final _themes = <Brightness, ThemeData>{};
  void _update(AppSettings next) {
    if (_settings.currentDisplayFont != next.currentDisplayFont ||
        _settings.desktopColorStyle != next.desktopColorStyle) {
      _themes.clear();
    }
    setState(() => _settings = next);
    _storage.write(next);
  }

  ThemeData _theme(Brightness value) => _themes.putIfAbsent(value, () {
    final base = EcjtuTheme.forDisplayFont(value, _settings.currentDisplayFont);
    return defaultTargetPlatform == TargetPlatform.windows
        ? EcjtuDesktopTheme.apply(base, style: _settings.desktopColorStyle)
        : base;
  });
  @override
  Widget build(BuildContext context) {
    EcjtuGlass.platformStyle = _settings.desktopColorStyle;
    return MaterialApp(
      navigatorKey: WindowsClose.navigatorKey,
      locale: const Locale('zh', 'CN'),
      supportedLocales: const [Locale('zh', 'CN')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      title: '华助',
      debugShowCheckedModeBanner: false,
      themeAnimationDuration: Duration.zero,
      theme: _theme(Brightness.light),
      darkTheme: _theme(Brightness.dark),
      themeMode: _settings.themeMode.materialMode,
      scrollBehavior: const EcjtuScrollBehavior(),
      builder: (context, child) {
        if (defaultTargetPlatform == TargetPlatform.windows) {
          return Overlay.wrap(child: EcjtuWindowsAppFrame(child: child!));
        }
        final size = MediaQuery.sizeOf(context);
        final baseTheme = Theme.of(context);
        final responsiveTheme = baseTheme.copyWith(
          textTheme: EcjtuTheme.responsiveTextTheme(baseTheme.textTheme, size),
          primaryTextTheme: EcjtuTheme.responsiveTextTheme(
            baseTheme.primaryTextTheme,
            size,
          ),
        );
        final content = Theme(
          data: EcjtuDesktopTheme.apply(
            responsiveTheme,
            style: _settings.desktopColorStyle,
            preserveTypography: true,
          ),
          child: Platform.isIOS
              ? EcjtuIosKeyboardInset(child: child ?? const SizedBox.shrink())
              : child ?? const SizedBox.shrink(),
        );
        if (Platform.isAndroid || Platform.isIOS) {
          final dark = responsiveTheme.brightness == Brightness.dark;
          final chrome = EcjtuGlass.mobileChromeFor(responsiveTheme.brightness);
          return AnnotatedRegion<SystemUiOverlayStyle>(
            value: SystemUiOverlayStyle(
              statusBarColor: Colors.transparent,
              systemStatusBarContrastEnforced: false,
              statusBarIconBrightness: dark
                  ? Brightness.light
                  : Brightness.dark,
              statusBarBrightness: dark ? Brightness.dark : Brightness.light,
              systemNavigationBarColor: Colors.transparent,
              systemNavigationBarIconBrightness: dark
                  ? Brightness.light
                  : Brightness.dark,
            ),
            child: ColoredBox(
              color: chrome,
              child: SafeArea(
                top: false,
                bottom: false,
                child: EcjtuBackToTop(
                  enabled: _settings.showBackToTop,
                  child: Overlay.wrap(child: content),
                ),
              ),
            ),
          );
        }
        return content;
      },
      home: MobileSheetUnderlay(
        child: EcjtuScaledSurface(
          scale: _settings.fullPageFontScale / 100,
          child: AppShell(settings: _settings, onSettingsChanged: _update),
        ),
      ),
    );
  }
}

class EcjtuWindowsAppFrame extends StatelessWidget {
  const EcjtuWindowsAppFrame({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final glyph = EcjtuGlass.of(context).chromeText;
    return Stack(
      children: [
        const Positioned.fill(child: EcjtuGlassBackdrop()),
        Positioned.fill(child: child),
        Positioned(
          top: 0,
          right: 0,
          child: Material(
            type: MaterialType.transparency,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                EcjtuWindowCaptionButton(
                  height: EcjtuDesktopMetrics.titleBarHeight,
                  glyph: WindowCaptionGlyph.minimize,
                  centerMinimizeGlyph: true,
                  color: glyph,
                  onPressed: windowManager.minimize,
                ),
                EcjtuWindowCaptionButton(
                  height: EcjtuDesktopMetrics.titleBarHeight,
                  trackMainWindow: true,
                  glyph: WindowCaptionGlyph.maximize,
                  color: glyph,
                  onPressed: () async {
                    if (await windowManager.isMaximized()) {
                      await windowManager.unmaximize();
                    } else {
                      await windowManager.maximize();
                    }
                  },
                ),
                EcjtuWindowCaptionButton(
                  height: EcjtuDesktopMetrics.titleBarHeight,
                  glyph: WindowCaptionGlyph.close,
                  closeButton: true,
                  color: glyph,
                  onPressed: WindowsClose.requestClose,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

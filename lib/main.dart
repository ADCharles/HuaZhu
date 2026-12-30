import 'dart:typed_data' show Uint8List;
import 'dart:ui' as glassUi;
import 'package:liquid_glass_widgets/kyant_backdrop.dart' show NativeBackdrop;
import 'widgets/ecjtu_icon.dart';
import 'widgets/mobile_sheet.dart' show MobileSheetUnderlay;
import 'widgets/ecjtu_scaled_surface.dart';
import 'theme/source_han_fonts.dart';
import 'widgets/ecjtu_ios_keyboard_inset.dart';
import 'platform/ios_platform.dart';
import 'data/ios_keychain_migration.dart';
import 'data/serialized_secure_storage.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'theme/ecjtu_glass.dart';
import 'widgets/ecjtu_scroll_behavior.dart';
import 'app/remote_notices.dart';
import 'features/arrangement/score_planner_storage.dart';
import 'widgets/ecjtu_back_to_top.dart';
import 'widgets/ecjtu_client_viewport.dart';
import 'dart:async';
import 'dart:io';
import 'dart:convert';
import 'widgets/ecjtu_image_gallery.dart';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_inappwebview_windows/flutter_inappwebview_windows.dart'
    show WindowsClientViewport;
import 'package:path_provider_windows/path_provider_windows.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences_windows/shared_preferences_windows.dart';
import 'package:window_manager/window_manager.dart';

import 'app/app_shell.dart';
import 'app/browser_account_session.dart';
import 'app/app_edition.dart';
import 'data/client_data.dart';
import 'data/developer_api_config.dart';
import 'widgets/ecjtu_window_caption.dart';
import 'widgets/ecjtu_window_title_bar.dart';
import 'widgets/ecjtu_desktop_shell.dart';
import 'features/web/detached_browser_chrome.dart';
import 'features/ai/ai_chat_window_page.dart';
import 'platform/ai_chat_window_host.dart';
import 'app/startup_splash.dart';
import 'features/settings/local_cache_manager.dart';
import 'app/test_edition_notice.dart';
import 'features/settings/settings_models.dart';
import 'features/authentication/account_store.dart';
import 'features/settings/settings_storage.dart';
import 'features/web/web_view_runtime.dart';
import 'theme/display_font_model.dart';
import 'theme/ecjtu_theme.dart';
import 'theme/ecjtu_desktop_theme.dart';
import 'platform/windows_close.dart';
import 'platform/windows_web_pane.dart';
import 'features/update/update_startup.dart';

void _registerWindowsPlugins() {
  if (!Platform.isWindows) return;
  PathProviderWindows.registerWith();
  SharedPreferencesWindows.registerWith();
}

@pragma('vm:entry-point')
Future<void> browserChromeMain() async {
  if (!Platform.isWindows) return;
  WidgetsFlutterBinding.ensureInitialized();
  _registerWindowsPlugins();
  await loadSourceHanSans();
  runDetachedBrowserChrome();
}

@pragma('vm:entry-point')
Future<void> standaloneBrowserMain(List<String> args) async {
  if (!Platform.isWindows) return;
  final binding = WidgetsFlutterBinding.ensureInitialized();
  _registerWindowsPlugins();
  final managed = args.contains('--huazhu-managed');
  if (managed) args = args.where((arg) => arg != '--huazhu-managed').toList();
  var profile = args.isEmpty ? 'default' : args.first;
  if (profile == 'default' && args.length <= 2 && !args.contains('--huazhu-standby')) {
    try {
      final account = await browserAccount();
      if (account != null) profile = browserProfile(account);
    } on Exception {
      // A profile without local account storage can still browse.
    }
  }
  if (!RegExp(r'^[a-f0-9]{64}$').hasMatch(profile)) {
    profile = browserProfile(null);
  }
  const shortcutFlag = '--huazhu-shortcuts=';
  final shortcuts = args.where((arg) => arg.startsWith(shortcutFlag)).firstOrNull;
  args = args.where((arg) => !arg.startsWith(shortcutFlag)).toList();
  final target = args.length > 1 ? Uri.tryParse(args[1]) : null;
  final transferTab = args.length > 2 ? int.tryParse(args[2]) : null;
  final adoptWindow = args.length > 3 ? int.tryParse(args[3]) : null;
  WindowsWebPane.initialize();
  Future<void> applyBrowserTheme() async {
    var dark = binding.platformDispatcher.platformBrightness == Brightness.dark;
    try {
      final account = await AccountStore().active();
      final settings = await SettingsStorage().read(account?.studentId);
      final mode = settings.themeMode.materialMode;
      if (mode != ThemeMode.system) dark = mode == ThemeMode.dark;
    } on Exception {
      // The system theme is available before account storage is initialized.
    }
    await WindowsClose.setWindowTheme(dark);
  }
  final themeSetup = applyBrowserTheme();
  final executable = File(
    '${File(Platform.resolvedExecutable).parent.path}\\browser\\HuazhuBrowser.exe',
  );
  Future<bool> connect() async {
    final host = await WindowsWebPane.browserDockHost();
    if (host == null || !await executable.exists()) return false;
    await WindowsWebPane.claimDevelopmentBrowser(profile);
    final direct = await WindowsWebPane.connectStandaloneBrowser(
      url: target != null && (target.scheme == 'http' || target.scheme == 'https')
          ? target : null,
      transferTab: transferTab,
      adoptWindow: adoptWindow,
    );
    final selectedProfile = 'Profile $profile';
    if (!direct) {
      await Process.start(
        executable.path,
        [
          '--no-first-run',
          '--user-data-dir=${WindowsWebPane.browserDataDirectory}',
          '--enable-features=CDPScreenshotNewSurface',
          '--disable-features=OverlayScrollbar,FluentOverlayScrollbar,OmniboxEverywhere,OmniboxEverywhereFre,'
          'HttpsFirstBalancedModeAutoEnable,HttpsFirstModeV2ForEngagedSites,HttpsFirstModeV2ForTypicallySecureUsers',
          '--profile-directory=$selectedProfile',
          if (shortcuts != null) shortcuts,
          '--huazhu-workbench=$host',
          '--huazhu-profile=$profile',
          '--huazhu-pane-width=${WindowsWebPane.defaultBrowserSidebarWidth}',
          if (transferTab != null && transferTab > 0)
            '--huazhu-transfer-tab=$transferTab',
          if (adoptWindow != null && adoptWindow > 0)
            '--huazhu-adopt-window=$adoptWindow',
          if (target != null && (target.scheme == 'http' || target.scheme == 'https'))
            target.toString(),
        ],
        workingDirectory: executable.parent.path,
        mode: ProcessStartMode.detached,
      );
    }
    final wait = Stopwatch()..start();
    while (wait.elapsed < const Duration(seconds: 6)) {
      if (await WindowsWebPane.browserPaneConnected()) return true;
      await Future<void>.delayed(const Duration(milliseconds: 30));
    }
    return false;
  }

  Future<void> start() async {
    try {
      if (await connect()) return;
      if ((adoptWindow ?? 0) > 0 && await connect()) return;
    } catch (_) {
      await WindowsClose.requestClose();
      return;
    }
    await WindowsClose.requestClose();
  }

  if (args.contains('--huazhu-standby')) {
    await WindowsWebPane.claimDevelopmentBrowser(profile);
  } else {
    unawaited(start());
  }
  await Future.wait([loadSourceHanSans(), themeSetup, WindowsWebPane.refreshClientViewport()]);
  runApp(ValueListenableBuilder<Size?>(
    valueListenable: WindowsWebPane.clientViewport,
    child: DetachedBrowserChrome(
      channel: const MethodChannel('ecjtu/composited_browser_chrome'),
      composited: true,
      standalone: true,
      managedByWorkbench: managed,
    ),
    builder: (_, size, child) => EcjtuClientViewport(size: size, child: child!),
  ));
}

@pragma('vm:entry-point')
Future<void> aiChatWindowMain(List<String> args) async {
  if (!Platform.isWindows) return;
  final binding = WidgetsFlutterBinding.ensureInitialized();
  if (args.length != 1 || args.single.isEmpty) return;
  _registerWindowsPlugins();
  binding.deferFirstFrame();
  await loadSourceHanSans();
  final client = AiChatWindowClient(windowId: args.single);
  try {
    await client.initialize();
    runApp(AiChatWindowPage(client: client));
  } finally {
    binding.allowFirstFrame();
  }
}

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  if (Platform.isIOS) {
    await IosPlatform.initialize();
    final group = IosPlatform.info.keychainGroup;
    if (group.isNotEmpty && !group.contains(r'$')) {
      SerializedSecureStorage.iosOptions = IOSOptions(groupId: group);
      try {
        await IosKeychainMigration.migrate(
          storage: const FlutterSecureStorage(),
          currentGroup: group,
          legacyGroup: IosPlatform.info.legacyKeychainGroup,
        );
      } catch (_) {
        // A signing profile may omit the legacy group. Current data remains usable.
      }
    }
  }
  if (!Platform.isIOS) await loadSourceHanSans();
  if (Platform.isAndroid || (Platform.isIOS && !IosPlatform.usesNativeTabs)) {
    final masks = <String, Future<Uint8List>>{};
    await NativeBackdrop.initialize((icon) async {
      final name = (icon as EcjtuIcon).name;
      final mask = await masks.putIfAbsent(name, () async {
        final info = await EcjtuIconPictures.load(name);
        final recorder = glassUi.PictureRecorder();
        final canvas = glassUi.Canvas(recorder);
        const pixels = 100;
        canvas.scale(pixels / info.size.width, pixels / info.size.height);
        canvas.drawPicture(info.picture);
        final picture = recorder.endRecording();
        final image = await picture.toImage(pixels, pixels);
        picture.dispose();
        try {
          final bytes = await image.toByteData(format: glassUi.ImageByteFormat.png);
          return bytes!.buffer.asUint8List();
        } finally {
          image.dispose();
        }
      });
      return mask;
    });
    if (Platform.isAndroid) await NativeBackdrop.prepareControls();
  }
  if (Platform.isAndroid) await loadStartupSourceHanBold();
  LicenseRegistry.addLicense(() async* {
    for (final notice in _bundledAssetLicenses.entries) {
      if (notice.key == 'Source Han Sans CN' &&
          (!bundleSourceHan || Platform.isIOS)) {
        continue;
      }
      final text = await rootBundle.loadString(notice.value, cache: false);
      yield LicenseEntryWithLineBreaks(<String>[notice.key], text);
    }
    if (Platform.isWindows) {
      final data = Directory(File(Platform.resolvedExecutable).parent.path);
      final runtime = Directory('${data.path}/data/agent-browser');
      for (final (label, package) in [
        ('Playwright Core（应用内浏览器适配）', 'playwright-core'),
        ('Chrome DevTools MCP', 'chrome-devtools-mcp'),
      ]) {
        final file = File('${runtime.path}/node_modules/$package/LICENSE');
        if (await file.exists()) {
          yield LicenseEntryWithLineBreaks([label], await file.readAsString());
        }
      }
    }
  });
  _registerWindowsPlugins();
  if (Platform.isWindows) {
    await windowManager.ensureInitialized();
    await windowManager.setTitleBarStyle(
      TitleBarStyle.hidden,
      windowButtonVisibility: false,
    );
    await windowManager.setMinimumSize(const Size(360, 640));
    if (!AppEdition.isDevelopment) {
      await windowManager.setBackgroundColor(Colors.transparent);
    }
    await windowManager.setTitle(AppEdition.windowTitle);
  }
  if (Platform.isWindows &&
      args.length == 2 &&
      args.first == '--image-gallery') {
    final manifest = File(args[1]);
    final payload =
        jsonDecode(await manifest.readAsString()) as Map<String, dynamic>;
    await manifest.delete();
    WindowsClose.channel.setMethodCallHandler((call) async {
      if (call.method == 'prepareExit') return true;
      if (call.method == 'requestClose') {
        await WindowsClose.channel.invokeMethod<void>('exit');
      }
    });
    final dark = payload['dark'] == true;
    final colorStyle = DesktopColorStyleDetails.fromStorage(
      payload['colorStyle'] as String?,
    );
    EcjtuGlass.platformStyle = colorStyle;
    await WindowsClose.setWindowTheme(dark);
    await windowManager.setTitle('图片预览');
    await windowManager.setMinimumSize(const Size(420, 320));
    final images = [
      for (final item in payload['images'] as List)
        GalleryImage(
          url: item['url'] ?? '',
          filePath: item['filePath'] ?? '',
          name: item['name'] ?? '图片',
        ),
    ];
    runApp(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: EcjtuDesktopTheme.apply(
          dark ? EcjtuTheme.dark : EcjtuTheme.light,
          style: colorStyle,
        ),
        home: EcjtuIndependentWindowFrame(
          title: '图片预览',
          trackMainWindow: true,
          child: EcjtuImageGallery(
            images: images,
            initialIndex: (payload['index'] as num?)?.toInt() ?? 0,
            independent: true,
          ),
        ),
      ),
    );
    return;
  }
  WindowsClose.initialize();
  final initialSettingsAccountId = Platform.isIOS
      ? (await AccountStore().active())?.studentId
      : null;
  final initialSettings = await SettingsStorage().read(
    initialSettingsAccountId,
  );
  if (Platform.isWindows) {
    EcjtuGlass.platformStyle = initialSettings.desktopColorStyle;
    final dark = switch (initialSettings.themeMode) {
      AppThemeMode.dark => true,
      AppThemeMode.light => false,
      AppThemeMode.system =>
        WidgetsBinding.instance.platformDispatcher.platformBrightness ==
            Brightness.dark,
    };
    await WindowsClose.setWindowTheme(dark);
    runApp(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: EcjtuDesktopTheme.apply(
          dark ? EcjtuTheme.dark : EcjtuTheme.light,
          style: initialSettings.desktopColorStyle,
        ),
        home: const EcjtuWindowsAppFrame(child: SizedBox.shrink()),
      ),
    );
    await WidgetsBinding.instance.endOfFrame;
  }
  await Future.wait([
    DeveloperApiConfig.load(),
    ScorePlannerStorage.initialize(),
    RemoteNotices.restoreFeatures(),
  ]);
  // WebView2 的代理参数只在环境创建时生效，必须带上设置里的网络路由。
  WebViewRuntime.configure(
    networkRouteMode: initialSettings.networkRouteMode,
    httpProxy: initialSettings.httpProxy,
  );
  if (!useLocalCatalog) {
    final startupNotices = RemoteNotices.start();
    if (await applyPendingUpdateBeforeLaunch(startupNotices)) return;
    unawaited(() async {
      await RemoteNotices.showAtStartup(
        startupNotices,
        enabledFeatures: {
          if (initialSettings.messagesEnabled &&
              !initialSettings.hideMessagesEntry)
            'communications',
          if (initialSettings.showScheduleHours) 'scheduleHours',
          if (initialSettings.showScheduleCredit) 'scheduleCredit',
          if (initialSettings.showScheduleSmallClass) 'scheduleSmallClass',
          if (initialSettings.showNoticePreview) 'noticePreview',
          if (initialSettings.customCalendarEnabled) 'customCalendar',
          if (initialSettings.offlineMode) 'offlineMode',
        },
      );
      await TestEditionNotice.showOnceIfNeeded();
      await showUpdatesAtStartup();
    }());
  }
  runApp(
    EcjtuToolsApp(
      initialSettings: initialSettings,
      initialSettingsAccountId: initialSettingsAccountId,
    ),
  );
  unawaited(WebViewRuntime.ensureInitialized());
}

const _bundledAssetLicenses = <String, String>{
  'Lobe Icons': 'assets/licenses/lobehub-icons.txt',
  'Kyant Backdrop': 'assets/licenses/Kyant-Backdrop-Apache-2.0.txt',
  'Liquidum': 'assets/licenses/liquidum-MIT.txt',
  'Radix Colors': 'assets/licenses/Radix-Colors-MIT.txt',
  'Tabler Icons': 'assets/licenses/Tabler-Icons-MIT.txt',
  'Fluent System Icons': 'assets/licenses/Fluent-System-Icons-MIT.txt',
  'LXGW WenKai': 'assets/licenses/LXGWWenKai-OFL.txt',
  'Lucide Icons': 'assets/licenses/Lucide-ISC.txt',
  'Phosphor Icons': 'assets/licenses/Phosphor-MIT.txt',
  'Source Han Sans CN': 'assets/licenses/SourceHanSansCN-OFL.txt',
  'Noto Sans SC': 'assets/licenses/NotoSansSC-OFL.txt',
  'Microsoft.Web.WebView2':
      'assets/licenses/Microsoft.Web.WebView2-LICENSE.txt',
  'Microsoft.Web.WebView2 NOTICE':
      'assets/licenses/Microsoft.Web.WebView2-NOTICE.txt',
  'Newtonsoft.Json': 'assets/licenses/Newtonsoft.Json-LICENSE.txt',
  'Mozilla CA Certificate Store': 'assets/licenses/Mozilla-CA-MPL-2.0.txt',
  'Mozilla CA Certificate Store Notice':
      'assets/licenses/Mozilla-CA-NOTICE.txt',
};

class EcjtuToolsApp extends StatefulWidget {
  const EcjtuToolsApp({
    super.key,
    this.initialSettings = const AppSettings(),
    this.initialSettingsAccountId,
  });

  final AppSettings initialSettings;
  final String? initialSettingsAccountId;

  @override
  State<EcjtuToolsApp> createState() => _EcjtuToolsAppState();
}

class _EcjtuToolsAppState extends State<EcjtuToolsApp> {
  final _settingsStorage = SettingsStorage();
  Timer? _settingsWriteTimer;
  final _localCacheManager = LocalCacheManager();
  late final _shellSettings = ValueNotifier<AppSettings>(widget.initialSettings);
  AppSettings get _settings => _shellSettings.value;
  late ThemeData _lightTheme;
  late ThemeData _darkTheme;
  late DisplayFont _themeFont;
  DesktopColorStyle? _themeColorStyle;
  late String? _settingsAccountId = widget.initialSettingsAccountId;

  @override
  void initState() {
    super.initState();
    _refreshThemes();
    WindowsClose.initialize();
    _restoreSettings();
  }

  void _refreshThemes() {
    _themeFont = _settings.currentDisplayFont;
    _themeColorStyle = _settings.desktopColorStyle;
    _lightTheme = EcjtuTheme.forDisplayFont(Brightness.light, _themeFont);
    _darkTheme = EcjtuTheme.forDisplayFont(Brightness.dark, _themeFont);
    if (Platform.isWindows) {
      _lightTheme = EcjtuDesktopTheme.apply(
        _lightTheme,
        style: _settings.desktopColorStyle,
      );
      _darkTheme = EcjtuDesktopTheme.apply(
        _darkTheme,
        style: _settings.desktopColorStyle,
      );
    }
  }

  Future<void> _restoreSettings() async {
    try {
      final accountId = _settingsAccountId;
      final before = _settings;
      final settings = await _settingsStorage.read(accountId);
      if (mounted && _settingsAccountId == accountId && identical(before, _settings)) {
        _applySettings(settings);
      }
    } catch (_) {
      // The built-in defaults keep the application usable if preferences fail.
    }
  }

  void _applySettings(AppSettings settings) {
    final themeChanged = settings.currentDisplayFont != _themeFont ||
        settings.desktopColorStyle != _themeColorStyle;
    final rebuildApp = themeChanged || settings.themeMode != _settings.themeMode;
    _shellSettings.value = settings;
    if (rebuildApp) {
      setState(() {
        if (themeChanged) _refreshThemes();
      });
    }
  }

  void _updateSettings(AppSettings settings) {
    _applySettings(settings);
    _persistSettings();
  }

  void _persistSettings() {
    _settingsWriteTimer?.cancel();
    _settingsWriteTimer = null;
    if (EcjtuFontScaleDrag.active) {
      _settingsWriteTimer = Timer(const Duration(milliseconds: 120), () {
        if (mounted) _persistSettings();
      });
      return;
    }
    unawaited(_settingsStorage.write(_settings, _settingsAccountId));
  }

  @override
  void dispose() {
    _flushPendingSettings();
    _shellSettings.dispose();
    super.dispose();
  }

  void _flushPendingSettings() {
    if (_settingsWriteTimer == null) return;
    _settingsWriteTimer!.cancel();
    _settingsWriteTimer = null;
    unawaited(_settingsStorage.write(_settings, _settingsAccountId));
  }

  void _setSettingsAccount(String? studentId) {
    final normalized = studentId?.trim() ?? '';
    final next = normalized.isEmpty ? null : normalized;
    if (_settingsAccountId != next) _flushPendingSettings();
    _settingsAccountId = next;
  }

  @override
  Widget build(BuildContext context) {
    EcjtuGlass.platformStyle = _settings.desktopColorStyle;
    final platformDark =
        WidgetsBinding.instance.platformDispatcher.platformBrightness ==
        Brightness.dark;
    final titleBarDark = switch (_settings.themeMode) {
      AppThemeMode.dark => true,
      AppThemeMode.light => false,
      AppThemeMode.system => platformDark,
    };
    unawaited(WindowsClose.setWindowTheme(titleBarDark));
    unawaited(IosPlatform.setAppearance(_settings.themeMode.storageValue));
    return MaterialApp(
      navigatorKey: WindowsClose.navigatorKey,
      themeAnimationDuration:
          Platform.isWindows || Platform.isAndroid || Platform.isIOS
          ? Duration.zero
          : kThemeAnimationDuration,
      title: AppEdition.systemTitle,
      debugShowCheckedModeBanner: false,
      theme: _lightTheme,
      darkTheme: _darkTheme,
      themeMode: _settings.themeMode.materialMode,
      scrollBehavior: const EcjtuScrollBehavior(),
      builder: (context, child) {
        if (Platform.isWindows) {
          final frame = Overlay.wrap(
            child: EcjtuWindowsAppFrame(child: child ?? const SizedBox.shrink()),
          );
          return WindowsClientViewport(
            child: AnimatedBuilder(
              animation: Listenable.merge([
                WindowsWebPane.clientViewport,
                WindowsWebPane.clientInset,
                WindowsWebPane.paintWidth,
                WindowsWebPane.visibleClientWidth,
              ]),
              child: frame,
              builder: (context, content) {
                final size = WindowsWebPane.clientViewport.value;
                if (size == null) return content!;
                final visible = WindowsWebPane.visibleClientWidth.value ??
                    MediaQuery.sizeOf(context).width;
                final width = (WindowsWebPane.paintWidth.value ?? visible)
                    .clamp(visible, double.infinity).toDouble();
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    Positioned(
                      left: WindowsWebPane.clientInset.value,
                      top: 0,
                      width: width,
                      height: size.height,
                      child: EcjtuClientViewport(
                        size: Size(width, size.height),
                        child: content!,
                      ),
                    ),
                    // The native window can grow before the viewport
                    // notification reaches this frame.
                    Positioned(
                      left: 0,
                      top: size.height,
                      right: 0,
                      bottom: 0,
                      child: IgnorePointer(
                        child: ColoredBox(
                          color: EcjtuGlass.of(context).backdrop.first,
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          );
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
            preserveTypography: Platform.isAndroid || Platform.isIOS,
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
                child: ValueListenableBuilder<AppSettings>(
                  valueListenable: _shellSettings,
                  child: Overlay.wrap(child: content),
                  builder: (_, settings, child) => EcjtuBackToTop(
                    enabled: settings.showBackToTop,
                    child: child!,
                  ),
                ),
              ),
            ),
          );
        }
        return content;
      },
      home: MobileSheetUnderlay(
        child: StartupSplashHost(
          child: ValueListenableBuilder<AppSettings>(
            valueListenable: _shellSettings,
            builder: (context, settings, _) => AppShell(
              settings: settings,
              onSettingsChanged: _updateSettings,
              onSettingsAccountChanged: _setSettingsAccount,
              onClearCache: _localCacheManager.clearCache,
            ),
          ),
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
    final headerSurfaceHeight =
        32 + EcjtuMetrics.headerHeightFor(MediaQuery.sizeOf(context));
    return Stack(
      children: [
        Positioned.fill(
          child: AnimatedBuilder(
            animation: Listenable.merge([
              WindowsClose.titleGradientExtent,
              WindowsClose.titleBarGradient,
              WindowsClose.startupCoverVisible,
            ]),
            builder: (context, _) {
              if (WindowsClose.titleBarGradient.value) {
                return const EcjtuGlassBackdrop();
              }
              final backdrop = EcjtuGlass.of(context).backdrop.first;
              if (AppEdition.isDevelopment) {
                return ColoredBox(color: backdrop);
              }
              return Align(
                alignment: Alignment.topCenter,
                child: SizedBox(
                  height: headerSurfaceHeight,
                  width: double.infinity,
                  child: DecoratedBox(
                    decoration: BoxDecoration(color: backdrop),
                  ),
                ),
              );
            },
          ),
        ),
        Positioned.fill(
          child: AnimatedBuilder(
            animation: Listenable.merge([
              WindowsClose.titleBarGradient,
              WindowsClose.startupCoverVisible,
            ]),
            child: child,
            builder: (context, content) {
              final desktopChrome = WindowsClose.titleBarGradient.value;
              return MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  padding: MediaQuery.paddingOf(context).copyWith(
                    top:
                        MediaQuery.paddingOf(context).top +
                        (desktopChrome ? 0 : 32),
                  ),
                ),
                child: content!,
              );
            },
          ),
        ),
        Positioned(
          left: 0,
          top: 0,
          right: 0,
          height: EcjtuDesktopMetrics.titleBarHeight,
          child: AnimatedBuilder(
            animation: Listenable.merge([
              WindowsWebPane.visibleClientWidth,
              WindowsWebPane.nativeHeaderWidth,
              WindowsClose.titleGradientExtent,
              WindowsClose.titleBarGradient,
              WindowsClose.startupCoverVisible,
            ]),
            builder: (context, _) {
              final glass = WindowsClose.titleBarGradient.value;
              final glyph = EcjtuGlass.of(context).chromeText;
              final visibleWidth = WindowsWebPane.nativeHeaderWidth.value ??
                  WindowsWebPane.visibleClientWidth.value;
              return Align(
                alignment: Alignment.topLeft,
                child: SizedBox(
                  width: visibleWidth ?? double.infinity,
                  height: EcjtuDesktopMetrics.titleBarHeight,
                  child: Row(
                    children: [
                      if (glass)
                        Expanded(
                          child: LayoutBuilder(
                            builder: (context, constraints) {
                              final workspace =
                                  ((constraints.maxWidth + 129) *
                                          WindowsClose
                                              .titleGradientExtent
                                              .value)
                                      .clamp(0.0, constraints.maxWidth);
                              return Row(
                                children: [
                                  SizedBox(width: workspace),
                                  const Expanded(child: SizedBox()),
                                ],
                              );
                            },
                          ),
                        )
                      else
                        const Expanded(child: _WindowsDragArea()),
                      Material(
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
                              onPressed: WindowsClose.requestToggleMaximize,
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
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        Positioned.fill(
          child: ValueListenableBuilder<double>(
            valueListenable: WindowsClose.startupCoverOpacity,
            builder: (context, opacity, _) {
              return IgnorePointer(
                ignoring: opacity == 0,
                child: TweenAnimationBuilder<double>(
                  tween: Tween(end: opacity),
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 160),
                  curve: Curves.easeOut,
                  builder: (context, value, child) => value == 0
                      ? const SizedBox.expand()
                      : Opacity(opacity: value, child: child),
                  child: const StartupSplashView(),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _WindowsDragArea extends StatefulWidget {
  const _WindowsDragArea();

  @override
  State<_WindowsDragArea> createState() => _WindowsDragAreaState();
}

class _WindowsDragAreaState extends State<_WindowsDragArea> {
  Offset? _downPosition;
  double _horizontalRatio = 0.5;
  bool _dragStarted = false;

  Future<void> _startDrag(PointerMoveEvent event) async {
    if (_dragStarted || _downPosition == null) return;
    if ((event.position - _downPosition!).distance < 4) return;
    _dragStarted = true;
    if (await windowManager.isMaximized()) {
      await windowManager.unmaximize();
      final size = await windowManager.getSize();
      await windowManager.setPosition(
        Offset(
          event.position.dx - size.width * _horizontalRatio,
          (event.position.dy - 16).clamp(0, double.infinity).toDouble(),
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 16));
    }
    await windowManager.startDragging();
  }

  Future<void> _toggleMaximize() => WindowsClose.requestToggleMaximize();

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onDoubleTap: _toggleMaximize,
        child: Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: (event) {
            _downPosition = event.position;
            _horizontalRatio = constraints.maxWidth <= 0
                ? 0.5
                : (event.localPosition.dx / constraints.maxWidth)
                      .clamp(0.08, 0.92)
                      .toDouble();
            _dragStarted = false;
          },
          onPointerMove: _startDrag,
          onPointerUp: (_) => _downPosition = null,
          onPointerCancel: (_) => _downPosition = null,
          child: const SizedBox.expand(),
        ),
      ),
    );
  }
}

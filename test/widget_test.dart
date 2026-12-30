import 'dart:io';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:huazhu/app/app_shell.dart';
import 'package:huazhu/app/app_edition.dart';
import 'package:huazhu/app/remote_notices.dart';
import 'package:huazhu/data/client_data.dart';
import 'package:huazhu/features/update/windows_update_service.dart';
import 'package:huazhu/data/developer_api_config.dart';
import 'package:huazhu/features/arrangement/score_planner_storage.dart';
import 'package:huazhu/features/settings/settings_models.dart';
import 'package:huazhu/theme/ecjtu_theme.dart';
import 'package:huazhu/theme/ecjtu_desktop_theme.dart';
import 'package:huazhu/theme/source_han_fonts.dart';
import 'package:huazhu/widgets/ecjtu_icon.dart';
import 'package:huazhu/widgets/ecjtu_scroll_behavior.dart';
import 'package:huazhu/widgets/mobile_sheet.dart';
import 'package:huazhu/platform/windows_close.dart';
import 'package:huazhu/main.dart' show EcjtuWindowsAppFrame;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await loadSourceHanSans();
    final system = FontLoader('Roboto')
      ..addFont(rootBundle.load('assets/fonts/NotoSansSC-Regular.ttf'));
    await system.load();
    final families =
        jsonDecode(await rootBundle.loadString('FontManifest.json')) as List;
    for (final family in families) {
      final name = family['family'] as String;
      if (![
        'NotoSansSC',
        'MaterialIcons',
        'packages/cupertino_icons/CupertinoIcons',
        'LXGWWenKai',
      ].contains(name))
        continue;
      final font = FontLoader(name);
      for (final entry in family['fonts']) {
        font.addFont(rootBundle.load(entry['asset']));
      }
      await font.load();
    }
    await EcjtuIconPictures.prepare();
  });
  test('本地数据启动无需原生身份服务', () async {
    expect(useLocalCatalog, isTrue);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await Future.wait([
      DeveloperApiConfig.load(),
      ScorePlannerStorage.initialize(),
      RemoteNotices.restoreFeatures(),
    ]);
    expect(DeveloperApiConfig.hasActiveCustomizations, isFalse);
    expect(DeveloperApiConfig.activeMobileValue('phone_type'), isEmpty);
    expect(DeveloperApiConfig.activeMobileValue('ip_addr'), isEmpty);
    expect(prefs.getKeys(), isEmpty);
    expect(AppEdition.supportsUpdates, isFalse);
    if (AppEdition.channel == 'stable') {
      expect(AppEdition.displayName, '华助');
      expect(AppEdition.badge, 'Pro');
      expect(AppEdition.hasUpdateSettings, isTrue);
      final updates = WindowsUpdateService.instance;
      await updates.check();
      expect(updates.phase, UpdatePhase.current);
      expect(updates.release, isNull);
      expect(updates.hasPending, isFalse);
    }
  });

  for (final mobile in [true, false]) {
    testWidgets('首页、课表和成绩 · ${mobile ? "Android" : "Windows"}', (t) async {
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('window_manager'),
        (call) async => false,
      );
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'),
        (call) async => Directory('build/test-support').absolute.path,
      );
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      debugDisableShadows = false;
      addTearDown(() {
        debugDisableShadows = true;
      });
      WindowsClose.startupCoverOpacity.value = 0;
      WindowsClose.startupCoverVisible.value = false;
      FlutterSecureStorage.setMockInitialValues({});
      SharedPreferences.setMockInitialValues({});
      debugDefaultTargetPlatformOverride = mobile
          ? TargetPlatform.android
          : TargetPlatform.windows;
      addTearDown(() {
        debugDefaultTargetPlatformOverride = null;
      });
      t.view.physicalSize = mobile
          ? const Size(393, 852)
          : const Size(1320, 780);
      t.view.devicePixelRatio = 1;
      final key = GlobalKey();
      var dark = false;
      const settings = AppSettings();
      ThemeData theme(Brightness value) {
        final base = EcjtuTheme.forDisplayFont(
          value,
          settings.currentDisplayFont,
        );
        return mobile
            ? base
            : EcjtuDesktopTheme.apply(base, style: settings.desktopColorStyle);
      }

      Widget app() => RepaintBoundary(
        key: key,
        child: MaterialApp(
          navigatorKey: WindowsClose.navigatorKey,
          locale: const Locale('zh', 'CN'),
          supportedLocales: const [Locale('zh', 'CN')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          title: 'HuaZhu',
          debugShowCheckedModeBanner: false,
          themeAnimationDuration: Duration.zero,
          theme: theme(Brightness.light),
          darkTheme: theme(Brightness.dark),
          themeMode: dark ? ThemeMode.dark : ThemeMode.light,
          scrollBehavior: const EcjtuScrollBehavior(),
          builder: (context, child) {
            if (!mobile)
              return Overlay.wrap(child: EcjtuWindowsAppFrame(child: child!));
            final size = MediaQuery.sizeOf(context);
            final base = Theme.of(context);
            final responsive = base.copyWith(
              textTheme: EcjtuTheme.responsiveTextTheme(base.textTheme, size),
              primaryTextTheme: EcjtuTheme.responsiveTextTheme(
                base.primaryTextTheme,
                size,
              ),
            );
            return Theme(
              data: EcjtuDesktopTheme.apply(
                responsive,
                style: settings.desktopColorStyle,
                preserveTypography: true,
              ),
              child: Overlay.wrap(child: child!),
            );
          },
          home: MobileSheetUnderlay(
            child: AppShell(settings: settings, onSettingsChanged: (_) {}),
          ),
        ),
      );
      Future<void> settle() async {
        for (var i = 0; i < 10; i++) {
          await t.pump(const Duration(milliseconds: 95));
          if (i == 2 || i == 7)
            await t.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 110)),
            );
        }
      }

      Future<void> checkPage(String name) async {
        await settle();
        expect(t.takeException(), isNull, reason: name);
        expect(find.byType(AppShell), findsOneWidget);
      }

      Future<void> tap(Finder f) async {
        await t.tap(f.hitTestable().first);
        await settle();
      }

      Future<void> chooseWeek() async {
        final label = RegExp(r'^第 \d+ 周$');
        final current = find.textContaining(label).hitTestable();
        expect(current, findsWidgets,
            reason: t.widgetList<Text>(find.byType(Text)).map((w) => w.data).take(35).join('|'));
        final currentText = t.widget<Text>(current.first).data!;
        final week = int.parse(RegExp(r'\d+').firstMatch(currentText)![0]!);
        if (week == 6) return;
        await tap(current);
        final target = find.text('第 6 周');
        for (var i = 0; i < 6 && target.hitTestable().evaluate().isEmpty; i++) {
          await t.drag(current.last, Offset(0, week > 6 ? 154 : -154));
          await settle();
        }
        await tap(target);
      }

      await t.pumpWidget(app());
      await settle();
      await settle();
      expect(find.text('请使用「智慧交大」账号密码登录'), findsNothing);
      await settle();
      expect(find.textContaining('正在读取教务日历'), findsNothing);
      if (!mobile)
        expect(
          Theme.of(
            t.element(find.byType(AppShell)),
          ).textTheme.bodyMedium?.fontFamily,
          'SourceHanSansCN',
        );
      if (mobile) await checkPage('mobile-calendar');
      if (mobile) {
        await tap(find.text('工作台'));
        await checkPage('mobile-workbench');
        await tap(find.text('通知'));
        dark = true;
        await t.pumpWidget(app());
        await settle();
        await tap(find.text('教务'));
        await tap(find.text('课程表'));
        await chooseWeek();
        await checkPage('mobile-schedule');
      } else {
        await tap(find.byTooltip('教务'));
        if (find.text('课程表').hitTestable().evaluate().isEmpty)
          await tap(find.text('安排'));
        await tap(find.text('课程表'));
        await chooseWeek();
        await tap(find.text('完整课表'));
        await checkPage('schedule');
        dark = true;
        await t.pumpWidget(app());
        await settle();
        await tap(find.text('成绩'));
        await checkPage('grades');
      }
      debugDisableShadows = true;
      await t.pumpWidget(const SizedBox.shrink());
      await settle();
      debugDefaultTargetPlatformOverride = null;
    });
  }
}

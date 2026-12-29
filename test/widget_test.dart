import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:huazhu/app/app_shell.dart';
import 'package:huazhu/features/ai/chat_icons.dart';
import 'package:huazhu/features/ai/local_chat.dart';
import 'package:huazhu/features/arrangement/local_arrangement.dart';
import 'package:huazhu/features/calendar/local_calendar.dart';
import 'package:huazhu/features/settings/local_settings.dart';
import 'package:huazhu/features/workbench/local_communication.dart';
import 'package:huazhu/features/workbench/local_workbench.dart';
import 'package:huazhu/main.dart';
import 'package:huazhu/theme/source_han_fonts.dart';
import 'package:huazhu/widgets/ecjtu_icon.dart';
import 'package:huazhu/widgets/ecjtu_mobile_shell.dart';
import 'package:huazhu/widgets/ecjtu_desktop_shell.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _advance(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 90));
  }
}

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.tap(target.hitTestable().first);
  await _advance(tester);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(EcjtuIconPictures.prepare);
  test('默认界面字体与导航、助手图标可从应用资源加载', () async {
    await loadSourceHanSans();
    final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
    final paths = manifest.listAssets().toSet();
    for (final weight in ['Regular', 'Medium', 'Bold', 'Heavy']) {
      expect(paths, contains('assets/fonts/SourceHanSansCN-$weight.otf'));
    }
    await EcjtuIconPictures.prepareAi();
    for (final name in [
      'huazhu_mark',
      'huazhu_mark_mobile',
      'mobile_home',
      'shell_academic',
      'desktop_calendar',
      'desktop_workbench',
      'desktop_academic',
      'desktop_messages',
      'desktop_settings',
      'desktop_ai',
      for (final icon in const [
        Icons.menu,
        Icons.smart_toy_outlined,
        Icons.send_outlined,
        Icons.psychology_outlined,
        Icons.terminal_outlined,
        Icons.stop_rounded,
        Icons.content_copy_outlined,
        Icons.settings_outlined,
      ])
        'ai_phosphor_${AiChatIcon(icon).asset}',
    ]) {
      final picture = EcjtuIconPictures.read('$name.svg');
      expect(picture, isNotNull, reason: name);
      expect(picture!.size.isEmpty, isFalse, reason: name);
    }
  });
  for (final platform in [
    TargetPlatform.android,
    TargetPlatform.windows,
    TargetPlatform.iOS,
  ]) {
    testWidgets(
      '${platform.name} 日历、工作台、教务、通讯与显示设置',
      (tester) async {
        final desktop = platform == TargetPlatform.windows;
        SharedPreferences.setMockInitialValues({});
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          const MethodChannel('window_manager'),
          (call) async => false,
        );
        tester.view.physicalSize = desktop
            ? const Size(1320, 780)
            : const Size(393, 852);
        tester.view.devicePixelRatio = 1;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
          tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            const MethodChannel('window_manager'),
            null,
          );
        });
        var connections = 0;
        await HttpOverrides.runZoned(
          () async {
            await tester.pumpWidget(const HuaZhu());
            await _advance(tester);
            final theme = Theme.of(tester.element(find.byType(AppShell)));
            if (platform != TargetPlatform.iOS) {
              expect(theme.textTheme.bodyMedium?.fontFamily, 'SourceHanSansCN');
            }
            expect(find.byType(LocalCalendar), findsOneWidget);
            expect(
              find.byType(
                desktop ? EcjtuDesktopAdaptiveBody : EcjtuMobileShell,
              ),
              findsOneWidget,
            );
            Finder tab(String value) =>
                desktop ? find.byTooltip(value) : find.text(value);
            await _tap(tester, tab('工作台'));
            expect(find.byType(LocalWorkbench), findsOneWidget);
            await _tap(tester, find.text('通知'));
            expect(find.byType(NoticesCalendarPage), findsOneWidget);
            await _tap(tester, tab('教务'));
            final courses = desktop
                ? find.descendant(
                    of: find.byType(EcjtuDesktopSecondaryPanel),
                    matching: find.text('课程表'),
                  )
                : find.text('课程表');
            if (desktop && courses.hitTestable().evaluate().isEmpty) {
              await _tap(tester, find.text('安排'));
            }
            await _tap(tester, courses);
            expect(find.byType(ArrangementPage), findsOneWidget);
            expect(find.text('完整课表'), findsWidgets);
            await _tap(tester, find.text('完整课表'));
            expect(
              find.textContaining('数据库原理', findRichText: true),
              findsWidgets,
            );
            await _tap(tester, tab('通讯'));
            expect(find.byType(LocalCommunication), findsOneWidget);
            if (desktop) {
              await _tap(tester, tab('设置'));
              await _tap(tester, find.text('显示模式'));
              expect(find.byType(LocalSettingsPage), findsOneWidget);
              expect(find.text('界面字体'), findsWidgets);
              await _tap(tester, tab('AI'));
              expect(find.byType(LocalChat), findsOneWidget);
              expect(find.byType(LocalSettingsPage), findsOneWidget);
              tester.widget<LocalChat>(find.byType(LocalChat)).onClose();
              await _advance(tester);
              expect(find.byType(LocalChat), findsNothing);
            } else {
              await _tap(tester, tab('主页'));
              tester
                  .widget<EcjtuMobileHeader>(find.byType(EcjtuMobileHeader))
                  .onAi!();
              await _advance(tester);
              expect(find.byType(LocalChat), findsOneWidget);
              tester.widget<LocalChat>(find.byType(LocalChat)).onClose();
              await _advance(tester);
              expect(find.byType(LocalCalendar), findsOneWidget);
            }
            await tester.pumpWidget(const SizedBox.shrink());
            await _advance(tester);
          },
          createHttpClient: (_) {
            connections++;
            throw StateError('unexpected network access');
          },
        );
        expect(connections, 0);
      },
      variant: TargetPlatformVariant.only(platform),
    );
  }
}

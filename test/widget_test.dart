import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:huazhu/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  for (final desktop in [false, true]) {
    testWidgets('本地导航、课表、日记与设置 ${desktop ? '桌面' : '手机'}', (tester) async {
      tester.view.physicalSize = desktop
          ? const Size(1392, 900)
          : const Size(360, 780);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      Future<void> tap(Finder target) async {
        await tester.ensureVisible(target.first);
        await tester.tap(target.first);
        await tester.pumpAndSettle();
      }

      await HttpOverrides.runZoned(() async {
        await tester.pumpWidget(HuaZhu(preferences: prefs));
        await tester.pumpAndSettle();
        expect(find.text('课程安排'), findsOneWidget);
        await tap(find.byTooltip('今日笺'));
        final fields = find.byType(TextField);
        await tester.enterText(fields.last, '记录一次课堂讨论');
        await tap(find.text('保存'));
        expect(
          prefs.getKeys().where((key) => key.startsWith('journal.')),
          hasLength(1),
        );
        await tap(desktop ? find.text('返回日历') : find.byTooltip('返回'));
        expect(find.text('记录一次课堂讨论'), findsOneWidget);
        await tap(find.text('完整课表'));
        expect(find.text('课程表'), findsWidgets);
        await tap(desktop ? find.byTooltip('工作台') : find.text('工作台'));
        await tap(find.text('通知'));
        expect(find.text('通知'), findsWidgets);
        if (!desktop) await tap(find.byTooltip('返回'));
        await tap(find.byTooltip('设置'));
        await tap(find.text('显示模式'));
        await tap(find.text('深色'));
        expect(prefs.getString('theme'), 'dark');
        if (!desktop) await tap(find.byTooltip('返回'));
        await tap(find.byTooltip('AI 助手'));
        expect(find.text('AI 助手'), findsWidgets);
      }, createHttpClient: (_) => fail('Unexpected network client'));
    });
  }
}

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:huazhu/main.dart';
import 'package:huazhu/theme/display_font.dart';
import 'package:huazhu/theme/display_font_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _TrialFonts extends DisplayFonts {
  _TrialFonts() : super(enumerate: () async => ['Alpha Sans', '中文测试体']);

  static const trial = DisplayFont(
    family: 'Sample',
    label: '预览字体',
    storageValue: 'trial',
  );
  bool failSave = false;
  int saves = 0;

  @override
  Future<DisplayFont?> pickFile() async => trial;

  @override
  Future<DisplayFont> save(DisplayFont font) async {
    saves++;
    if (failSave) throw StateError('write');
    return font;
  }
}

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target.first);
  await tester.pumpAndSettle();
  await tester.tap(target.first);
  await tester.pumpAndSettle();
}

Future<void> _settings(WidgetTester tester) async {
  await _tap(tester, find.byTooltip('设置'));
  await _tap(tester, find.text('显示模式'));
  await _tap(tester, find.text('界面字体'));
}

void _size(WidgetTester tester, Size size) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
}

TextStyle _preview(WidgetTester tester) =>
    tester.widget<Text>(find.text('清风与明月')).style!;

void _checkThemes(WidgetTester tester, DisplayFont selected) {
  final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
  for (final theme in [app.theme!, app.darkTheme!]) {
    expect(theme.extension<DisplayFont>(), selected);
    final style = theme.textTheme.bodyMedium!;
    if (selected.family != null) {
      expect(style.fontFamily, selected.family);
    } else {
      expect(style.fontFamily, isNot(_TrialFonts.trial.family));
    }
    expect(style.fontFamilyFallback, displayFontFallback(selected.family));
  }
}

void main() {
  testWidgets(
    '移动端仅应用时改变字体，默认、主题和字号相互独立',
    (tester) async {
      _size(tester, const Size(390, 844));
      SharedPreferences.setMockInitialValues({'scale': 1.15, 'theme': 'dark'});
      final prefs = await SharedPreferences.getInstance();
      final fonts = _TrialFonts();
      await tester.pumpWidget(HuaZhu(preferences: prefs, fonts: fonts));
      await tester.pumpAndSettle();
      await _settings(tester);
      expect(find.text('已安装字体'), findsNothing);
      await _tap(tester, find.text('选择字体文件'));
      expect(_preview(tester).fontFamily, 'Sample');
      expect(_preview(tester).fontFamilyFallback, contains('Noto Sans CJK SC'));
      _checkThemes(tester, DisplayFont.system);
      await _tap(tester, find.text('取消'));
      expect(fonts.saves, 0);
      expect(prefs.containsKey('fontFamily'), isFalse);

      await _tap(tester, find.text('界面字体'));
      await _tap(tester, find.text('选择字体文件'));
      await _tap(tester, find.text('应用'));
      _checkThemes(tester, _TrialFonts.trial);
      expect(prefs.getString('fontFamily'), 'trial');
      expect(find.text('预览字体'), findsOneWidget);
      await _tap(tester, find.text('界面字体'));
      await _tap(tester, find.text('恢复默认'));
      expect(_preview(tester).fontFamily, isNull);
      await _tap(tester, find.text('取消'));
      _checkThemes(tester, _TrialFonts.trial);
      await _tap(tester, find.text('界面字体'));
      await _tap(tester, find.text('恢复默认'));
      await _tap(tester, find.text('应用'));
      _checkThemes(tester, DisplayFont.system);
      expect(prefs.getString('fontFamily'), 'system');
      expect(prefs.getDouble('scale'), 1.15);
      expect(prefs.getString('theme'), 'dark');
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.iOS,
    }),
  );

  testWidgets(
    'Windows 搜索已安装字体、应用、重启和卸载回退',
    (tester) async {
      _size(tester, const Size(1270, 800));
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final fonts = _TrialFonts();
      await tester.pumpWidget(HuaZhu(preferences: prefs, fonts: fonts));
      await tester.pumpAndSettle();
      await _settings(tester);
      await _tap(tester, find.text('已安装字体'));
      final search = find.widgetWithText(TextField, '搜索字体');
      await tester.enterText(search, '  ALpHa ');
      await tester.pumpAndSettle();
      expect(find.text('Alpha Sans'), findsOneWidget);
      expect(find.text('中文测试体'), findsNothing);
      await tester.enterText(search, '不存在的字体');
      await tester.pumpAndSettle();
      expect(find.text('没有匹配的字体'), findsOneWidget);
      await tester.enterText(search, '中文');
      await tester.pumpAndSettle();
      await _tap(tester, find.text('中文测试体'));
      expect(_preview(tester).fontFamily, '中文测试体');
      expect(prefs.get('fontFamily'), isNull);
      await _tap(tester, find.text('应用'));
      final font = await fonts.useInstalled('中文测试体');
      expect(prefs.getString('fontFamily'), 'installed:中文测试体');
      _checkThemes(tester, font);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(HuaZhu(preferences: prefs, fonts: _TrialFonts()));
      await tester.pumpAndSettle();
      _checkThemes(tester, font);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(
        HuaZhu(
          preferences: prefs,
          fonts: DisplayFonts(enumerate: () async => []),
        ),
      );
      await tester.pumpAndSettle();
      _checkThemes(tester, DisplayFont.system);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );

  testWidgets('窄屏大字预览保存失败可重试', (tester) async {
    _size(tester, const Size(320, 550));
    final fonts = _TrialFonts()..failSave = true;
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(1.4)),
          child: child!,
        ),
        home: const Scaffold(),
      ),
    );
    final result = showDisplayFontPicker(
      context: tester.element(find.byType(Scaffold)),
      current: DisplayFont.system,
      fonts: fonts,
    );
    await tester.pumpAndSettle();
    await _tap(tester, find.text('选择字体文件'));
    await _tap(tester, find.text('应用'));
    expect(find.textContaining('字体保存失败'), findsOneWidget);
    expect(_preview(tester).fontFamily, 'Sample');
    fonts.failSave = false;
    await _tap(tester, find.text('应用'));
    expect(await result, _TrialFonts.trial);
    expect(tester.takeException(), isNull);
  });

  testWidgets('文件类型错误时可重新选择，取消系统选择后仍保留原字体', (tester) async {
    XFile? choice = XFile('invalid.txt');
    await tester.pumpWidget(const MaterialApp(home: Scaffold()));
    final result = showDisplayFontPicker(
      context: tester.element(find.byType(Scaffold)),
      current: _TrialFonts.trial,
      fonts: DisplayFonts(selectFile: () async => choice),
    );
    await tester.pumpAndSettle();
    await _tap(tester, find.text('选择字体文件'));
    expect(find.textContaining('TTF'), findsOneWidget);
    choice = null;
    await _tap(tester, find.text('选择字体文件'));
    expect(find.textContaining('TTF'), findsNothing);
    expect(_preview(tester).fontFamily, _TrialFonts.trial.family);
    await _tap(tester, find.text('取消'));
    expect(await result, isNull);
  });

  testWidgets('异常的偏好类型使用系统默认字体', (tester) async {
    SharedPreferences.setMockInitialValues({'fontFamily': 1});
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(HuaZhu(preferences: prefs, fonts: _TrialFonts()));
    await tester.pumpAndSettle();
    _checkThemes(tester, DisplayFont.system);
  });
}

import 'dart:async';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:huazhu/features/settings/local_settings.dart';
import 'package:huazhu/theme/display_font.dart';
import 'package:huazhu/theme/display_font_picker.dart';
import 'package:huazhu/theme/ecjtu_theme.dart';
import 'package:huazhu/widgets/ecjtu_dialog.dart';
import 'package:huazhu/widgets/ecjtu_text_field.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _TrialFonts extends DisplayFonts {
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

void _size(WidgetTester tester, Size size) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
}

Future<void> _tap(WidgetTester tester, String label) async {
  final target = find.byWidgetPredicate(
    (widget) => widget is EcjtuDialogAction && widget.label == label,
    description: '字体按钮 $label',
  );
  expect(target, findsOneWidget);
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<DisplayFont?> _open(
  WidgetTester tester,
  DisplayFonts fonts, {
  DisplayFont? current,
}) => showDisplayFontPicker(
  context: tester.element(find.byType(Scaffold)),
  current: current ?? AppFontFamily.sourceHan.preset,
  presets: AppFontFamilyDetails.presets,
  fonts: fonts,
);

void _checkPreview(WidgetTester tester, DisplayFont font) {
  for (final sample in [find.text('今日课表'), find.textContaining('English')]) {
    final style = tester.widget<Text>(sample).style!;
    expect(style.fontFamily, font.family);
    expect(style.fontFamilyFallback, displayFontFallback(font.family));
  }
}

void _checkThemes(WidgetTester tester, DisplayFont font) {
  final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
  for (final theme in [app.theme!, app.darkTheme!]) {
    expect(theme.extension<DisplayFont>(), font);
    final style = theme.textTheme.bodyMedium!;
    if (font.family != null) expect(style.fontFamily, font.family);
    expect(style.fontFamilyFallback, displayFontFallback(font.family));
  }
}

Future<void> _showSettings(WidgetTester tester, SettingsStorage storage) async {
  var settings = await storage.read();
  await tester.pumpWidget(
    StatefulBuilder(
      builder: (context, update) {
        final font = settings.currentDisplayFont;
        return MaterialApp(
          theme: EcjtuTheme.forDisplayFont(Brightness.light, font),
          darkTheme: EcjtuTheme.forDisplayFont(Brightness.dark, font),
          themeMode: settings.themeMode.materialMode,
          home: Scaffold(
            body: LocalSettingsPage(
              focusSection: SettingsSection.appearance,
              settings: settings,
              onSettingsChanged: (next) {
                update(() => settings = next);
                unawaited(storage.write(next));
              },
            ),
          ),
        );
      },
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets(
    '显示模式默认使用思源黑体，切换、取消和恢复默认保留主题与字号',
    (tester) async {
      _size(
        tester,
        defaultTargetPlatform == TargetPlatform.windows
            ? const Size(1270, 800)
            : const Size(390, 844),
      );
      const han = DisplayFont(
        family: 'SourceHanSansCN',
        label: '思源黑体',
        storageValue: 'source-han',
      );
      final system = AppFontFamily.system.preset;
      final storage = SettingsStorage();
      final initial = await storage.read();
      expect(initial.currentDisplayFont, han);
      expect(AppFontFamilyDetails.presets.first, han);
      final original = initial.copyWith(
        themeMode: AppThemeMode.dark,
        fullPageFontScale: 115,
      );
      await storage.write(original);
      await _showSettings(tester, storage);
      expect(find.text('界面字体'), findsOneWidget);
      _checkThemes(tester, han);

      await _tap(tester, '思源黑体');
      _checkPreview(tester, han);
      await _tap(tester, '系统黑体');
      _checkPreview(tester, system);
      _checkThemes(tester, han);
      expect(await storage.read(), original);
      await _tap(tester, '应用');
      _checkThemes(tester, system);
      final changed = original.copyWith(fontFamily: AppFontFamily.system);
      expect(await SettingsStorage().read(), changed);

      await _tap(tester, '系统黑体');
      await _tap(tester, '恢复默认');
      _checkPreview(tester, han);
      await _tap(tester, '取消');
      _checkThemes(tester, system);
      expect(await storage.read(), changed);

      await _tap(tester, '系统黑体');
      await _tap(tester, '恢复默认');
      await _tap(tester, '应用');
      _checkThemes(tester, han);
      expect(await SettingsStorage().read(), original);
      expect(find.text('思源黑体'), findsOneWidget);
    },
    variant: TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.windows,
    }),
  );

  testWidgets(
    '移动端文件字体只在应用时保存，取消选择不写入',
    (tester) async {
      _size(tester, const Size(390, 844));
      final fonts = _TrialFonts();
      await tester.pumpWidget(const MaterialApp(home: Scaffold()));
      final cancelled = _open(tester, fonts);
      await tester.pumpAndSettle();
      expect(find.text('已安装字体'), findsNothing);
      await _tap(tester, '选择字体文件');
      _checkPreview(tester, _TrialFonts.trial);
      await _tap(tester, '取消');
      expect(await cancelled, isNull);
      expect(fonts.saves, 0);

      final result = _open(tester, fonts);
      await tester.pumpAndSettle();
      await _tap(tester, '选择字体文件');
      _checkPreview(tester, _TrialFonts.trial);
      expect(fonts.saves, 0);
      await _tap(tester, '应用');
      expect(await result, _TrialFonts.trial);
      expect(fonts.saves, 1);

      final reset = _open(tester, fonts, current: _TrialFonts.trial);
      await tester.pumpAndSettle();
      await _tap(tester, '恢复默认');
      _checkPreview(tester, AppFontFamily.sourceHan.preset);
      await _tap(tester, '应用');
      expect(await reset, AppFontFamily.sourceHan.preset);
    },
    variant: TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.iOS,
    }),
  );

  testWidgets(
    'Windows 搜索并预览已安装字体，重新读取设置和卸载回退',
    (tester) async {
      _size(tester, const Size(1270, 800));
      final names = ['Alpha Sans', '中文测试体'];
      DisplayFonts fonts() => DisplayFonts(enumerate: () async => names);
      final storage = SettingsStorage(fonts: fonts());
      final initial = await storage.read();
      await tester.pumpWidget(const MaterialApp(home: Scaffold()));
      final result = _open(
        tester,
        fonts(),
        current: initial.currentDisplayFont,
      );
      await tester.pumpAndSettle();
      await _tap(tester, '已安装字体');
      final search = find.byType(EcjtuTextField);
      await tester.enterText(search, '  ALpHa ');
      await tester.pumpAndSettle();
      expect(find.text('Alpha Sans'), findsOneWidget);
      expect(find.text('中文测试体'), findsNothing);
      await tester.enterText(search, '不存在的字体');
      await tester.pumpAndSettle();
      expect(find.text('没有匹配的字体'), findsOneWidget);
      await tester.enterText(search, '中文');
      await tester.pumpAndSettle();
      await _tap(tester, '中文测试体');
      final installed = await fonts().useInstalled('中文测试体');
      _checkPreview(tester, installed);
      expect(await storage.read(), initial);
      await _tap(tester, '应用');
      final selected = await result;
      expect(selected, installed);
      await storage.write(initial.copyWith(displayFont: selected));
      final restored = SettingsStorage(fonts: fonts());
      expect((await restored.read()).displayFontStorage, 'installed:中文测试体');
      await _showSettings(tester, restored);
      _checkThemes(tester, installed);
      expect(find.text('中文测试体'), findsOneWidget);
      names.remove('中文测试体');
      final fallback = await SettingsStorage(fonts: fonts()).read();
      expect(fallback.displayFont, isNull);
      expect(fallback.currentDisplayFont, AppFontFamily.sourceHan.preset);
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
    final result = _open(tester, fonts);
    await tester.pumpAndSettle();
    await _tap(tester, '选择字体文件');
    await _tap(tester, '应用');
    expect(find.textContaining('字体保存失败'), findsOneWidget);
    _checkPreview(tester, _TrialFonts.trial);
    fonts.failSave = false;
    await _tap(tester, '应用');
    expect(await result, _TrialFonts.trial);
    expect(fonts.saves, 2);
  });

  testWidgets('文件类型错误可重新选择，取消系统选择仍保留原字体', (tester) async {
    XFile? choice = XFile('invalid.txt');
    await tester.pumpWidget(const MaterialApp(home: Scaffold()));
    final result = _open(
      tester,
      DisplayFonts(selectFile: () async => choice),
      current: _TrialFonts.trial,
    );
    await tester.pumpAndSettle();
    await _tap(tester, '选择字体文件');
    expect(find.textContaining('TTF'), findsOneWidget);
    choice = null;
    await _tap(tester, '选择字体文件');
    expect(find.textContaining('TTF'), findsNothing);
    _checkPreview(tester, _TrialFonts.trial);
    await _tap(tester, '取消');
    expect(await result, isNull);
  });

  testWidgets('异常的字体偏好类型回退思源黑体', (tester) async {
    SharedPreferences.setMockInitialValues({'huazhu.settings.font_family': 1});
    final settings = await SettingsStorage().read();
    expect(settings.displayFont, isNull);
    expect(settings.currentDisplayFont, AppFontFamily.sourceHan.preset);
    expect(settings.currentDisplayFont.label, '思源黑体');
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));
}

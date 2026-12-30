import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:huazhu/features/settings/settings_models.dart';
import 'package:huazhu/features/settings/settings_page.dart';
import 'package:huazhu/theme/display_font.dart';
import 'package:huazhu/theme/display_font_picker.dart';
import 'package:huazhu/theme/ecjtu_theme.dart';
import 'package:huazhu/widgets/ecjtu_text_field.dart';
import 'package:huazhu/widgets/mobile_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _TrialFonts extends DisplayFonts {
  _TrialFonts() : super(enumerate: () async => ['Alpha Sans', '中文测试体']);

  static const trial = DisplayFont(
    family: 'Trial Font',
    label: '试用字体',
    storageValue: 'test',
  );

  bool failSave = false;
  int saves = 0;

  @override
  Future<DisplayFont?> pickFile() async => trial;

  @override
  Future<DisplayFont> save(DisplayFont font) async {
    saves++;
    if (failSave) throw Exception('write failed');
    return font;
  }
}

Future<DisplayFont?> _open(WidgetTester tester, DisplayFonts service) {
  final presets = AppFontFamilyDetails.presets;
  return showDisplayFontPicker(
    context: tester.element(find.byType(Scaffold)),
    current: presets.first,
    presets: presets,
    fonts: service,
  );
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> tap(WidgetTester tester, String label) async {
    final target = find.text(label).last;
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  testWidgets(
    'preview is isolated, cancellation discards it and a failed save remains editable',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 740);
      addTearDown(tester.view.reset);
      final fonts = _TrialFonts();
      await tester.pumpWidget(
        MaterialApp(
          theme: EcjtuTheme.darkForPlatformFont(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(1.4)),
            child: child!,
          ),
          home: const Scaffold(body: Text('原主题')),
        ),
      );
      final before = EcjtuTheme.buttonTextStyle();
      final cancelled = _open(tester, fonts);
      await tester.pumpAndSettle();
      expect(find.text('已安装字体'), findsNothing);
      await tap(tester, '选择字体文件');
      final sample = tester.widget<Text>(find.text('今日课表')).style!;
      expect(sample.fontFamily, _TrialFonts.trial.family);
      expect(sample.fontFamilyFallback, contains('NotoSansSC'));
      expect(EcjtuTheme.buttonTextStyle(), before);
      expect(
        Theme.of(
          tester.element(find.text('原主题')),
        ).textTheme.bodyMedium?.fontFamily,
        isNot(_TrialFonts.trial.family),
      );
      await tap(tester, '取消');
      expect(await cancelled, isNull);
      expect(fonts.saves, 0);

      final result = _open(tester, fonts);
      await tester.pumpAndSettle();
      await tap(tester, '选择字体文件');
      fonts.failSave = true;
      await tap(tester, '应用');
      expect(find.textContaining('字体保存失败'), findsOneWidget);
      expect(find.text('试用字体'), findsOneWidget);
      fonts.failSave = false;
      await tap(tester, '应用');
      expect(await result, _TrialFonts.trial);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.iOS,
    }),
  );

  testWidgets(
    'invalid file stays in picker, cancelling the system picker clears the error',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(theme: EcjtuTheme.light, home: const Scaffold()),
      );
      XFile? choice = XFile('bad.txt');
      final result = _open(
        tester,
        DisplayFonts(selectFile: () async => choice),
      );
      await tester.pumpAndSettle();
      await tap(tester, '选择字体文件');
      expect(find.textContaining('TTF'), findsOneWidget);
      choice = null;
      await tap(tester, '选择字体文件');
      expect(find.textContaining('TTF'), findsNothing);
      await tap(tester, '取消');
      expect(await result, isNull);
    },
  );

  testWidgets(
    'Windows filters installed families and previews before applying',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(theme: EcjtuTheme.light, home: const Scaffold()),
      );
      final result = _open(tester, _TrialFonts());
      await tester.pumpAndSettle();
      await tap(tester, '已安装字体');
      expect(find.text('Alpha Sans'), findsOneWidget);
      await tester.enterText(find.byType(EcjtuTextField), '中文');
      await tester.pumpAndSettle();
      expect(find.text('Alpha Sans'), findsNothing);
      await tap(tester, '中文测试体');
      expect(tester.widget<Text>(find.text('今日课表')).style!.fontFamily, '中文测试体');
      await tap(tester, '应用');
      expect((await result)?.storageValue, 'installed:中文测试体');
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );

  testWidgets(
    'display settings clear a custom font only after confirming reset',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(theme: EcjtuTheme.light, home: const Scaffold()),
      );
      final changes = <AppSettings>[];
      showMobileSheet<void>(
        context: tester.element(find.byType(Scaffold)),
        builder: (_) => SettingsPage(
          focusSection: SettingsSection.appearance,
          settings: const AppSettings(
            displayFont: _TrialFonts.trial,
            fullPageFontScale: 115,
          ),
          onSettingsChanged: changes.add,
          onSectionBack: () {},
          onSelectSection: (_) {},
        ),
      );
      await tester.pumpAndSettle();
      await tap(tester, '试用字体');
      await tap(tester, '恢复默认');
      expect(changes, isEmpty);
      await tap(tester, '应用');
      expect(changes.single.displayFont, isNull);
      expect(changes.single.fontFamily, AppFontFamily.system);
      expect(find.text('思源黑体'), findsNothing);
      expect(changes.single.fullPageFontScale, 115);
      expect(find.text('试用字体'), findsNothing);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.iOS,
    }),
  );
}

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:huazhu/features/settings/settings_models.dart';
import 'package:huazhu/features/workbench/smart_work_widgets.dart';
import 'package:huazhu/theme/ecjtu_desktop_theme.dart';
import 'package:huazhu/theme/ecjtu_glass.dart';
import 'package:huazhu/theme/ecjtu_theme.dart';
import 'package:huazhu/widgets/ecjtu_icon.dart';

Widget _grid(
  List<String> titles, {
  required double width,
  double scale = 1,
  bool dark = false,
  DesktopColorStyle style = DesktopColorStyle.blue,
  bool sliver = false,
  ValueChanged<String>? onOpen,
}) {
  final grid = SmartWorkTileGrid(
    itemCount: titles.length,
    titleAt: (i) => titles[i],
    itemBuilder: (_, i, compact) => IgnorePointer(
      ignoring: onOpen == null,
      child: SmartWorkMenuTile(
        title: titles[i],
        compact: compact,
        icon: 'smart_work_clipboard.svg',
        onPressed: () => onOpen?.call(titles[i]),
      ),
    ),
  );
  final base = dark
      ? EcjtuTheme.darkFor(fontFamily: 'GridHan')
      : EcjtuTheme.lightFor(fontFamily: 'GridHan');
  return MaterialApp(
    theme: EcjtuDesktopTheme.apply(
      base.copyWith(platform: defaultTargetPlatform),
      style: style,
      preserveTypography: true,
    ),
    home: Scaffold(
      body: SizedBox(
        width: width,
        child: MediaQuery(
          data: MediaQueryData(
            size: Size(width + 24, 800),
            textScaler: TextScaler.linear(scale),
            boldText: scale > 1,
            letterSpacingOverride: scale > 1 ? 1 : null,
            lineHeightScaleFactorOverride: scale > 1 ? 1.5 : null,
          ),
          child: sliver
              ? CustomScrollView(slivers: [SmartWorkTileGrid.sliverList([grid])])
              : SingleChildScrollView(child: grid),
        ),
      ),
    ),
  );
}

List<Rect> _glyphs(WidgetTester tester, String title) {
  final p = tester.renderObject<RenderParagraph>(find.text(title));
  final text = p.text.toPlainText(includeSemanticsLabels: false);
  expect(text.replaceAll('\n', ''), title);
  final origin = p.localToGlobal(Offset.zero);
  return [
    for (var i = 0; i < text.length; i++)
      if (text[i] != '\n')
        p.getBoxesForSelection(TextSelection(baseOffset: i, extentOffset: i + 1))
            .single.toRect().shift(origin),
  ];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await (FontLoader('GridHan')
          ..addFont(rootBundle.load('assets/fonts/SourceHanSansCN-Medium.otf')))
        .load();
    await EcjtuIconPictures.load('smart_work_clipboard.svg');
  });
  const labels = ['快速评教', '快速辅导员评价', '快速学生互评'];
  for (final width in [320.0, 349.0]) {
    testWidgets(
      'workbench titles keep their own height and avoid orphan glyphs at $width',
      (t) async {
        await t.pumpWidget(
          MaterialApp(
            theme: EcjtuTheme.light.copyWith(platform: TargetPlatform.android),
            home: Scaffold(
              body: SizedBox(
                width: width,
                child: MediaQuery(
                  data: MediaQueryData(size: Size(width + 44, 852)),
                  child: SmartWorkTileGrid(
                    itemCount: labels.length,
                    titleAt: (i) => labels[i],
                    itemBuilder: (_, i, compact) => SmartWorkMenuTile(
                      title: labels[i],
                      compact: compact,
                      icon: 'smart_work_clipboard.svg',
                      onPressed: () {},
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
        final tops = labels.map((label) => t.getTopLeft(find.text(label)).dy).toList();
        expect(tops.first, tops.last);
        expect(tops[1], lessThanOrEqualTo(tops.first));
        final p = t.renderObject<RenderParagraph>(find.text(labels[1]));
        double top(int i) => p
            .getBoxesForSelection(
              TextSelection(baseOffset: i, extentOffset: i + 1),
            )
            .single
            .top;
        expect(top(6), top(5));
        if (width == 349) expect(top(6), top(0));
        expect(t.takeException(), isNull);
      },
    );
  }

  final phones = TargetPlatformVariant({
    TargetPlatform.android,
    TargetPlatform.iOS,
  });
  testWidgets('each icon and title stays centered even beside wrapped titles',
      (tester) async {
    const titles = [
      '日程', '财务信息管理平台', '数据展示与分析',
      '网盘', '通知', '问卷调查',
      '上网认证自动服务', '财务综合服务平台', '校园场地预约管理',
    ];
    for (final style in DesktopColorStyle.values) {
      for (final dark in [false, true]) {
        await tester.pumpWidget(_grid(titles, width: 349, style: style, dark: dark));
        await tester.pumpAndSettle();
        final tiles = find.byType(SmartWorkMenuTile);
        final icons = find.byType(EcjtuIcon);
        final pitch = _glyphs(tester, titles.first);
        final advance = pitch[1].left - pitch[0].left;
        final first = tester.getRect(tiles.first);
        for (final (i, title) in titles.indexed) {
          final tile = tester.getRect(tiles.at(i));
          final icon = tester.getRect(icons.at(i));
          final glyphs = _glyphs(tester, title);
          expect(tile.width, closeTo(first.width, .001));
          expect(tile.height, closeTo(first.height, .001));
          expect(icon.top - tile.top, closeTo(
            tester.getRect(icons.at(glyphs.last.top > glyphs.first.top ? 1 : 0)).top - first.top, .1));
          expect(icon.center.dx, closeTo(tile.center.dx, .01));
          expect(glyphs.first.top - icon.bottom,
              closeTo(pitch.first.top - tester.getRect(icons.first).bottom, .1));
          expect(glyphs[1].left - glyphs[0].left, closeTo(advance, .1));
          expect(tile.bottom - glyphs.last.bottom, greaterThanOrEqualTo(7));
          if (title.length == 8) {
            expect(glyphs[3].top, glyphs.first.top, reason: title);
            expect(glyphs[4].top, greaterThan(glyphs.first.top), reason: title);
            expect(glyphs[4].top, glyphs.last.top, reason: title);
            expect(glyphs[4].left, closeTo(glyphs.first.left, .1));
          } else {
            expect(glyphs.last.top, glyphs.first.top);
          }
          expect((icon.top + glyphs.last.bottom) / 2, closeTo(tile.center.dy, 2));
          expect(tester.widget<EcjtuIcon>(icons.at(i)).color,
              EcjtuGlass.of(tester.element(tiles.at(i))).accent);
        }
        expect(tester.takeException(), isNull);
      }
    }
  }, variant: phones);

  testWidgets('narrow large text and sliver rows preserve labels and tap targets',
      (tester) async {
    const titles = [
      '通知', '场馆开放预约服务', '日程', '学生事务管理平台',
      '教室\n借用', '综合信息服务中心入口及办事指南',
    ];
    final opened = <String>[];
    for (final (width, scale, sliver) in [
      (276.0, 2.0, false),
      (320.0, 1.75, true),
      (640.0, 1.6, true),
      (302.0, 2.25, false),
    ]) {
      await tester.pumpWidget(_grid(
        titles,
        width: width,
        scale: scale,
        sliver: sliver,
        onOpen: opened.add,
      ));
      await tester.pumpAndSettle();
      final tiles = find.byType(SmartWorkMenuTile);
      final icons = find.byType(EcjtuIcon);
      expect(tiles, findsNWidgets(titles.length));
      expect(tester.getTopLeft(icons.at(1)).dy, lessThan(tester.getTopLeft(icons.first).dy));
      for (final (i, title) in titles.indexed) {
        final tile = tester.getRect(tiles.at(i));
        final label = find.text(title);
        final paragraph = tester.renderObject<RenderParagraph>(label);
        expect(paragraph.text.toPlainText(), title);
        expect(paragraph.didExceedMaxLines, title == titles.last, reason: title);
        expect(tester.getRect(label).bottom, lessThanOrEqualTo(tile.bottom - 8));
        expect(tester.getRect(label).width, lessThanOrEqualTo(tile.width));
        if (title.length == 8) {
          final glyphs = _glyphs(tester, title);
          expect(glyphs[3].top, glyphs.first.top);
          expect(glyphs[4].top, greaterThan(glyphs.first.top));
          expect(glyphs[4].top, glyphs.last.top);
        }
      }
      opened.clear();
      await tester.tap(find.text(titles[1]));
      expect(opened, [titles[1]]);
      expect(tester.takeException(), isNull);
    }
  }, variant: phones);
}

import 'dart:io';
import 'dart:ui' as ui;

import 'package:huazhu/features/workbench/notices_calendar_body.dart';
import 'package:huazhu/theme/ecjtu_theme.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_widget_from_html_core/flutter_widget_from_html_core.dart';
import 'package:html/parser.dart' as parser;

Future<Map<String, TextStyle>> _noticeTextStyles(
  WidgetTester tester,
  String html, {
  TargetPlatform platform = TargetPlatform.windows,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: EcjtuTheme.light.copyWith(platform: platform),
      home: Scaffold(
        body: SingleChildScrollView(
          child: NoticeBody(
            content: html,
            baseUrl: null,
            loadAsset: (_) async => Uint8List(0),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  final styles = <String, TextStyle>{};
  void collect(InlineSpan span, TextStyle inherited) {
    if (span is! TextSpan) return;
    final style = inherited.merge(span.style);
    final text = span.text?.trim();
    if (text != null && text.isNotEmpty) styles[text] = style;
    for (final child in span.children ?? const <InlineSpan>[]) {
      collect(child, style);
    }
  }

  final richText = find.descendant(
    of: find.byType(NoticeBody),
    matching: find.byType(RichText),
  );
  for (final paragraph in tester.renderObjectList<RenderParagraph>(richText)) {
    collect(paragraph.text, const TextStyle());
  }
  expect(tester.takeException(), isNull);
  return styles;
}

Future<Uint8List> _glyphPixels(InlineSpan span) async {
  final painter = TextPainter(text: span, textDirection: TextDirection.ltr)
    ..layout();
  final recorder = ui.PictureRecorder();
  painter.paint(Canvas(recorder), Offset.zero);
  final picture = recorder.endRecording();
  final image = await picture.toImage(160, 64);
  final bytes = await image.toByteData();
  image.dispose();
  picture.dispose();
  painter.dispose();
  return bytes!.buffer.asUint8List();
}

void main() {
  final kaiTi = File('C:/Windows/Fonts/simkai.ttf');
  final times = File('C:/Windows/Fonts/times.ttf');
  final simSun = File('C:/Windows/Fonts/simsun.ttc');
  final windowsFonts =
      kaiTi.existsSync() && times.existsSync() && simSun.existsSync();
  setUpAll(() async {
    await (FontLoader(
          'SourceHanSansCN',
        )..addFont(rootBundle.load('assets/fonts/SourceHanSansCN-Regular.otf')))
        .load();
    if (windowsFonts) {
      for (final (family, file) in [
        ('KaiTi', kaiTi),
        ('Times New Roman', times),
        ('SimSun', simSun),
      ]) {
        await (FontLoader(family)
              ..addFont(file.readAsBytes().then(ByteData.sublistView)))
            .load();
      }
    }
  });
  testWidgets('notice fonts on Windows use authored families in text spans', (
    tester,
  ) async {
    final styles = await _noticeTextStyles(tester, '''
<style>
  .section {font-family: 楷体; font-size: 20px}
  .section .heading {font-family: "Microsoft YaHei", 黑体}
  .important {font-family: 黑体 !important}
</style>
<div class="section">
  <p>继承字体<strong class="heading">多词字体</strong><span style="font-family:'仿宋_GB2312'">内联字体</span></p>
  <p><font face="Times New Roman, 宋体">旧式字体</font></p>
  <p><font face="楷体" style="font-family:微软雅黑">覆盖旧式</font></p>
  <p class="important" style="font-family: 楷体">优先级</p>
  <div style="font-weight:700">
    <table><tr><td>继承表格</td><td style="font: 16px 宋体">单元格</td></tr></table>
  </div>
</div>
''');
    expect(styles['继承字体']!.fontFamily, 'KaiTi');
    expect(styles['多词字体']!.fontFamily, 'Microsoft YaHei');
    expect(styles['多词字体']!.fontFamilyFallback, contains('SimHei'));
    expect(styles['多词字体']!.fontWeight, FontWeight.bold);
    expect(styles['内联字体']!.fontFamilyFallback, contains('FangSong'));
    expect(styles['旧式字体']!.fontFamily, 'Times New Roman');
    expect(styles['旧式字体']!.fontFamilyFallback, contains('SimSun'));
    expect(styles['覆盖旧式']!.fontFamily, 'Microsoft YaHei');
    expect(styles['优先级']!.fontFamily, 'SimHei');
    expect(styles['继承表格']!.fontFamily, 'KaiTi');
    expect(styles['继承表格']!.fontWeight, FontWeight.bold);
    expect(styles['继承表格']!.fontSize, 20);
    expect(styles['单元格']!.fontFamily, 'SimSun');
    expect(styles['单元格']!.fontWeight, FontWeight.normal);
    expect(styles['单元格']!.fontSize, 16);
  });

  test('notice links keep the page origin and reject non-web actions', () {
    final base = Uri.parse('https://example.org/notices/item');
    expect(noticeWebLink('../guide?year=2026#credits', base: base),
        Uri.parse('https://example.org/guide?year=2026#credits'));
    expect(noticeWebLink('//example.com/path', base: base)?.scheme, 'https');
    for (final href in ['', '#section', 'javascript:alert(1)', 'file:///private',
        'data:text/html,hello', 'https://user:pass@example.org']) {
      expect(noticeWebLink(href, base: base), isNull);
    }
  });

  testWidgets('diagonal header preserves authored fonts after a drawing run', (tester) async {
    final styles = await _noticeTextStyles(tester, '''
<style>p.heading { font-family:楷体; font-size:21px; }</style>
<table><tr><td><p align="right" class="heading">
<span style="font-family:Arial;font-size:12px"><img width="133" height="49" src="line.png"></span>
<strong><span>专业</span></strong></p>
<p class="heading"><span>模块</span></p></td><td>学分</td></tr></table>''');
    for (final label in ['专业', '模块']) {
      expect(styles[label]!.fontFamily, 'KaiTi');
      expect(styles[label]!.fontSize, 21);
    }
    expect(styles['专业']!.fontWeight, FontWeight.bold);
  });

  testWidgets('diagonal header retains nested formatting across a line break', (tester) async {
    final styles = await _noticeTextStyles(tester, '''
<table><tr><td style="mso-diagonal-down:solid 1pt">
<p style="font-family:楷体;font-size:21px"><span><strong>类别</strong><br>名称</span></p>
</td><td>数量</td></tr></table>''');
    for (final name in ['类别', '名称']) {
      expect(styles[name]!.fontFamily, 'KaiTi');
      expect(styles[name]!.fontSize, 21);
    }
  });

  testWidgets('diagonal header separates column and row labels without a bitmap row', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1352, 530);
    addTearDown(tester.view.reset);
    final capture = GlobalKey();
    var loads = 0;
    final urls = <String>[];
    await tester.pumpWidget(MaterialApp(
      theme: EcjtuTheme.dark.copyWith(platform: TargetPlatform.windows),
      home: RepaintBoundary(key: capture, child: Scaffold(
        body: Padding(
          padding: const EdgeInsets.all(16),
          child: NoticeBody(
            content: '''
<table border="1" cellspacing="0" style="font-family:KaiTi;font-size:21px">
<tr><td><p align="right"><span style="font-family:Arial;font-size:12px"><img width="133" height="49" src="line.png"></span>
<span>专业</span></p><p>模块</p></td>
<td>工、理学分</td><td>经、管、法（学分）</td><td>文、艺术（学分）</td><td>教育（体育）（学分）</td></tr>
<tr align="center"><td>身心健康类</td><td>2</td><td>2</td><td>2</td><td>–</td></tr>
<tr align="center"><td>科学技术类<br>（科技创新类）</td><td>–</td><td>2</td><td>2</td><td>2</td></tr>
<tr align="center"><td>人文艺术类<br>（美学教育类）</td><td>2</td><td>2</td><td>–</td><td>2</td></tr>
<tr align="center"><td>经管法学类<br>（经管文法类）</td><td>2</td><td>–</td><td>2</td><td>2</td></tr>
</table><a href="../guide">课程说明</a>''',
            baseUrl: Uri.parse('https://example.org/notices/item'),
            loadAsset: (_) async { loads++; return Uint8List(0); },
            onTapUrl: (url) async { urls.add(url); return true; },
          ),
        ),
      )),
    ));
    await tester.pumpAndSettle();
    final line = find.byKey(const ValueKey('notice-diagonal-header'));
    expect(line, findsOneWidget);
    expect(loads, 0);
    final rect = tester.getRect(line);
    expect(rect.height, lessThan(105));
    expect(rect.width, greaterThan(100));
    expect(tester.getCenter(find.text('专业', findRichText: true)).dy,
        lessThan(tester.getCenter(find.text('模块', findRichText: true)).dy));
    await tester.tap(find.text('课程说明', findRichText: true));
    await tester.pumpAndSettle();
    expect(urls, ['https://example.org/guide']);
  });
  testWidgets('notice fonts preserve Word and document styles', (tester) async {
    final styles = await _noticeTextStyles(tester, r'''
<html><head><style><!--
  body { font-family: 宋体 }
  p.MsoNormal, div.MsoNormal {
    font-family:"Times New Roman",serif;
    mso-fareast-font-family:仿宋_GB2312;
  }
  body .title {font:italic bold 18px/1.5 '华文仿宋', serif}
--></style></head>
<body style="font-family: 楷体-GB2312">
  <p>页面字体</p>
  <p class="MsoNormal">中西文</p>
  <p style="mso-fareast-font-family:楷体">东亚字体</p>
  <p style="mso-ascii-font-family:'Times New Roman';mso-fareast-font-family:宋体">西文声明</p>
  <p class="title">简写</p>
  <p style="font-family:方正小标宋简体">小标宋</p>
  <p style="font-family:\5B8B\4F53">转义</p>
  <table><tr><td>表内继承</td><td><font face="黑体">表内指定</font></td></tr></table>
</body></html>''');
    expect(styles['页面字体']!.fontFamily, 'KaiTi_GB2312');
    expect(styles['页面字体']!.fontFamilyFallback, contains('KaiTi'));
    expect(styles['中西文']!.fontFamily, 'Times New Roman');
    expect(
      styles['中西文']!.fontFamilyFallback,
      ['FangSong_GB2312', 'FangSong', 'SimSun'],
    );
    expect(styles['东亚字体']!.fontFamily, 'KaiTi');
    expect(styles['西文声明']!.fontFamily, 'Times New Roman');
    expect(styles['西文声明']!.fontFamilyFallback, ['SimSun']);
    expect(styles['简写']!.fontFamily, 'STFangsong');
    expect(styles['简写']!.fontStyle, FontStyle.italic);
    expect(styles['简写']!.fontWeight, FontWeight.bold);
    expect(styles['简写']!.fontSize, 18);
    expect(styles['小标宋']!.fontFamily, 'FZXiaoBiaoSong-B05S');
    expect(styles['小标宋']!.fontFamilyFallback, contains('SimSun'));
    expect(styles['转义']!.fontFamily, 'SimSun');
    expect(styles['表内继承']!.fontFamily, 'KaiTi_GB2312');
    expect(styles['表内指定']!.fontFamily, 'SimHei');
  });
  testWidgets('notice fonts use web defaults for Windows text and tables', (
    tester,
  ) async {
    final styles = await _noticeTextStyles(tester, '''
<p>缺省正文</p>
<table><tr><td>缺省表格</td></tr></table>
<p style="font-family:serif">衬线</p>
<p style="font-family:'Times New Roman'">西文字体</p>
<p style="font-family:sans-serif">无衬线</p>
<p style="font-family:SourceHanSansCN">指定字体</p>
''');
    for (final label in ['缺省正文', '缺省表格', '衬线', '西文字体']) {
      expect(styles[label]!.fontFamily, 'Times New Roman');
      expect(styles[label]!.fontFamilyFallback, ['SimSun']);
    }
    expect(styles['无衬线']!.fontFamilyFallback, contains('Microsoft YaHei'));
    expect(styles['指定字体']!.fontFamily, 'SourceHanSansCN');
  });
  testWidgets('notice fonts resolve the same markup by platform', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    const html = '''
<style>body {font-family: 楷体; font-size: 15pt}</style>
<p>正文</p>
<table><tr><td>表格</td><td style="font-family:KaiTi_GB2312">表格楷体</td></tr></table>
<p style="font-family:仿宋">仿宋</p>
<p style="font-family:Custom Office Font, 楷体">多字体</p>
<p style="font-family:宋体, 楷体">指定回退</p>
''';
    for (final platform in [
      TargetPlatform.windows,
      TargetPlatform.android,
      TargetPlatform.iOS,
      TargetPlatform.windows,
    ]) {
      final styles = await _noticeTextStyles(tester, html, platform: platform);
      final windows = platform == TargetPlatform.windows;
      final kai = windows ? 'KaiTi' : 'LXGWWenKai';
      expect(styles['正文']!.fontFamily, kai);
      expect(styles['表格']!.fontFamily, kai);
      expect(styles['正文']!.fontSize, 17);
      expect(styles['表格']!.fontSize, 17);
      expect(styles['表格楷体']!.fontFamily, windows ? 'KaiTi_GB2312' : kai);
      expect(styles['多字体']!.fontFamily, 'Custom Office Font');
      expect(styles['多字体']!.fontFamilyFallback, contains(kai));
      expect(styles['指定回退']!.fontFamilyFallback!.first, kai);
      if (!windows) {
        expect(styles['仿宋']!.fontFamilyFallback, contains('serif'));
      }
    }
  });
  for (final (css, expected) in [
    ('', 'SimSun'),
    ('font-family:"Times New Roman";mso-fareast-font-family:楷体', 'KaiTi'),
  ]) {
    testWidgets(
      'notice fonts paint Chinese glyphs with $expected on Windows',
      (tester) async {
        const label = '通知正文';
        final styles = await _noticeTextStyles(
          tester,
          "<p style='font-size:32px;$css'>$label</p>",
        );
        final paragraph = tester.renderObject<RenderParagraph>(
          find.byWidgetPredicate(
            (w) => w is RichText && w.text.toPlainText() == label,
          ),
        );
        TextSpan reference(String family) => TextSpan(
          text: label,
          style: styles[label]!.copyWith(
            fontFamily: family,
            fontFamilyFallback: const [],
          ),
        );
        await tester.runAsync(() async {
          final actual = await _glyphPixels(paragraph.text);
          final wanted = await _glyphPixels(reference(expected));
          final sans = await _glyphPixels(reference('SourceHanSansCN'));
          expect(listEquals(actual, wanted), isTrue);
          expect(listEquals(actual, sans), isFalse);
        });
        expect(tester.takeException(), isNull);
      },
      skip: !windowsFonts,
    );
  }
  testWidgets('timetable notice columns survive maximize and restore', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1000, 1000);
    final capture = GlobalKey();
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      MaterialApp(
        theme: EcjtuTheme.dark.copyWith(platform: TargetPlatform.windows),
        home: RepaintBoundary(
          key: capture,
          child: Scaffold(
            body: SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: NoticeBody(
                  baseUrl: null,
                  loadAsset: (_) async => Uint8List(0),
                  content: '''
<table border="1" cellspacing="0" width="800" style="font-family:SourceHanSansCN;font-size:20px">
<tr><td width="60"><p>单元</p></td><td width="60"><p>节次</p></td>
<td width="220"><p>1. 南区教25栋</p><p>2. 北区教31栋第2、3层</p><p>3. 教学楼除外的教学场地（含体育课及实践类教学等）</p></td>
<td width="220"><p>1. 南区逸夫楼（教14栋）</p><p>2. 北区教31栋第4、5、6层、教38栋等教学楼</p></td>
<td width="220"><p>南区教6栋、教10栋、图书馆</p></td></tr>
<tr><td rowspan="2">上午</td><td>1</td><td>8:00–8:45</td><td>8:00–8:45</td><td>8:00–8:45</td></tr>
<tr><td>2</td><td>8:55–9:40</td><td>8:55–9:40</td><td>8:55–9:40</td></tr>
<tr><td>下午</td><td>5</td><td colspan="3">14:00–14:45</td></tr>
</table>''',
                ),
              ),
            ),
          ),
        ),
      ),
    );
    final measurements = <double>[];
    for (final width in [1000.0, 1800.0, 1000.0, 760.0, 1800.0, 1000.0]) {
      tester.view.physicalSize = Size(width, 1000);
      await tester.pumpAndSettle();
      final paragraphs = tester
          .renderObjectList<RenderParagraph>(find.byType(RichText))
          .toList();
      final unit = paragraphs.singleWhere((p) => p.text.toPlainText() == '单元');
      final building = paragraphs.singleWhere(
        (p) => p.text.toPlainText() == '1. 南区逸夫楼（教14栋）',
      );
      expect(building.size.width, greaterThan(unit.size.width * 1.5));
      final lines = building.getBoxesForSelection(
        TextSelection(
          baseOffset: 0,
          extentOffset: building.text.toPlainText().length,
        ),
      );
      expect(lines, isNotEmpty);
      expect(
        lines.map((line) => line.top).toSet().length,
        lessThanOrEqualTo(2),
      );
      if (width == 1000) measurements.add(building.size.width);
      if (width == 1800 && measurements.length == 1) {
        await tester.runAsync(() async {
          final picture =
              await (capture.currentContext!.findRenderObject()
                      as RenderRepaintBoundary)
                  .toImage();
          final bytes = await picture.toByteData(
            format: ui.ImageByteFormat.png,
          );
          await File(
            'build/notice-table-wide-component.png',
          ).writeAsBytes(bytes!.buffer.asUint8List());
          picture.dispose();
        });
      }
      expect(tester.takeException(), isNull);
    }
    for (final measurement in measurements.skip(1)) {
      expect(measurement, closeTo(measurements.first, .01));
    }
  });
  testWidgets(
    'theme maps neutral HTML colors and preserves authored red and blue',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: EcjtuTheme.dark.copyWith(platform: TargetPlatform.windows),
          home: Scaffold(
            body: NoticeBody(
              baseUrl: null,
              loadAsset: (_) async => Uint8List(0),
              content:
                  '<p style="color:#000000;background-color:#ffffff">neutral</p>'
                  '<p style="color:#ff0000">red</p><p style="color:#0066ff">blue</p>'
                  '<table bgcolor="#111C2E"><tr><td>table</td></tr></table>',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final rendered = tester
          .widget<HtmlWidget>(find.byType(HtmlWidget).first)
          .html;
      expect(rendered, contains('color:#ff0000'));
      expect(rendered, contains('color:#0066ff'));
      expect(rendered.toLowerCase(), isNot(contains('#111c2e')));
      expect(rendered, isNot(contains('color:#000000')));
      expect(rendered, isNot(contains('background-color:#ffffff')));
      expect(rendered, contains('background-color:transparent'));
      expect(tester.takeException(), isNull);
    },
  );
  for (final width in [480.0, 1000.0, 1800.0]) {
    testWidgets('narrow editor columns expand before wrapping at $width', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 900);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(20),
              child: NoticeBody(
                baseUrl: null,
                loadAsset: (_) async => Uint8List(0),
                content: '''
<table width="300"><colgroup><col width="35"><col width="70"><col width="60"></colgroup>
<tr><td width="35">1</td><td style="width:70px"><p><span style="display:inline-block;width:40px">大学生医疗保险办理通知</span></p></td><td width="60">已办理</td></tr>
</table>
<p align="right"><span style="display:inline-block;width:40px">华东交通大学学生工作处</span></p>
''',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final paragraphs = tester
          .renderObjectList<RenderParagraph>(find.byType(RichText))
          .toList();
      final signature = paragraphs.singleWhere(
        (p) => p.text.toPlainText() == '华东交通大学学生工作处',
      );
      expect(signature.size.width, closeTo(width - 40, 1));
      expect(signature.textAlign, TextAlign.right);
      if (width >= 1000) {
        final text = paragraphs.singleWhere(
          (p) => p.text.toPlainText() == '大学生医疗保险办理通知',
        );
        final boxes = text.getBoxesForSelection(
          const TextSelection(baseOffset: 0, extentOffset: 12),
        );
        expect(boxes.map((b) => b.top).toSet().length, 1);
      }
      expect(tester.takeException(), isNull);
    });
    testWidgets('notice cells and signature use available width $width', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 1000);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      await tester.pumpWidget(
        MaterialApp(
          theme: EcjtuTheme.light.copyWith(platform: TargetPlatform.windows),
          home: Scaffold(
            body: SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: NoticeBody(
                  baseUrl: null,
                  loadAsset: (_) async => Uint8List(0),
                  content: '''
<style>.signature {text-align:right;width:200px;margin-left:180px;text-indent:2em}</style>
<table border="1" cellspacing="0" width="600">
<tr><td width="60"><p style="width:12px">10</p></td>
<td width="500"><p style="width:110px;max-width:110px">南区教25栋、北区教31栋第2、3层</p></td></tr>
</table>
<p class="signature">教务处 研究生院</p>
<p align="right" style="width:100px;margin-right:80px">2026年9月16日</p>
''',
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final root = tester.widget<HtmlWidget>(find.byType(HtmlWidget).first);
      final html = parser.parseFragment(root.html);
      for (final paragraph in html.querySelectorAll('td p')) {
        expect(paragraph.attributes['style'] ?? '', isNot(contains('width:')));
      }
      final signature = html.querySelector('.signature')!;
      expect(signature.attributes['style'], contains('text-align:right'));
      expect(signature.attributes['style'], contains('width:100%'));
      expect(signature.attributes['style'], contains('margin-left:0'));
      final paragraphs = tester
          .renderObjectList<RenderParagraph>(find.byType(RichText))
          .toList();
      for (final label in ['教务处 研究生院', '2026年9月16日']) {
        final paragraph = paragraphs.singleWhere(
          (p) => p.text.toPlainText() == label,
        );
        expect(paragraph.textAlign, TextAlign.right);
        expect(paragraph.size.width, closeTo(width - 40, 1));
        final end = paragraph.localToGlobal(Offset(paragraph.size.width, 0)).dx;
        expect(end, closeTo(width - 20, 1));
        // Latin and Chinese runs on the same line have different tight bounds.
        final boxes = paragraph.getBoxesForSelection(
          TextSelection(baseOffset: 0, extentOffset: label.length),
          boxHeightStyle: ui.BoxHeightStyle.max,
        );
        expect(boxes.map((b) => b.top).toSet().length, 1);
      }
      if (width >= 1000) {
        final cell = paragraphs.singleWhere(
          (p) => p.text.toPlainText() == '南区教25栋、北区教31栋第2、3层',
        );
        expect(cell.size.width, greaterThan(110));
        expect(
          cell
              .getBoxesForSelection(
                TextSelection(
                  baseOffset: 0,
                  extentOffset: cell.text.toPlainText().length,
                ),
                boxHeightStyle: ui.BoxHeightStyle.max,
              )
              .map((b) => b.top)
              .toSet()
              .length,
          1,
        );
      }
      expect(tester.takeException(), isNull);
    });
  }
}

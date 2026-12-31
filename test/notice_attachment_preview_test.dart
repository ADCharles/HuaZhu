import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:two_dimensional_scrollables/two_dimensional_scrollables.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:huazhu/features/workbench/notice_document_pages.dart';
import 'package:huazhu/data/demo_accounts.dart';
import 'package:huazhu/theme/ecjtu_theme.dart';
import 'package:huazhu/widgets/ai_controls_scope.dart';
import 'package:huazhu/widgets/ecjtu_desktop_shell.dart';
import 'package:huazhu/widgets/ecjtu_pane_surface.dart';
import 'package:huazhu/widgets/ecjtu_scaled_surface.dart';
import 'package:huazhu/widgets/ecjtu_scroll_behavior.dart';
import 'package:huazhu/widgets/mobile_chrome_button.dart';
import 'package:huazhu/widgets/mobile_glass_search.dart';
import 'package:huazhu/widgets/mobile_sheet_header.dart';
import 'package:huazhu/features/workbench/notice_attachment_preview.dart';
import 'package:huazhu/features/workbench/notice_spreadsheet.dart';
import 'package:huazhu/features/workbench/notice_preview_controls.dart';
import 'package:huazhu/features/workbench/notices_calendar_models.dart';

Uint8List _workbook() {
  final files = <String, String>{
    'xl/workbook.xml':
        '<workbook xmlns:r="office"><sheets><sheet name="立项名单" r:id="s1"/><sheet name="说明" r:id="s2"/></sheets></workbook>',
    'xl/_rels/workbook.xml.rels':
        '<Relationships><Relationship Id="s1" Target="worksheets/s1.xml"/><Relationship Id="s2" Target="/xl/worksheets/s2.xml"/></Relationships>',
    'xl/styles.xml':
        '<styleSheet><cellXfs><xf numFmtId="0"/><xf numFmtId="10"/><xf numFmtId="14"/></cellXfs></styleSheet>',
    'xl/sharedStrings.xml':
        '<sst><si><r><t>项目</t></r><r><t>名称</t></r></si></sst>',
    'xl/worksheets/s1.xml':
        '<worksheet><sheetData><row r="1"><c r="A1" t="s"><v>0</v></c></row><row r="3"><c r="A3" s="2"><v>45658</v></c><c r="C3" s="1"><f>1/4</f><v>0.25</v></c></row></sheetData><mergeCells><mergeCell ref="A1:C1"/></mergeCells></worksheet>',
    'xl/worksheets/s2.xml':
        '<worksheet><sheetData><row><c t="inlineStr"><is><t>分组说明</t></is></c></row></sheetData></worksheet>',
  };
  final archive = Archive();
  for (final entry in files.entries) {
    archive.addFile(ArchiveFile.string(entry.key, entry.value));
  }
  return ZipEncoder().encodeBytes(archive);
}

void main() {
  for (final size in [
    const Size(320, 604),
    const Size(393, 852),
    const Size(1150, 760),
  ]) {
    testWidgets('preview handles wide workbooks at $size', (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = size;
      addTearDown(t.view.reset);
      final phone = size.width < 600;
      final csv = utf8.encode(
        [
          '序号,项目名称,项目类型,申报单位,负责人,年份',
          for (int i = 1; i <= 18; i++) '$i,高校教育教学改革与实践研究,重点项目,计算机学院,李老师,2026',
        ].join('\n'),
      );
      final file = NoticeAttachment(
        name: '2026年研究生教育教学改革项目立项名单及相关说明.csv',
        url: Uri.https('example.invalid', '/sheet.csv'),
      );
      Uint8List? download;
      await t.pumpWidget(
        MaterialApp(
          theme: EcjtuTheme.light.copyWith(
            platform: phone ? TargetPlatform.android : TargetPlatform.windows,
          ),
          home: Scaffold(
            body: Builder(
              builder: (context) => GestureDetector(
                onTap: () => showNoticeAttachmentPreview(
                  context,
                  file,
                  load: (_) async => csv,
                  download: (data) async {
                    download = data;
                  },
                  source: NoticePreviewSource(
                    pages: (_) => fail('no conversion needed'),
                    image: (_) => fail('no rasterization needed'),
                  ),
                ),
                child: const Text('预览'),
              ),
            ),
          ),
        ),
      );
      await t.tap(find.text('预览'));
      await t.pumpAndSettle();
      expect(find.byType(NoticeSpreadsheet), findsOneWidget);
      if (phone) {
        expect(find.byType(MobileChromeButton), findsNWidgets(2));
        expect(find.byType(MobileSheetHeader), findsOneWidget);
        final table = t.getRect(find.byType(TableView));
        final controller = t
            .widget<NoticeSpreadsheet>(find.byType(NoticeSpreadsheet))
            .vertical!;
        final drag = await t.startGesture(table.center);
        for (var i = 0; i < 22; i++) {
          await drag.moveBy(const Offset(0, -5));
          await t.pump(const Duration(milliseconds: 12));
        }
        expect(controller.offset, greaterThan(50));
        await drag.up();
        await t.pumpAndSettle();
        controller.jumpTo(0);
        await t.pumpAndSettle();
        expect(table.top, lessThan(t.getCenter(find.byTooltip('关闭')).dy));
        expect(table.bottom, greaterThan(t.getCenter(find.byTooltip('放大')).dy));
        expect(
          t.getTopLeft(find.text('序号')).dy,
          greaterThan(t.getBottomLeft(find.byTooltip('关闭')).dy),
        );
        expect(t.getRect(find.text('年份')).right, lessThanOrEqualTo(size.width));
        await t.tap(find.byTooltip('切换表格缩放'));
        await t.pumpAndSettle();
        expect(find.text('100%'), findsOneWidget);
        await t.tap(find.byTooltip('切换表格缩放'));
        await t.pumpAndSettle();
        expect(t.getRect(find.text('年份')).right, lessThanOrEqualTo(size.width));
      }
      if (!phone) {
        await t.tap(find.byTooltip('放大'));
        await t.pumpAndSettle();
        final table = t.widget<NoticeSpreadsheet>(
          find.byType(NoticeSpreadsheet),
        );
        final x = table.horizontal!.offset;
        final y = table.vertical!.offset;
        final mouse = await t.startGesture(
          t.getCenter(find.byType(TableView)),
          kind: PointerDeviceKind.mouse,
        );
        await mouse.moveBy(const Offset(-12, -14));
        await mouse.moveBy(const Offset(-32, -40));
        await mouse.up();
        await mouse.removePointer();
        await t.pumpAndSettle();
        expect(table.horizontal!.offset, greaterThan(x));
        expect(table.vertical!.offset, greaterThan(y));
      }
      final origin = t.getCenter(find.byTooltip('查找'));
      if (phone) {
        expect(t.getSize(find.byTooltip('查找')), const Size.square(44));
      }
      await t.tap(find.byTooltip('查找'));
      if (phone) {
        await t.pump();
        await t.pump(const Duration(milliseconds: 78));
        expect(t.getCenter(find.byTooltip('查找')).dx, lessThan(origin.dx));
        expect(find.byType(MobileGlassSearch), findsOneWidget);
      }
      await t.pumpAndSettle();
      if (phone) {
        expect(
          t.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus,
          isTrue,
        );
        expect(
          t.widget<MobileGlassSearch>(find.byType(MobileGlassSearch)).height,
          44,
        );
        final pill = find.ancestor(
          of: find.text('0 / 0'),
          matching: find.byType(PreviewActionGroup),
        );
        expect(
          t.getTopLeft(find.text('0 / 0')).dx - t.getTopLeft(pill).dx,
          greaterThanOrEqualTo(15),
        );
        expect(
          find.ancestor(
            of: find.byTooltip('下一处'),
            matching: find.byType(MobileActionSurface),
          ),
          findsNothing,
        );
        expect(find.byType(MobileGlassSearch), findsOneWidget);
        expect(find.byTooltip('放大'), findsNothing);
      }
      await t.enterText(find.byType(EditableText), '学院');
      await t.pumpAndSettle(const Duration(milliseconds: 160));
      expect(find.text('1 / 18'), findsOneWidget);
      if (phone) {
        t.view.viewInsets = const FakeViewPadding(bottom: 226);
        await t.pumpAndSettle();
        await t.tap(find.byTooltip('上一处'));
        await t.pumpAndSettle();
        expect(find.text('18 / 18'), findsOneWidget);
        expect(
          t.getBottomLeft(find.text('18')).dy,
          lessThan(t.getTopLeft(find.byType(MobileGlassSearch)).dy),
        );
        await t.tap(find.byTooltip('下一处'));
        await t.pumpAndSettle();
        expect(find.text('1 / 18'), findsOneWidget);
        t.view.resetViewInsets();
        await t.pumpAndSettle();
      }
      await t.tap(find.byTooltip('结束查找'));
      if (phone) {
        await t.pump();
        await t.pump(const Duration(milliseconds: 96));
        expect(find.byType(MobileGlassSearch), findsOneWidget);
      }
      await t.pumpAndSettle();
      if (phone) {
        expect(t.getCenter(find.byTooltip('查找')), origin);
        expect(find.byType(MobileGlassSearch), findsNothing);
      }
      await t.tap(find.bySemanticsLabel('下载').hitTestable().first);
      if (phone) {
        await t.pump();
        expect(download, isNull);
      }
      await t.pumpAndSettle();
      expect(download, same(csv));
      expect(t.takeException(), isNull);
    });
  }

  testWidgets(
    'preview keeps controls in the workspace and restores the same notice',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(393, 852);
      addTearDown(t.view.reset);
      const surface = ValueKey('preview surface');
      final pending = Completer<Uint8List>();
      var opens = 0;
      final file = NoticeAttachment(
        name: '附件.txt',
        url: Uri.https('example.invalid', '/a.txt'),
      );
      await t.pumpWidget(
        MaterialApp(
          theme: EcjtuTheme.light.copyWith(platform: TargetPlatform.android),
          home: Scaffold(
            body: AiControlsScope(
              wrapDialog: (_, child) =>
                  KeyedSubtree(key: surface, child: child),
              child: Builder(
                builder: (context) => GestureDetector(
                  onTap: () => showNoticeAttachmentPreview(
                    context,
                    file,
                    load: (_) async =>
                        ++opens == 1 ? pending.future : utf8.encode('附件正文'),
                    download: (_) async => fail('unexpected download'),
                  ),
                  child: const Center(child: Text('通知详情')),
                ),
              ),
            ),
          ),
        ),
      );
      final notice = find.text('通知详情');
      final original = t.element(notice);
      for (final method in ['loading', 'close', 'back', 'drag']) {
        await t.tap(notice);
        await t.pumpAndSettle();
        expect(
          find
              .descendant(
                of: find.byKey(surface),
                matching: find.byTooltip('关闭'),
              )
              .hitTestable(),
          findsOneWidget,
        );
        if (method != 'loading') {
          expect(find.text('附件正文'), findsOneWidget);
          expect(find.bySemanticsLabel('下载').hitTestable(), findsOneWidget);
        }
        if (method == 'back') {
          await t.binding.handlePopRoute();
        } else if (method == 'drag') {
          await t.drag(find.text('附件.txt'), const Offset(0, 620));
        } else {
          await t.tap(find.byTooltip('关闭'));
        }
        await t.pumpAndSettle();
        if (method == 'loading') {
          pending.complete(utf8.encode('旧附件'));
          await t.pump();
        }
        expect(find.byKey(surface), findsNothing);
        expect(t.element(notice.hitTestable()), same(original));
        expect(Navigator.of(original).canPop(), isFalse);
        expect(t.takeException(), isNull);
      }
    },
  );

  testWidgets('phone spreadsheet searches across sheets, zooms and resets', (
    t,
  ) async {
    t.view.physicalSize = const Size(360, 710);
    t.view.devicePixelRatio = 1;
    addTearDown(() => t.view.resetPhysicalSize());
    addTearDown(() => t.view.resetDevicePixelRatio());
    final view = GlobalKey<NoticeSpreadsheetState>();
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NoticeSpreadsheet(
            key: view,
            sheets: parseNoticeSheets((_workbook(), 'xlsx')),
          ),
        ),
      ),
    );
    view.currentState!.toggleSearch();
    await t.pump();
    await t.enterText(
      find.byWidgetPredicate((widget) => widget is TextField),
      '分组说明',
    );
    await t.pump(const Duration(milliseconds: 200));
    await t.pumpAndSettle();
    expect(find.text('1 / 1'), findsOneWidget);
    expect(
      find.descendant(of: find.byType(TableView), matching: find.text('分组说明')),
      findsOneWidget,
    );
    expect(t.takeException(), isNull);
  });

  testWidgets('Windows document stays below the caption and pans in both axes', (
    t,
  ) async {
    t.view.devicePixelRatio = 1.25;
    t.view.physicalSize = const Size(1600, 1000);
    addTearDown(t.view.reset);
    const name = '附件：获奖名单.docx';
    final scale = ValueNotifier(1.0);
    addTearDown(scale.dispose);
    final file = NoticeAttachment(
      name: name,
      url: Uri.https('example.invalid', '/file.docx'),
    );
    final source = NoticePreviewSource(
      pages: (_) async => (
        count: 5,
        pages: {for (var i = 1; i <= 5; i++) i: file.url},
      ),
      image: (_) async => base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
      ),
    );
    await t.pumpWidget(
      MaterialApp(
        theme: EcjtuTheme.dark.copyWith(platform: TargetPlatform.windows),
        scrollBehavior: const EcjtuScrollBehavior(),
        home: ValueListenableBuilder<double>(
          valueListenable: scale,
          builder: (_, value, child) =>
              EcjtuScaledSurface(scale: value, child: child!),
          child: EcjtuPaneSurface(
            child: Scaffold(
              body: Builder(
                builder: (context) => Center(
                  child: TextButton(
                    onPressed: () => showNoticeAttachmentPreview(
                      context,
                      file,
                      load: (_) => fail('unexpected original download'),
                      download: (_) => fail('unexpected save'),
                      source: source,
                    ),
                    child: const Text('预览'),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('预览'));
    await t.pumpAndSettle();
    final paper = find.byType(NoticeDocumentPages);
    final surface = find
        .descendant(of: find.byType(Dialog), matching: find.byType(Material))
        .first;
    for (final value in [1.0, .65, 1.4, 1.0]) {
      scale.value = value;
      await t.pumpAndSettle();
      final bounds = t.getRect(surface);
      expect(bounds.top, greaterThan(EcjtuDesktopMetrics.titleBarHeight));
      expect(bounds.bottom, lessThan(800));
      expect(t.getRect(find.text(name)).top, greaterThan(bounds.top));
    }
    await t.tap(find.byTooltip('放大'));
    await t.pumpAndSettle();
    expect(find.text('125%'), findsOneWidget);
    final raster = find.descendant(of: paper, matching: find.byType(RawImage));
    for (var i = 0; i < 100 && raster.evaluate().isEmpty; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await t.pump();
    }
    expect(raster, findsWidgets);
    final view = t.widget<NoticeDocumentPages>(paper);
    Offset offset() => Offset(view.horizontal.offset, view.vertical.offset);
    final before = offset();
    expect(before.dx, closeTo(view.horizontal.position.maxScrollExtent / 2, .1));
    final titlePosition = t.getTopLeft(find.text(name));
    final controlsPosition = t.getTopLeft(find.byTooltip('下一页'));
    final mouse = await t.startGesture(
      t.getCenter(paper) + const Offset(100, 90),
      kind: PointerDeviceKind.mouse,
    );
    await mouse.moveBy(const Offset(-8, -10));
    await mouse.moveBy(const Offset(-24, -45));
    await t.pump();
    expect(offset().dx, closeTo(before.dx + 32, 0.1));
    expect(offset().dy, closeTo(before.dy + 55, 0.1));
    expect(t.getTopLeft(find.text(name)), titlePosition);
    expect(t.getTopLeft(find.byTooltip('下一页')), controlsPosition);
    await mouse.moveBy(const Offset(300, 260));
    await t.pump();
    expect(offset(), Offset.zero);
    await mouse.up();
    await mouse.moveTo(t.getCenter(paper));
    await t.pumpAndSettle();
    expect(offset(), Offset.zero);
    await mouse.removePointer();
    await t.tap(find.byTooltip('还原缩放'));
    await t.pumpAndSettle();
    expect(find.text('100%'), findsOneWidget);
    final verticalDrag = await t.startGesture(
      t.getCenter(paper),
      kind: PointerDeviceKind.mouse,
    );
    await verticalDrag.moveBy(const Offset(-80, -100));
    await verticalDrag.up();
    await verticalDrag.removePointer();
    await t.pumpAndSettle();
    expect(offset(), const Offset(0, 100));
    await t.tap(find.byTooltip('下一页'));
    await t.pumpAndSettle();
    expect(find.text('2 / 5'), findsOneWidget);
    await t.tap(find.bySemanticsLabel('关闭').hitTestable().first);
    await t.pumpAndSettle();
    expect(paper, findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('office pages are lazy and download uses the original document', (
    t,
  ) async {
    final file = NoticeAttachment(
      name: '公示.docx',
      url: Uri.https('example.invalid', '/file.docx'),
    );
    final calls = <int>[];
    int saves = 0, reads = 0;
    final source = NoticePreviewSource(
      pages: (start) async {
        calls.add(start);
        return (
          count: 31,
          pages: {
            for (int i = start; i < start + 20 && i <= 31; i++)
              i: Uri.https('example.invalid', '/$i.png'),
          },
        );
      },
      image: (uri) async {
        reads++;
        throw const FormatException();
      },
    );
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (ctx) => TextButton(
              onPressed: () => showNoticeAttachmentPreview(
                ctx,
                file,
                load: (u) async => throw StateError('unneeded'),
                source: source,
                download: (_) async => throw StateError('page image'),
                downloadOriginal: () async {
                  saves++;
                },
              ),
              child: const Text('预览'),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('预览'));
    await t.pumpAndSettle();
    expect(calls, [1]);
    expect(reads, inInclusiveRange(1, 4));
    expect(find.text('1 / 31'), findsOneWidget);
    await t.tap(find.byTooltip('下一页'));
    await t.pumpAndSettle();
    expect(find.text('2 / 31'), findsOneWidget);
    await t.tap(find.byTooltip('放大'));
    await t.pumpAndSettle();
    expect(find.text('125%'), findsOneWidget);
    expect(find.text('2 / 31'), findsOneWidget);
    final state = t.state<NoticeDocumentPagesState>(
      find.byType(NoticeDocumentPages),
    );
    state.go(23);
    await t.pumpAndSettle();
    expect(calls, [1, 21]);
    expect(find.text('23 / 31'), findsOneWidget);
    await t.tap(find.bySemanticsLabel('下载').hitTestable().first);
    await t.pumpAndSettle();
    expect(saves, 1);
    expect(t.takeException(), isNull);
  });

  testWidgets(
    'XLSX preview preserves cell addresses, merges, cached values and sheet order',
    (t) async {
      final sheets = parseNoticeSheets((_workbook(), 'xlsx'));
      expect(sheets.map((s) => s.name), ['立项名单', '说明']);
      expect(sheets.first.cells[(2, 0)], '2025-01-01');
      expect(sheets.first.cells[(2, 2)], '25.00%');
      expect(sheets.first.cells[(2, 1)], isNull);
      expect(sheets.first.spans[(0, 2)]?.width, 3);
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(body: NoticeSpreadsheet(sheets: sheets)),
        ),
      );
      await t.pumpAndSettle();
      expect(find.byType(TableView), findsOneWidget);
      expect(find.text('项目名称'), findsOneWidget);
      expect(
        t.getCenter(find.text('25.00%')).dx,
        greaterThan(t.getCenter(find.text('2025-01-01')).dx),
      );
      await t.tap(find.text('说明'));
      await t.pumpAndSettle();
      expect(find.text('分组说明'), findsOneWidget);
      expect(find.text('项目名称'), findsNothing);
      expect(t.takeException(), isNull);
    },
  );
  test('CSV preserves leading zeros, embedded commas and line breaks', () {
    final bytes = utf8.encode('序号,地点,备注\r\n001,"一楼,东侧","第一行\n第二行"');
    final table = parseNoticeSheets((bytes, 'csv')).single;
    expect(table.cells[(1, 0)], '001');
    expect(table.cells[(1, 1)], '一楼,东侧');
    expect(table.cells[(1, 2)], '第一行\n第二行');
  });

  test('attachment type comes from the name or the file path', () {
    for (final ext in ['PDF', 'DOCX', 'pptx', 'xlsx', 'png', 'CSV']) {
      expect(
        canPreviewAttachment(
          NoticeAttachment(
            name: '附件',
            url: Uri.https('example.org', '/file.$ext'),
          ),
        ),
        isTrue,
      );
    }
    expect(
      canPreviewAttachment(
        NoticeAttachment(
          name: '资料.zip',
          url: Uri.https('example.org', '/fetch', {'title': 'a.pdf'}),
        ),
      ),
      isFalse,
    );
    for (final response in ['<html>login</html>', ' ', '\x00']) {
      expect(
        () => readNoticeAttachmentText((
          Uint8List.fromList(utf8.encode(response)),
          'txt',
        )),
        throwsFormatException,
      );
    }
  });

  testWidgets(
    'preview retries an unavailable attachment and downloads the displayed bytes once',
    (t) async {
      final notice = DemoAccounts.noticeDetail(1, 'demo-1-0');
      final file = notice.attachments.single;
      final bytes = await DemoAccounts.noticeAsset(file.url);
      int reads = 0;
      Uint8List? saved;
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showNoticeAttachmentPreview(
                  context,
                  file,
                  load: (url) async {
                    expect(url, file.url);
                    if (++reads == 1) throw StateError('offline');
                    return bytes;
                  },
                  download: (data) async {
                    saved = data;
                  },
                ),
                child: const Text('预览'),
              ),
            ),
          ),
        ),
      );
      expect(reads, 0);
      await t.tap(find.text('预览'));
      await t.pumpAndSettle();
      expect(find.text('下载'), findsNothing);
      await t.tap(find.text('重试'));
      await t.pumpAndSettle();
      expect(find.byType(NoticeSpreadsheet), findsOneWidget);
      await t.tap(find.bySemanticsLabel('下载').hitTestable().first);
      await t.pumpAndSettle();
      expect(saved, same(bytes));
      expect(reads, 2);
      expect(find.text('关闭'), findsNothing);
    },
  );
}

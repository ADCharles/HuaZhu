import 'dart:ui' as ui;
import 'dart:io';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:huazhu/theme/ecjtu_glass.dart';
import 'package:huazhu/data/app_models.dart';
import 'package:huazhu/features/settings/settings_models.dart';
import 'package:huazhu/features/workbench/notices_calendar_models.dart';
import 'package:huazhu/features/workbench/notices_calendar_page.dart';
import 'package:huazhu/theme/ecjtu_desktop_theme.dart';
import 'package:huazhu/theme/ecjtu_theme.dart';
import 'package:huazhu/widgets/ecjtu_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUpAll(() async {
    await (FontLoader('SourceHanSansCN')
          ..addFont(rootBundle.load('assets/fonts/SourceHanSansCN-Regular.otf'))
          ..addFont(rootBundle.load('assets/fonts/SourceHanSansCN-Bold.otf')))
        .load();
  });
  for (final width in [380.0, 600.0, 1100.0]) {
    for (final brightness in Brightness.values) {
      testWidgets(
        'notice list and attachment layout $width $brightness',
        (tester) async {
          tester.view.physicalSize = const Size(1400, 1200);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          const title = '关于学生参保材料提交的通知';
          const issuer = '党委学工部（学生工作处、资助中心）';
          final attachment = NoticeAttachment(
            name: '学院批量大学生参保名单汇总表.xlsx',
            url: Uri.parse('https://school.invalid/attachment.xlsx'),
          );
          final capture = GlobalKey();
          Future<void> save(String name) async {
            await tester.runAsync(() async {
              final boundary =
                  capture.currentContext!.findRenderObject()
                      as RenderRepaintBoundary;
              final image = await boundary.toImage(pixelRatio: 1);
              final bytes = await image.toByteData(
                format: ui.ImageByteFormat.png,
              );
              final file = File(
                'build/desktop-current-repairs/$name-${brightness.name}-${width.toInt()}.png',
              );
              await file.parent.create(recursive: true);
              await file.writeAsBytes(bytes!.buffer.asUint8List());
              image.dispose();
            });
          }

          await tester.pumpWidget(
            MaterialApp(
              theme: EcjtuDesktopTheme.apply(
                (brightness == Brightness.light
                        ? EcjtuTheme.light
                        : EcjtuTheme.dark)
                    .copyWith(platform: TargetPlatform.windows),
              ),
              home: Scaffold(
                body: RepaintBoundary(
                  key: capture,
                  child: Builder(
                    builder: (context) => DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: EcjtuGlass.of(context).contentGradient,
                      ),
                      child: Align(
                        alignment: Alignment.topLeft,
                        child: SizedBox(
                          width: width,
                          child: EcjtuPageColumn(
                            child: NoticesCalendarPage(
                              visible: true,
                              authMode: AuthMode.mobile,
                              pageMode: NoticePageMode.pages,
                              offline: false,
                              loadNotices:
                                  ({
                                    bool force = false,
                                    int page = 1,
                                    bool offline = false,
                                    String keyword = '',
                                    String category = '',
                                  }) async => const NoticePage(
                                    source: NoticeSource.mobile,
                                    items: [
                                      NoticeItem(
                                        id: 'notice',
                                        title: title,
                                        source: NoticeSource.mobile,
                                        issuer: issuer,
                                        timestamp: 1791903600,
                                      ),
                                    ],
                                  ),
                              loadNoticeDetail: (id) async => NoticeDetail(
                                id: id,
                                source: NoticeSource.mobile,
                                title: title,
                                content: '<p>请提交参保材料。</p>',
                                attachments: [attachment],
                              ),
                              loadNoticeAsset: (_) async => Uint8List(0),
                              loadSchoolCalendars:
                                  ({
                                    bool force = false,
                                    String year = '',
                                  }) async => throw StateError('unexpected'),
                              loadSchoolCalendarFile: (_) async =>
                                  throw StateError('unexpected'),
                              onBack: () {},
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          final heading = tester.widget<Text>(find.text(title));
          expect(heading.style!.fontSize, 16);
          expect(tester.widget<Text>(find.text(issuer)).style!.fontSize, 14);
          await save('notices');
          await tester.tap(find.text(title));
          await tester.pumpAndSettle();
          final filename = find.text(attachment.name);
          final button = find.widgetWithText(OutlinedButton, '下载');
          expect(filename, findsOneWidget);
          expect(button, findsOneWidget);
          final row = find.ancestor(
            of: filename,
            matching: find.byWidgetPredicate(
              (w) => w.runtimeType.toString() == '_AttachmentRow',
            ),
          );
          final container = tester.widget<Container>(
            find.descendant(of: row, matching: find.byType(Container)).first,
          );
          final border =
              (container.decoration as BoxDecoration).border as Border;
          expect(border.top.width, 1);
          expect(border.left, BorderSide.none);
          final textRect = tester.getRect(filename);
          final buttonRect = tester.getRect(button);
          final preview = tester.getRect(
            find.widgetWithText(OutlinedButton, '预览'),
          );
          expect(preview.center.dy, closeTo(buttonRect.center.dy, .01));
          expect(preview.right, lessThan(buttonRect.left));
          if (tester.getSize(row).width - 20 < 480) {
            expect(textRect.bottom, lessThan(preview.top));
            expect(textRect.right, closeTo(buttonRect.right, .01));
          } else {
            expect(textRect.center.dy, closeTo(buttonRect.center.dy, .01));
            expect(textRect.right, lessThan(preview.left));
          }
          await save('notice-attachment');
          expect(tester.takeException(), isNull);
        },
        variant: TargetPlatformVariant.only(TargetPlatform.windows),
      );
    }
  }
}

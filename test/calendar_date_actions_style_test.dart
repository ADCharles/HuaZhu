import 'dart:io';
import 'dart:async';
import 'dart:ui' as ui;

import 'package:huazhu/features/calendar/calendar_page.dart';
import 'package:huazhu/features/calendar/calendar_models.dart';
import 'package:huazhu/theme/ecjtu_theme.dart';
import 'package:huazhu/theme/ecjtu_desktop_theme.dart';
import 'package:huazhu/features/settings/settings_models.dart';
import 'package:huazhu/theme/ecjtu_glass.dart';
import 'package:huazhu/widgets/ecjtu_desktop_shell.dart';
import 'package:huazhu/widgets/ecjtu_desktop_navigation_scope.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('mobile 5-6 stays fixed when longer periods arrive', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Rect? original;
    for (final other in [3, 9, 11, 3]) {
      await tester.pumpWidget(MaterialApp(
        theme: EcjtuTheme.light.copyWith(platform: TargetPlatform.android),
        home: Scaffold(body: CalendarPage(
          viewedDate: DateTime(2026, 10, 13),
          onDateChanged: (_) {},
          result: CalendarReadResult(date: '2026-10-13', courses: [
            const CalendarCourse(courseName: '固定', sectionStart: 5, sectionEnd: 6, weekday: 2),
            CalendarCourse(courseName: '其他', sectionStart: other, sectionEnd: other + 1, weekday: 2),
          ]),
        )),
      ));
      await tester.pumpAndSettle();
      final box = tester.getRect(find.byKey(const ValueKey('calendar-period-5-固定')));
      original ??= box;
      expect(box.width, closeTo(56, .001));
      expect(box.left, closeTo(original.left, .001));
      expect(tester.takeException(), isNull);
    }
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('startup calendar stays pending until a read actually fails', (
    tester,
  ) async {
    Future<void> show({
      CalendarReadResult? result,
      bool authenticating = false,
    }) => tester.pumpWidget(
      MaterialApp(
        theme: EcjtuTheme.light,
        home: Scaffold(
          body: CalendarPage(
            viewedDate: DateTime(2026, 12, 6),
            onDateChanged: (_) {},
            result: result,
            authenticating: authenticating,
          ),
        ),
      ),
    );
    await show();
    expect(find.text('正在读取教务日历…'), findsWidgets);
    expect(find.text('日历暂时无法读取'), findsNothing);
    const failed = CalendarReadResult(
      date: '2026-12-06',
      weekday: 7,
      error: '读取失败',
    );
    await show(result: failed, authenticating: true);
    expect(find.text('日历暂时无法读取'), findsNothing);
    await show(result: failed);
    expect(find.text('日历暂时无法读取'), findsOneWidget);
  });

  for (final width in [390.0, 1200.0]) {
    testWidgets(
      'failed year directory does not open a current-year-only picker $width',
      (tester) async {
        tester.view.physicalSize = Size(width, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        var attempts = 0;
        await tester.pumpWidget(
          MaterialApp(
            theme: EcjtuTheme.light,
            home: Scaffold(
              body: CalendarPage(
                viewedDate: DateTime(2026, 10, 15),
                availableYears: const [2026],
                onDateChanged: (_) {},
                onLoadYears: () async {
                  attempts++;
                  if (attempts == 1)
                    throw const FormatException('未能读取学期目录，请重试');
                  return [2024, 2025, 2026, 2027];
                },
              ),
            ),
          ),
        );
        await tester.tap(find.text('选择日期'));
        await tester.pumpAndSettle();
        expect(find.text('确定'), findsNothing);
        await tester.tap(find.text('选择日期'));
        await tester.pumpAndSettle();
        expect(find.text('确定'), findsOneWidget);
        expect(attempts, 2);
        expect(tester.takeException(), isNull);
      },
    );
  }
  for (final platform in [
    TargetPlatform.windows,
    TargetPlatform.android,
    TargetPlatform.iOS,
  ]) {
    testWidgets('daily note copy and text stay centered on $platform', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(600, 900);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          theme: EcjtuTheme.light.copyWith(platform: platform),
          home: Scaffold(
            body: CalendarPage(
              viewedDate: DateTime(2026, 10, 15),
              onDateChanged: (_) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('给今天留点什么吧'), findsOneWidget);
      expect(
        tester.widget<Text>(find.text('今日笺')).style!.fontFamily,
        platform == TargetPlatform.iOS ? null : 'SourceHanSansCN',
      );
      final note = find.byKey(const ValueKey('calendar-note-surface'));
      final field = find.descendant(
        of: note,
        matching: find.bySubtype<TextField>(),
      );
      expect(
        tester.widget<TextField>(field).style!.fontFamily,
        platform == TargetPlatform.windows ? 'KaiTi' : 'LXGWWenKai',
      );
      expect(
        tester.widget<TextField>(field).decoration!.hintStyle!.fontFamily,
        platform == TargetPlatform.windows ? 'KaiTi' : 'LXGWWenKai',
      );
      expect(
        tester.widget<TextField>(field).textAlignVertical,
        TextAlignVertical.center,
      );
      final editable = find.descendant(
        of: note,
        matching: find.byType(EditableText),
      );
      expect(
        tester.getRect(editable).center.dy,
        closeTo(tester.getRect(find.text('今日笺')).center.dy, 1),
      );
      if (platform != TargetPlatform.windows)
        expect(tester.getSize(note).height, greaterThanOrEqualTo(48));
      await tester.enterText(field, '给今天的一句话');
      await tester.pump();
      expect(
        tester.getRect(editable).center.dy,
        closeTo(tester.getRect(find.text('今日笺')).center.dy, 1),
      );
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });
  }
  testWidgets('date catalog loading does not relabel or resize its anchor', (
    tester,
  ) async {
    final pending = Completer<List<int>>();
    await tester.pumpWidget(
      MaterialApp(
        theme: EcjtuTheme.light,
        home: Scaffold(
          body: CalendarPage(
            viewedDate: DateTime(2026, 10, 14),
            onDateChanged: (_) {},
            availableYears: const [2026],
            onLoadYears: () => pending.future,
          ),
        ),
      ),
    );
    final button = find.text('选择日期');
    final before = tester.getRect(button);
    await tester.tap(button);
    await tester.pump();
    expect(find.text('正在读取日期'), findsNothing);
    expect(tester.getRect(button), before);
    pending.complete([2025, 2026]);
    await tester.pumpAndSettle();
    expect(find.text('确定'), findsOneWidget);
    expect(tester.getRect(button), before);
    expect(tester.takeException(), isNull);
  });
  for (final dark in [false, true]) {
    for (final style in DesktopColorStyle.values) {
      testWidgets(
        'desktop date controls keep size during resize $dark $style',
        (tester) async {
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = const Size(1280, 800);
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          await tester.pumpWidget(
            MaterialApp(
              theme: EcjtuDesktopTheme.apply(
                (dark ? EcjtuTheme.dark : EcjtuTheme.light).copyWith(
                  platform: TargetPlatform.windows,
                ),
                style: style,
              ),
              home: Scaffold(
                body: EcjtuDesktopAdaptiveBody(
                  rail: const SizedBox(),
                  secondary: const EcjtuDesktopSecondaryPanel(
                    title: '日历',
                    children: [],
                  ),
                  preferContent: true,
                  detailOpen: true,
                  onBack: () {},
                  content: EcjtuDesktopNavigationScope(
                    secondaryVisible: true,
                    child: EcjtuDesktopContentPanel(
                      child: CalendarPage(
                        viewedDate: DateTime(2026, 10, 13),
                        onDateChanged: (_) {},
                        result: const CalendarReadResult(
                          date: '2026-10-13',
                          courses: [
                            CalendarCourse(
                              courseName: '单片机原理及应用',
                              sectionStart: 1,
                              sectionEnd: 2,
                              weekday: 2,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          final sizes = <String, Size>{};
          final textSizes = <String, Size>{};
          var controlsBelow = false;
          var shrinking = true;
          var dateSizeChanges = 0;
          double? lastDateSize;
          var previousWidth = double.infinity;
          for (final width in [
            1280.0,
            1050.0,
            1049.0,
            1000.0,
            850.0,
            762.0,
            761.0,
            760.0,
            700.0,
            500.0,
            390.0,
            761.0,
            1280.0,
          ]) {
            tester.view.physicalSize = Size(width, 800);
            await tester.pumpAndSettle();
            if (width > previousWidth) {
              shrinking = false;
            }
            previousWidth = width;
            final date = find.byKey(const ValueKey('calendar-date'));
            final weekday = find.byKey(const ValueKey('calendar-weekday'));
            final fontSize = tester.widget<Text>(date).style!.fontSize!;
            expect(fontSize, anyOf(22.0, 30.0));
            expect(tester.widget<Text>(weekday).style!.fontSize, fontSize);
            expect(
              tester.getRect(date).top,
              closeTo(tester.getRect(weekday).top, .01),
            );
            if (shrinking && lastDateSize != null && lastDateSize != fontSize) {
              dateSizeChanges++;
            }
            lastDateSize = fontSize;
            final below =
                tester.getRect(find.text('选择日期')).top >=
                tester.getRect(date).bottom;
            if (width == 1280) {
              expect(
                below,
                isFalse,
                reason: 'wide calendar must keep controls inline',
              );
            }
            if (shrinking && controlsBelow) {
              expect(
                below,
                isTrue,
                reason: 'controls returned to first row at $width',
              );
            }
            controlsBelow = below;
            for (final label in ['←  昨天', '选择日期', '明天  →']) {
              final text = find.text(label);
              final button = find
                  .ancestor(
                    of: text,
                    matching: find.byWidgetPredicate(
                      (w) => w is ButtonStyleButton,
                    ),
                  )
                  .first;
              final widget = tester.widget<ButtonStyleButton>(button);
              expect(
                widget.style!.textStyle!.resolve({})!.fontSize,
                label == '选择日期' ? 15 : 16,
              );
              final rect = tester.getRect(button);
              expect(rect.height, 30, reason: '$label at $width');
              expect(
                rect.size,
                sizes.putIfAbsent(label, () => rect.size),
                reason: '$label at $width',
              );
              final textSize = tester.getSize(text);
              expect(
                tester.getRect(text).center.dy,
                closeTo(rect.center.dy, 1),
                reason: '$label must be centered in its button at $width',
              );
              expect(
                textSize,
                textSizes.putIfAbsent(label, () => textSize),
                reason: '$label at $width',
              );
            }
            final card = tester.widget<Container>(
              find.byKey(const ValueKey('calendar-course-1-单片机原理及应用-')),
            );
            final decoration = card.decoration! as BoxDecoration;
            final glass = EcjtuGlass.of(
              tester.element(find.byType(CalendarPage)),
            );
            expect(decoration.color, Colors.transparent);
            expect(
              (decoration.border! as Border).top.color,
              glass.contentOutline,
            );
            final note = tester.widget<Container>(
              find.byKey(const ValueKey('calendar-note-surface')),
            );
            expect(
              ((note.decoration as BoxDecoration).border as Border).top.color,
              glass.contentOutline,
            );
            expect(tester.takeException(), isNull, reason: 'width=$width');
          }
          expect(dateSizeChanges, lessThanOrEqualTo(1));
        },
        variant: TargetPlatformVariant.only(TargetPlatform.windows),
      );
    }
  }
  test('academic context preserves the school term format with its week', () {
    const autumn = CalendarAcademicContext(term: '2026.1', teachingWeek: 7);
    expect(autumn.displayText, '2026.1 第7周');

    const spring = CalendarAcademicContext(term: '2026.2');
    expect(spring.displayText, '2026.2');
  });

  for (final dark in [false, true]) {
    testWidgets('desktop empty calendar has no opaque state plate dark=$dark', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          theme: EcjtuDesktopTheme.apply(
            (dark ? EcjtuTheme.dark : EcjtuTheme.light).copyWith(
              platform: TargetPlatform.windows,
            ),
          ),
          home: Scaffold(
            body: CalendarPage(
              viewedDate: DateTime(2026, 10, 17),
              result: const CalendarReadResult(date: '2026-10-17', courses: []),
              onDateChanged: (_) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<Container>(find.byKey(const ValueKey('calendar-state')))
            .color,
        Colors.transparent,
      );
      expect(find.text('今天好像没课哦'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
  setUpAll(() async {
    await (FontLoader(
      'LXGWWenKai',
    )..addFont(rootBundle.load('assets/fonts/LXGWWenKai-Regular.ttf'))).load();
    await (FontLoader(
          'SourceHanSansCN',
        )..addFont(rootBundle.load('assets/fonts/SourceHanSansCN-Regular.otf')))
        .load();
  });
  for (final dark in [false, true]) {
    for (final width in [390.0, 1200.0]) {
      testWidgets(
        'date jump actions preserve text style dark=$dark width=$width',
        (tester) async {
          tester.view.physicalSize = Size(width, 844);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final boundaryKey = GlobalKey();
          DateTime? changed;
          await tester.pumpWidget(
            MaterialApp(
              theme: (dark ? EcjtuTheme.dark : EcjtuTheme.light).copyWith(
                platform: width == 390
                    ? TargetPlatform.android
                    : TargetPlatform.windows,
              ),
              home: Scaffold(
                body: RepaintBoundary(
                  key: boundaryKey,
                  child: CalendarPage(
                    viewedDate: DateTime(2026, 10, 7),
                    availableYears: const [2025, 2026, 2027],
                    onDateChanged: (date) => changed = date,
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          final labels = ['←  昨天', '选择日期', '明天  →'];
          final buttons = [
            for (final label in [labels.first, labels.last])
              tester.widget<TextButton>(
                find
                    .ancestor(
                      of: find.text(label),
                      matching: find.byType(TextButton),
                    )
                    .first,
              ),
          ];
          for (final button in buttons) {
            final style = button.style!;
            expect(style.foregroundColor!.resolve({}), EcjtuColors.primary);
            final mobile = EcjtuMetrics.phoneLayout(
              tester.element(find.byType(CalendarPage)),
            );
            expect(style.minimumSize!.resolve({}), Size(0, mobile ? 28 : 30));
            expect(style.shape!.resolve({}), const RoundedRectangleBorder());
          }
          expect(tester.takeException(), isNull);
          await tester.runAsync(() async {
            final boundary =
                boundaryKey.currentContext!.findRenderObject()!
                    as RenderRepaintBoundary;
            final picture = await boundary.toImage();
            final bytes = await picture.toByteData(
              format: ui.ImageByteFormat.png,
            );
            final file = File(
              'build/ai-quality/calendar-date-actions-${dark ? 'dark' : 'light'}-${width.toInt()}.png',
            );
            await file.parent.create(recursive: true);
            await file.writeAsBytes(bytes!.buffer.asUint8List());
            picture.dispose();
          });
          await tester.tap(find.text(labels.first));
          await tester.pumpAndSettle();
          expect(changed, DateTime(2026, 10, 6));
          await tester.tap(find.text(labels.last));
          await tester.pumpAndSettle();
          expect(changed, DateTime(2026, 10, 8));
        },
      );
    }
  }
}

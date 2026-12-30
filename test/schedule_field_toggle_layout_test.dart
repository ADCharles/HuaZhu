import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:huazhu/features/arrangement/schedule_view.dart';
import 'package:huazhu/features/arrangement/arrangement_models.dart';
import 'package:huazhu/theme/ecjtu_theme.dart';
import 'package:huazhu/theme/ecjtu_desktop_theme.dart';

void main() {
  setUpAll(() async {
    await (FontLoader(
          'SourceHanSansCN',
        )..addFont(rootBundle.load('assets/fonts/SourceHanSansCN-Regular.otf')))
        .load();
  });
  for (final width in [900.0, 1100.0, 1500.0]) {
    for (final dark in [false, true]) {
      testWidgets(
        'complete timetable rows remain contiguous while display fields toggle $dark width=$width',
        (tester) async {
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = Size(width, 1200);
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          var hours = true, credit = true, small = true;
          late StateSetter update;
          final records = [
            for (final start in [1, 3, 5])
              ScheduleRecord(
                term: '2026.1',
                weekday: 1,
                sectionStart: start,
                sectionEnd: start + 1,
                courseName: '人工智能基础',
                teacher: '测试教师',
                classroom: '31-322',
                weeks: const [7],
                hours: 48,
                credit: 3,
                smallClassFull: '计算机科学与技术专业第一教学班第二实验分组',
                smallClassNumber: '16',
              ),
          ];
          await tester.pumpWidget(
            MaterialApp(
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: const TextScaler.linear(1.5)),
                child: child!,
              ),
              theme: EcjtuDesktopTheme.apply(
                dark ? EcjtuTheme.dark : EcjtuTheme.light,
              ),
              home: Scaffold(
                body: SingleChildScrollView(
                  child: StatefulBuilder(
                    builder: (context, setState) {
                      update = setState;
                      return ScheduleView(
                        records: records,
                        term: '2026.1',
                        week: 7,
                        day: 0,
                        showHours: hours,
                        showCredit: credit,
                        showSmallClass: small,
                        compactOverride: false,
                        onViewDetails: (_) {},
                      );
                    },
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          void contentFits() {
            for (final start in [1, 3, 5]) {
              final row = find.byKey(ValueKey('full-schedule-row-$start'));
              final bounds = tester.getRect(row);
              for (final text
                  in find
                      .descendant(of: row, matching: find.byType(Text))
                      .evaluate()) {
                final rect = tester.getRect(find.byWidget(text.widget));
                expect(
                  rect.top,
                  greaterThanOrEqualTo(bounds.top),
                  reason: '${(text.widget as Text).data} above row',
                );
                expect(
                  rect.bottom,
                  lessThanOrEqualTo(bounds.bottom),
                  reason: '${(text.widget as Text).data} below row',
                );
              }
            }
          }

          for (final text
              in find
                  .descendant(
                    of: find.byKey(const ValueKey('full-schedule-row-1')),
                    matching: find.byType(Text),
                  )
                  .evaluate()) {
            final label = text.widget as Text;
            if (label.data?.contains('学时') == true ||
                label.data?.contains('学分') == true) {
              final rect = tester.getRect(find.byWidget(label));
              final courseRect = tester.getRect(find.text('人工智能基础').first);
              expect(rect.center.dx, closeTo(courseRect.center.dx, .1));
              expect(label.textAlign, TextAlign.center);
              expect(
                find.ancestor(
                  of: find.byWidget(label),
                  matching: find.byType(FadeTransition),
                ),
                findsNothing,
              );
            }
          }
          contentFits();
          double height() => tester
              .getSize(find.byKey(const ValueKey('full-schedule-row-1')))
              .height;
          final expandedHeight = height();
          void contiguous() {
            for (var start = 1; start < 11; start += 2) {
              final first = tester.getRect(
                find.byKey(ValueKey('full-schedule-row-$start')),
              );
              final next = tester.getRect(
                find.byKey(ValueKey('full-schedule-row-${start + 2}')),
              );
              expect(next.top, closeTo(first.bottom, .01));
            }
            expect(tester.takeException(), isNull);
          }

          for (final toggles in [
            (true, true, false),
            (false, true, false),
            (false, false, false),
            (true, true, true),
          ]) {
            final before = height();
            update(() {
              hours = toggles.$1;
              credit = toggles.$2;
              small = toggles.$3;
            });
            await tester.pump();
            contiguous();
            expect(height(), closeTo(before, .01));
            await tester.pump(const Duration(milliseconds: 80));
            // Centered content follows the animated cell height.
            // It no longer keeps the previous top-aligned text baseline.
            contiguous();
            final intermediate = height();
            await tester.pumpAndSettle();
            contiguous();
            contentFits();
            if ((height() - before).abs() > .1) {
              expect(
                intermediate,
                inExclusiveRange(
                  height() < before ? height() : before,
                  height() > before ? height() : before,
                ),
              );
            }
            if (!small) expect(height(), lessThan(expandedHeight));
          }
        },
        variant: TargetPlatformVariant.only(TargetPlatform.windows),
      );
    }
  }
}

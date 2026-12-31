import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:huazhu/features/workbench/smart_work_widgets.dart';
import 'package:huazhu/theme/ecjtu_theme.dart';

void main() {
  const labels = ['快速评教', '快速辅导员评价', '快速学生互评'];
  for (final width in [320.0, 349.0]) {
    testWidgets(
      'workbench icons align and no single character wraps at $width',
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
        final tops = labels.map((label) => t.getTopLeft(find.text(label)).dy);
        expect(tops.toSet(), hasLength(1));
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
}

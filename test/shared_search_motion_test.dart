import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:huazhu/theme/ecjtu_theme.dart';
import 'package:huazhu/widgets/ecjtu_mobile_shell.dart';
import 'package:huazhu/widgets/ecjtu_search_reveal.dart';
import 'package:huazhu/widgets/mobile_account_drawer.dart'
    show showMobileCatalog;
import 'package:huazhu/widgets/mobile_glass_search.dart';
import 'package:huazhu/widgets/mobile_sheet_header.dart';
import 'package:liquid_glass_widgets/kyant_backdrop.dart' show BackdropSampling;
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' show GlassSearchBar;

Future<void> _mount(
  WidgetTester tester, {
  bool sheet = false,
  bool reduced = false,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(390, 844);
  addTearDown(tester.view.reset);
  final focus = FocusNode();
  final controller = TextEditingController();
  addTearDown(focus.dispose);
  addTearDown(controller.dispose);
  var active = false;

  await tester.pumpWidget(
    MaterialApp(
      theme: EcjtuTheme.light.copyWith(platform: TargetPlatform.android),
      home: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
          child: Scaffold(
            body: StatefulBuilder(
              builder: (context, update) {
                void toggle() => update(() {
                  active = !active;
                  if (!active) focus.unfocus();
                });

                final field = MobileGlassSearch(
                  controller: controller,
                  focusNode: focus,
                  autofocus: sheet,
                  placeholder: '搜索',
                );
                return Column(
                  children: [
                    if (sheet)
                      MobileSheetHeader(
                        title: '设置',
                        close: true,
                        onBack: () {},
                        editor: field,
                        editorActive: active,
                        trailing: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: toggle,
                          child: Center(
                            child: EcjtuSearchSymbol(active: active, size: 22),
                          ),
                        ),
                      )
                    else
                      EcjtuSearchLayout(
                        visible: active,
                        focusNode: focus,
                        heading: EcjtuSearchAction(
                          active: active,
                          label: '搜索',
                          onPressed: toggle,
                        ),
                        field: field,
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  final android = TargetPlatformVariant.only(TargetPlatform.android);
  final symbol = find.byType(EcjtuSearchSymbol);
  final icon = find.descendant(of: symbol, matching: find.byType(Icon));
  final field = find.byType(MobileGlassSearch);
  final editor = find.byType(EditableText);

  testWidgets(
    'search uses a single crisp moving glyph and focuses on first tap',
    (tester) async {
      await _mount(tester);
      final anchor = tester.getCenter(symbol);
      final input = tester.element(editor);
      final bar = find.byType(GlassSearchBar);
      final surface = tester.widget<GlassSearchBar>(bar);
      final rect = tester.getRect(field);
      final reveal = find.byType(EcjtuSearchReveal);
      expect(tester.getSize(reveal).height, 0);
      expect(tester.widget<Icon>(icon).icon, CupertinoIcons.search);
      expect(tester.testTextInput.isVisible, isFalse);

      void checkFrame() {
        expect(icon, findsOneWidget);
        expect((tester.getCenter(icon) - anchor).distance, lessThan(.001));
        expect(
          find.descendant(of: symbol, matching: find.byType(ImageFiltered)),
          findsNothing,
        );
        expect(tester.element(editor), same(input));
        expect(tester.widget<GlassSearchBar>(bar), same(surface));
        expect(tester.getRect(field), rect);
      }

      await tester.tap(symbol);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 70));
      checkFrame();
      expect(tester.testTextInput.isVisible, isTrue);
      expect(tester.getSize(reveal).height, inExclusiveRange(0, 56));
      final box = tester.renderObject<RenderBox>(icon);
      final width =
          (box.localToGlobal(box.size.topRight(Offset.zero)) -
                  box.localToGlobal(Offset.zero))
              .distance;
      expect(width, lessThan(box.size.width));
      tester.testTextInput.enterText('光');
      tester.view.viewInsets = const FakeViewPadding(bottom: 310);
      await tester.pump(const Duration(milliseconds: 50));
      checkFrame();
      expect(tester.widget<EditableText>(editor).controller.text, '光');
      expect(tester.widget<Icon>(icon).icon, CupertinoIcons.xmark);

      for (final ms in [35, 42, 27]) {
        await tester.tap(symbol);
        await tester.pump();
        checkFrame();
        await tester.pump(Duration(milliseconds: ms));
        checkFrame();
      }
      await tester.pumpAndSettle();
      expect(tester.widget<Icon>(icon).icon, CupertinoIcons.search);
      expect(tester.testTextInput.isVisible, isFalse);
      expect(tester.getSize(reveal).height, 0);
      expect(tester.takeException(), isNull);
    },
    variant: android,
  );

  testWidgets(
    'mobile search pauses sampling in motion without rebuilding its autofocus field',
    (tester) async {
      final visible = ValueNotifier(false);
      addTearDown(visible.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                ValueListenableBuilder<bool>(
                  valueListenable: visible,
                  child: const MobileGlassSearch(placeholder: '搜索', autofocus: true),
                  builder: (_, open, child) =>
                      EcjtuSearchReveal(visible: open, child: child!),
                ),
              ],
            ),
          ),
        ),
      );
      final bar = find.byType(GlassSearchBar);
      final surface = tester.widget<GlassSearchBar>(bar);
      void checkSampling(bool paused) {
        final scope = tester.element(field)
            .getInheritedWidgetOfExactType<BackdropSampling>();
        expect(scope?.paused, paused);
        expect(tester.widget<GlassSearchBar>(bar), same(surface));
      }

      checkSampling(true);
      visible.value = true;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 55));
      checkSampling(true);
      expect(tester.testTextInput.isVisible, isTrue);
      await tester.pumpAndSettle();
      checkSampling(false);
      visible.value = false;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 45));
      checkSampling(true);
      await tester.pumpAndSettle();
      checkSampling(true);
      expect(tester.testTextInput.isVisible, isFalse);
      expect(tester.takeException(), isNull);
    },
    variant: android,
  );

  testWidgets(
    'reduced motion skips the Android keyboard delay in both directions',
    (tester) async {
      final visible = ValueNotifier(false);
      final focus = FocusNode();
      addTearDown(visible.dispose);
      addTearDown(focus.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MediaQuery(
              data: const MediaQueryData(
                size: Size(800, 600),
                disableAnimations: true,
              ),
              child: Column(
                children: [
                  ValueListenableBuilder<bool>(
                    valueListenable: visible,
                    child: MobileGlassSearch(placeholder: '搜索', focusNode: focus),
                    builder: (_, open, child) => EcjtuSearchReveal(
                      visible: open,
                      focusNode: focus,
                      deferAndroidKeyboard: true,
                      child: child!,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      final row = find.byType(EcjtuSearchReveal);
      for (final open in [true, false]) {
        visible.value = open;
        await tester.pump();
        await tester.pump();
        expect(tester.getSize(row).height, open ? 44 : 0);
        expect(focus.hasFocus, open);
        expect(tester.testTextInput.isVisible, open);
      }
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
    variant: android,
  );

  testWidgets(
    'first keyboard inset reveals the full editor before expansion completes',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);
      final focus = FocusNode();
      final scroll = ScrollController();
      addTearDown(focus.dispose);
      addTearDown(scroll.dispose);
      const target = ValueKey('editor');
      var active = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (_, update) => SingleChildScrollView(
                controller: scroll,
                child: Column(
                  children: [
                    const SizedBox(height: 600),
                    TextButton(
                      onPressed: () => update(() => active = true),
                      child: const Text('搜索'),
                    ),
                    EcjtuSearchReveal(
                      visible: active,
                      focusNode: focus,
                      child: Focus(
                        focusNode: focus,
                        child: const SizedBox(
                          key: target,
                          width: 200,
                          height: 56,
                        ),
                      ),
                    ),
                    const SizedBox(height: 600),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('搜索'));
      await tester.pump();
      await tester.pump();
      expect(focus.hasFocus, isTrue);
      tester.view.viewInsets = const FakeViewPadding(bottom: 310);
      await tester.pump(const Duration(milliseconds: 20));
      await tester.pump();
      expect(
        tester.getSize(find.byType(EcjtuSearchReveal)).height,
        lessThan(56),
      );
      expect(
        tester.getBottomLeft(find.byKey(target)).dy,
        closeTo(844 - 310, 1),
      );
      final offset = scroll.offset;
      await tester.pumpAndSettle();
      expect(scroll.offset, closeTo(offset, .01));
    },
    variant: android,
  );

  for (final grouped in [false, true]) {
    testWidgets(
      'workbench toolbar opens one focused search sheet, grouped=$grouped',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(390, 844);
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          MaterialApp(
            theme: EcjtuTheme.light.copyWith(platform: TargetPlatform.android),
            home: Scaffold(
              body: Builder(
                builder: (context) => EcjtuMobileHeader(
                  onMenu: () {},
                  pageTitle: '工作台',
                  onAi: grouped ? () {} : null,
                  onSearch: () => showMobileCatalog(
                    context,
                    available: const {},
                    catalog: null,
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final anchor = tester.getCenter(symbol);
        expect(tester.widget<Icon>(icon).icon, CupertinoIcons.search);
        if (grouped) expect(find.bySemanticsLabel('搜索工作台'), findsOneWidget);
        await tester.tap(symbol);
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('catalog-search')), findsOneWidget);
        expect(tester.widget<EditableText>(editor).focusNode.hasFocus, isTrue);
        expect(tester.testTextInput.isVisible, isTrue);
        Navigator.of(tester.element(field)).pop();
        await tester.pumpAndSettle();
        expect(field, findsNothing);
        expect(tester.getCenter(symbol), anchor);
        expect(tester.takeException(), isNull);
      },
      variant: android,
    );
  }

  for (final reduced in [false, true]) {
    testWidgets(
      'sheet reuses the closing editor and releases it at rest, reduced=$reduced',
      (tester) async {
        await _mount(tester, sheet: true, reduced: reduced);
        final header = find.byType(MobileSheetHeader);
        final base = tester.getSize(header).height;
        final anchor = tester.getCenter(symbol);
        expect(field, findsNothing);
        await tester.tap(symbol);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 60));
        final input = tester.element(editor);
        final rect = tester.getRect(field);
        final progress = reduced ? 1 : MobileSheetHeader.searchCurve.transform(60 / 250);
        final openHeight = tester.getSize(header).height;
        expect(openHeight, closeTo(base + 56 * progress, .01));
        expect(rect.height, 44);
        expect(tester.testTextInput.isVisible, isTrue);
        await tester.tap(symbol);
        await tester.pump();
        if (reduced) {
          expect(field, findsNothing);
          expect(tester.getSize(header).height, base);
        } else {
          expect(tester.getSize(header).height, closeTo(openHeight, .01));
        }
        await tester.pump(const Duration(milliseconds: 40));
        final closingHeight = tester.getSize(header).height;
        expect(tester.testTextInput.isVisible, isFalse);
        await tester.tap(symbol);
        await tester.pump();
        expect(editor, findsOneWidget);
        if (!reduced) {
          expect(tester.element(editor), same(input));
          expect(tester.getSize(header).height, closeTo(closingHeight, .01));
        }
        await tester.pump(const Duration(milliseconds: 20));
        expect(tester.testTextInput.isVisible, isTrue);
        expect(tester.getRect(field), rect);
        await tester.pumpAndSettle();
        expect(tester.getSize(header).height, base + 56);
        expect(tester.getCenter(symbol), anchor);
        expect(tester.widget<Icon>(icon).icon, CupertinoIcons.xmark);
        await tester.tap(symbol);
        await tester.pumpAndSettle();
        expect(field, findsNothing);
        expect(tester.getSize(header).height, base);
        expect(tester.takeException(), isNull);
      },
      variant: android,
    );
  }
}

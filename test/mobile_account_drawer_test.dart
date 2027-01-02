import 'dart:async';
import 'package:huazhu/widgets/ecjtu_ink_center.dart';
import 'package:huazhu/widgets/ecjtu_icon.dart';
import 'package:huazhu/widgets/personal_space.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/cupertino.dart' show CupertinoButton, CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:huazhu/widgets/mobile_account_drawer.dart';
import 'package:huazhu/data/app_models.dart';

void main() {
  SharedPreferences.setMockInitialValues({});
  test(
    'authoritative updates prune only their source and preserve order and other accounts',
    () async {
      final space = PersonalSpace('sync-a');
      final other = PersonalSpace('sync-b');
      const gone = PersonalLink('mobile', '1', '旧入口');
      const same = PersonalLink('campus', '1', '同名编号');
      const changed = PersonalLink('mobile', '2', '旧名称');
      const renamed = PersonalLink('mobile', '2', '新名称');
      for (final item in [gone, same, changed]) {
        await space.visit(item);
        await space.update((s) => s.pin(item));
      }
      await other.visit(gone);
      await space.reconcile({'mobile'}, [renamed]);
      final fresh = PersonalSpace('sync-a');
      await fresh.update();
      expect(fresh.favorites.keys, [same.key, changed.key]);
      expect(fresh.pins, {same.key, changed.key});
      expect(fresh.recent.keys, [same.key, changed.key]);
      expect(fresh.recent[changed.key]?.title, renamed.title);
      await fresh.reconcile({'campus'}, []);
      expect(fresh.favorites.keys, [changed.key]);
      expect(fresh.recent.keys, [changed.key]);
      await other.update();
      expect(other.recent.keys, [gone.key]);
    },
  );
  testWidgets('query finds the last service beyond the first 48 results', (
    t,
  ) async {
    final links = List.generate(
      137,
      (i) => PersonalLink('smartWorkUrl', 'id-$i', '服务${i + 1}', group: '学工服务'),
    );
    PersonalLink? chosen;
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                chosen = await showMobileCatalog(
                  context,
                  available: const {},
                  catalog: Stream.value(links),
                );
              },
              child: const Text('lookup'),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('lookup'));
    await t.pumpAndSettle();
    final input = find.byType(EditableText);
    await t.tap(input);
    await t.pumpAndSettle();
    addTearDown(t.view.resetViewInsets);
    for (final height in [120.0, 230.0]) {
      t.view.viewInsets = FakeViewPadding(
        bottom: height * t.view.devicePixelRatio,
      );
      await t.pump(const Duration(milliseconds: 50));
      expect(t.widget<EditableText>(input).focusNode.hasFocus, isTrue);
      expect(t.getRect(input).bottom, lessThanOrEqualTo(600 - height));
    }
    await t.enterText(input, '137');
    await t.pumpAndSettle();
    expect(find.text('服务137'), findsOneWidget);
    await t.tap(find.text('服务137'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 100));
    expect(chosen, isNull);
    expect(find.text('服务137'), findsOneWidget);
    await t.pumpAndSettle();
    expect(find.text('服务137'), findsNothing);
    expect(chosen?.key, links.last.key);
  });

  testWidgets('cached catalog rows appear in the first sheet layout', (
    t,
  ) async {
    const link = PersonalLink('campus', 'id', '校园服务', group: '交大应用');
    final source = StreamController<List<PersonalLink>>.broadcast(sync: true);
    addTearDown(source.close);
    await t.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showMobileCatalog(
              context,
              available: const {},
              catalog: source.stream,
            ),
            child: const Text('lookup'),
          ),
        ),
      ),
    );
    await t.tap(find.text('lookup'));
    expect(source.hasListener, isTrue);
    source.add([link]);
    await t.pump();
    await t.pump(const Duration(milliseconds: 50));
    expect(find.text('校园服务'), findsOneWidget);
    await t.pumpAndSettle();
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(source.hasListener, isFalse);
  });

  for (final scale in [0.65, 1.0, 1.45]) {
    testWidgets('catalog progress keeps rows in place at scale $scale', (
      t,
    ) async {
      t.view.physicalSize = const Size(360, 800);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final results = StreamController<List<PersonalLink>>.broadcast(
        sync: true,
      );
      addTearDown(() {
        if (!results.isClosed) unawaited(results.close());
      });
      const first = PersonalLink('academic', 'courses', '课程表');
      const second = PersonalLink('campus', 'portal', '校园服务', group: '交大应用');
      await t.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => showMobileCatalog(
                context,
                available: {first.key: first},
                catalog: results.stream,
              ),
              child: const Text('lookup'),
            ),
          ),
        ),
      );
      await t.tap(find.text('lookup'));
      results.add([second]);
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      await t.pump();
      expect(find.text('正在加载应用…'), findsOneWidget);
      List<Offset> positions() => [
        for (final label in ['教务', '课程表', '交大应用', '校园服务'])
          t.getTopLeft(find.text(label)),
      ];
      final before = positions();
      final list = find.ancestor(
        of: find.text('课程表'),
        matching: find.byType(ListView),
      );
      final original = t.widget(list);
      unawaited(results.close());
      await t.pump();
      await t.pump();
      expect(find.text('正在加载应用…'), findsNothing);
      expect(positions(), before);
      expect(t.widget(list), same(original));
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
    });
  }

  testWidgets(
    'workbench query follows live results and removes stale entries',
    (t) async {
      final results = StreamController<List<PersonalLink>>.broadcast(
        sync: true,
      );
      addTearDown(() {
        if (!results.isClosed) unawaited(results.close());
      });
      const app = PersonalLink('campus', 'id', '校园服务', group: '交大应用');
      const tool = PersonalLink('root', 'root', '增强插件');
      final history = PersonalSpace('catalog-test');
      await history.visit(app);
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showMobileCatalog(
                  context,
                  available: {tool.key: tool},
                  catalog: results.stream,
                  recent: history,
                ),
                child: const Text('lookup'),
              ),
            ),
          ),
        ),
      );
      await t.tap(find.text('lookup'));
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      expect(find.text('正在加载应用…'), findsOneWidget);
      expect(find.text('增强插件'), findsOneWidget);
      expect(find.text('校园服务'), findsNothing);
      expect(
        t.getCenter(find.byKey(const ValueKey('catalog-search'))).dy,
        greaterThan(t.getCenter(find.text('增强插件')).dy),
      );
      expect(
        t.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus,
        isTrue,
      );
      expect(t.testTextInput.isVisible, isTrue);
      results.add([app]);
      await t.pump();
      await t.pump();
      expect(find.text('校园服务'), findsOneWidget);
      t.testTextInput.enterText('校园');
      await t.pump();
      expect(find.text('正在加载应用…'), findsOneWidget);
      expect(find.text('没有找到匹配的应用'), findsNothing);
      results.add([]);
      unawaited(results.close());
      await t.pumpAndSettle();
      expect(find.text('校园服务'), findsNothing);
      expect(find.text('正在加载应用…'), findsNothing);
      await t.enterText(find.byType(EditableText), '校园');
      await t.pumpAndSettle();
      expect(find.text('没有找到匹配的应用'), findsOneWidget);
    },
  );
  testWidgets(
    'short drawer stays still and adding favorites is separate from opening them',
    (t) async {
      const link = PersonalLink('academic', 'scores', '成绩');
      await PersonalSpace(
        '3000',
      ).visit(const PersonalLink('academic', 'courses', '课程表'));
      var requests = 0;
      await PersonalSpace(
        '3000',
      ).update((s) => s.star(const PersonalLink('mobile', 'saved', '已存服务')));
      PersonalLink? opened;
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (_) => MobileAccountDrawer(
                    active: const AccountIdentity(
                      studentId: '3000',
                      studentName: '张同学',
                      authMode: AuthMode.mobile,
                    ),
                    accounts: const [],
                    multi: false,
                    academic: const [link],
                    loadCatalog: () {
                      requests++;
                      return Stream.value(const [
                        PersonalLink(
                          'campus',
                          'service',
                          '校园服务',
                          group: '交大应用',
                        ),
                      ]);
                    },
                    onSwitch: (_) {},
                    onSettings: () {},
                    onManage: () {},
                    onDiary: () {},
                    onOpen: (v) => opened = v,
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await t.tap(find.text('open'));
      await t.pumpAndSettle();
      final diary = find.text('我的日记');
      final start = t.getCenter(diary);
      final drag = await t.startGesture(const Offset(250, 400));
      await drag.moveBy(const Offset(0, -90));
      await t.pump();
      expect(t.getCenter(diary), start);
      await drag.up();
      await t.pumpAndSettle();
      expect(requests, 0);
      await t.tap(find.text('我的收藏'));
      await t.pumpAndSettle();
      expect(find.text('最近使用'), findsOneWidget);
      expect(find.text('课程表'), findsOneWidget);
      expect(find.text('成绩'), findsNothing);
      expect(requests, 0);
      expect(find.text('已存服务'), findsOneWidget);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.byType(MobileAccountDrawer), findsNothing);
      await t.tap(find.text('open'));
      await t.pumpAndSettle();
      expect(find.byIcon(CupertinoIcons.plus), findsOneWidget);
      expect(requests, 0);
      await t.tap(find.byIcon(CupertinoIcons.plus));
      await t.pumpAndSettle();
      expect(requests, 1);
      expect(find.text('交大应用'), findsOneWidget);
      expect(find.text('校园服务'), findsOneWidget);
      expect(t.getCenter(diary), start);
      await t.tap(find.text('成绩'));
      await t.pumpAndSettle();
      expect(opened, isNull);
      await t.tap(find.text('成绩'));
      await t.pumpAndSettle();
      expect(opened?.key, link.key);
      expect(find.byType(MobileAccountDrawer), findsOneWidget);
    },
  );
  testWidgets(
    'profile reserves short status bars and respects taller cutouts',
    (t) async {
      t.view.physicalSize = const Size(393, 852);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      for (final top in [24.0, 32.0, 59.0]) {
        await t.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(
                size: const Size(393, 852),
                padding: EdgeInsets.only(top: top),
              ),
              child: MobileAccountDrawer(
                active: const AccountIdentity(
                  studentId: '20260001',
                  studentName: '林晓舟',
                  className: '计算机2024-1',
                  enrollmentStatus: '正常|有学籍',
                  authMode: AuthMode.mobile,
                ),
                accounts: const [],
                onDiary: () {},
                multi: false,
                onSwitch: (_) {},
                onSettings: () {},
                onManage: () {},
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
        final course = t.getRect(find.text('计算机2024-1'));
        final status = t.getRect(find.text('正常|有学籍'));
        final avatar = t.getRect(find.byType(LocalStudentAvatar));
        final name = t.getRect(
          find.ancestor(
            of: find.text('林晓舟'),
            matching: find.byType(EcjtuInkCenter),
          ),
        );
        final id = t.getRect(find.text('20260001'));
        expect(name.center.dy, avatar.center.dy);
        expect(id.top, greaterThan(avatar.bottom));
        expect(id.left, avatar.left);
        expect(course.left, avatar.left);
        expect(status.top, course.top);
        expect(status.left - course.right, 12);
        final book = t.getRect(find.byIcon(CupertinoIcons.book));
        final star = t.getRect(find.byIcon(CupertinoIcons.star));
        expect(book.size, star.size);
        expect(book.center.dx, star.center.dx);
        expect(star.center.dy - book.center.dy, 56);
        expect(
          t.getTopLeft(find.byType(LocalStudentAvatar)).dy,
          (top < 32 ? 32 : top) + 22,
        );
      }
    },
  );
  for (final multi in [false, true]) {
    testWidgets('mobile drawer account selection multi=$multi', (t) async {
      t.view.physicalSize = const Size(320, 640);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      String? selected;
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (_) => Align(
                    alignment: Alignment.centerLeft,
                    child: MobileAccountDrawer(
                      active: const AccountIdentity(
                        studentId: '1',
                        studentName: '甲',
                        authMode: AuthMode.mobile,
                      ),
                      accounts: const [
                        AccountIdentity(
                          studentId: '2',
                          studentName: '乙',
                          authMode: AuthMode.jwxt,
                        ),
                      ],
                      multi: multi,
                      onSwitch: (id) => selected = id,
                      onSettings: () => selected = 'settings',

                      onManage: () => selected = 'manage',
                      onAdd: () => selected = 'add',
                      onSignOut: () {},
                    ),
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await t.tap(find.text('open'));
      await t.pumpAndSettle();
      expect(find.byIcon(CupertinoIcons.chevron_down), findsOneWidget);
      expect(
        find.descendant(
          of: find.widgetWithText(CupertinoButton, '我的收藏'),
          matching: find.byType(EcjtuChevronGlyph),
        ),
        findsOneWidget,
      );
      expect(find.text('乙'), findsNothing);
      final sourceState = t.state(find.byType(LocalStudentAvatar).first);
      final source = find.byElementPredicate(
        (e) => e is StatefulElement && identical(e.state, sourceState),
      );
      final origin = t.getCenter(source);
      final arrow = find.byIcon(CupertinoIcons.chevron_down).first;
      final arrowOrigin = t.getCenter(arrow);
      final row = t.getRect(source).expandToInclude(t.getRect(arrow));
      bool hidden(Finder target) => t
          .widgetList<Opacity>(
            find.ancestor(of: target, matching: find.byType(Opacity)),
          )
          .any((layer) => layer.opacity == 0);
      await t.tap(arrow);
      await t.pump();
      await t.pump();
      await t.pump(const Duration(milliseconds: 90));
      expect(t.getCenter(source).dx, greaterThan(origin.dx));
      expect(t.getCenter(source).dy, greaterThan(origin.dy));
      expect(
        hidden(source),
        isTrue,
        reason: 'the trigger stays hidden while the menu takes over',
      );
      await t.pumpAndSettle();
      expect(t.state(source), same(sourceState));
      expect(hidden(source), isTrue);
      expect(find.text('添加账户'), multi ? findsOneWidget : findsNothing);
      expect(find.text('账户管理'), findsOneWidget);
      expect(find.text('退出登录'), findsOneWidget);
      expect(find.byIcon(CupertinoIcons.check_mark), findsOneWidget);
      final platter = find.byKey(const ValueKey('anchored-menu'));
      final openRect = t.getRect(platter);
      expect(openRect.left, closeTo(origin.dx - 18, 1));
      expect(openRect.top, closeTo(origin.dy - 18, 1));
      await t.binding.handlePopRoute();
      await t.pump();
      await t.pump(const Duration(milliseconds: 36));
      final half = t.getRect(platter);
      expect(half.width, inExclusiveRange(row.width, openRect.width));
      expect(half.height, inExclusiveRange(row.height, openRect.height));
      await t.pump(const Duration(milliseconds: 48));
      final tail = t.getRect(platter);
      expect(tail.width, inInclusiveRange(row.width, half.width));
      expect(tail.height, inInclusiveRange(row.height, half.height));
      await t.pump(const Duration(milliseconds: 96));
      final tip = t.getRect(platter);
      expect(tip.width, lessThan(tail.width));
      expect(tip.height, lessThan(tail.height));
      expect(hidden(platter), isTrue);
      expect(hidden(source), isFalse);
      expect(hidden(arrow), isFalse);
      expect(
        (tip.center - row.center).distance,
        lessThan((tail.center - row.center).distance),
      );
      expect(tip.overlaps(row), isTrue);
      await t.pump(const Duration(milliseconds: 64));
      final returning = t.getCenter(source) - origin;
      expect(returning.dx, greaterThan(0));
      expect(returning.dy, lessThan(-2));
      expect((t.getCenter(arrow) - arrowOrigin - returning).distance, lessThan(.01));
      await t.pump(const Duration(milliseconds: 84));
      final afterHandoff = t.getCenter(source) - origin;
      expect(afterHandoff.dy, inExclusiveRange(returning.dy, -.5));
      expect((t.getCenter(arrow) - arrowOrigin - afterHandoff).distance, lessThan(.01));
      expect(t.state(source), same(sourceState));
      await t.pumpAndSettle();
      expect(find.text('账户管理'), findsNothing);
      expect(t.state(source), same(sourceState));
      expect(t.getCenter(source), origin);
      expect(t.getCenter(arrow), arrowOrigin);
      expect(find.byType(MobileAccountDrawer), findsOneWidget);
      await t.tap(find.text('甲').last);
      await t.pumpAndSettle();
      for (final action in {
        '账户管理': 'manage',
        if (multi) '添加账户': 'add',
      }.entries) {
        await t.tap(find.text(action.key));
        await t.pumpAndSettle();
        expect(selected, action.value);
        expect(find.text('账户管理'), findsNothing);
        expect(find.byType(MobileAccountDrawer), findsOneWidget);
        await t.tap(find.byIcon(CupertinoIcons.chevron_down).first);
        await t.pumpAndSettle();
      }
      await t.tap(find.byKey(const ValueKey('2')));
      await t.pumpAndSettle();
      expect(selected, '2');
      expect(find.byType(MobileAccountDrawer), findsNothing);
    });
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:huazhu/features/workbench/mobile_contact_browser.dart';
import 'package:huazhu/features/workbench/mobile_messages_models.dart';
import 'package:huazhu/theme/ecjtu_theme.dart';
import 'package:huazhu/widgets/ecjtu_chat.dart';
import 'package:huazhu/widgets/ecjtu_back_gesture.dart';
import 'package:huazhu/widgets/ecjtu_mobile_shell.dart';
import 'package:huazhu/widgets/mobile_sheet_header.dart';

void main() {
  void phone(WidgetTester tester, [Size size = const Size(390, 844)]) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  testWidgets('conversation and navigation share the same edge during a pop', (
    tester,
  ) async {
    phone(tester);
    final open = ValueNotifier(false);
    final progress = ValueNotifier(0.0);
    addTearDown(open.dispose);
    addTearDown(progress.dispose);
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: EcjtuTheme.light.copyWith(platform: TargetPlatform.android),
        home: Scaffold(
          body: ValueListenableBuilder<bool>(
            valueListenable: open,
            builder: (context, live, _) => EcjtuMobileShell(
              showNavigation: !live,
              navigationCover: progress,
              headerOwner: 'messages',
              backTargets: const {},
              showHeader: !live,
              header: EcjtuMobileHeader(
                pageTitle: live ? '示例联系人' : '通讯',
                onMenu: () {},
                onAi: () {},
                conversation: live
                    ? (owner: 'id', title: '示例联系人', back: () {}, profile: () {})
                    : null,
                messageSection: live ? null : 1,
                retainedMessageSection: 1,
                onMessageSection: (_) {},
              ),
              destinations: const [
                EcjtuMobileDestination('主页', 'mobile_home.svg'),
                EcjtuMobileDestination('通讯', 'communication.svg'),
              ],
              selectedIndex: 1,
              onSelected: (_) => taps++,
              content: EcjtuMobileDirectoryDetail(
                progress: progress,
                showBusiness: live,
                retainBusiness: false,
                onBusinessBack: () => open.value = false,
                directory: const EcjtuMobileRootFrame(
                  'messages',
                  child: SizedBox.expand(),
                ),
                business: const SizedBox.expand(
                  key: ValueKey('conversation-body'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final bar = find.byType(EcjtuMobileNavigationBar);
    final page = find.byKey(const ValueKey('conversation-body'));
    void checkSeam() {
      expect(progress.value, allOf(greaterThan(0), lessThan(1)));
      expect(
        tester.getTopRight(bar).dx,
        closeTo(tester.getTopLeft(page).dx, .1),
      );
    }

    expect(tester.getTopLeft(bar).dx, 0);
    open.value = true;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 90));
    checkSeam();
    await tester.pumpAndSettle();
    expect(bar, findsNothing);
    expect(find.text('示例联系人'), findsOneWidget);
    final driver = tester
        .widgetList<EcjtuBackGestureRegion>(find.byType(EcjtuBackGestureRegion))
        .map((region) => region.driver)
        .firstWhere((driver) => driver.canStart());
    driver.start();
    driver.update(.36);
    await tester.pump();
    checkSeam();
    final returning = driver.end(0, true);
    await tester.pumpAndSettle();
    await returning;
    expect(bar, findsNothing);
    expect(open.value, isTrue);
    open.value = false;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 115));
    checkSeam();
    await tester.tapAt(const Offset(35, 796));
    expect(taps, 0);
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(bar).dx, 0);
    expect(progress.value, 0);
    expect(find.text('示例联系人'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('mobile image bubble fits the media without the text inset', (
    tester,
  ) async {
    phone(tester);
    await tester.pumpWidget(
      MaterialApp(
        theme: EcjtuTheme.light.copyWith(platform: TargetPlatform.android),
        home: const Scaffold(
          body: EcjtuChatBubble(
            media: true,
            child: SizedBox(key: ValueKey('photo'), width: 210, height: 135),
          ),
        ),
      ),
    );
    final contents = find.byKey(const ValueKey('photo'));
    final clip = find.ancestor(of: contents, matching: find.byType(ClipRRect));
    expect(tester.getRect(clip.first), tester.getRect(contents));
  });

  for (final dark in [false, true]) {
    testWidgets(
      'contact retries with a square avatar and returns the selected contact, dark=$dark',
      (tester) async {
        phone(tester, const Size(320, 640));
        const person = MobilePortalContact(
          userId: '1',
          name: '林同学',
          organization: '计算机学院 / 计算机科学与技术 / 软件工程实验班',
          phone: '10086',
          details: {'联系电话': '10086', '院系名称': '软件工程实验室', '班级': '二班'},
        );
        var attempts = 0;
        MobilePortalContact? selected;
        await tester.pumpWidget(
          MaterialApp(
            theme: (dark ? EcjtuTheme.dark : EcjtuTheme.light).copyWith(
              platform: TargetPlatform.android,
            ),
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () async {
                    selected = await showMobileContact(context, person, (
                      _,
                    ) async {
                      if (++attempts == 1) throw StateError('test');
                      return person;
                    }, canChat: true);
                  },
                  child: const Text('查看'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('查看'));
        await tester.pumpAndSettle();
        expect(find.byType(MobileSheetHeader), findsOneWidget);
        final size = tester.getSize(find.byType(MobileContactAvatar));
        expect(size.height, size.width);
        expect(find.text('10086'), findsOneWidget);
        await tester.ensureVisible(find.text('重新读取名片'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('重新读取名片'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('聊天'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('聊天'));
        await tester.pumpAndSettle();
        expect(attempts, 2);
        expect(selected, person);
        expect(tester.takeException(), isNull);
      },
    );
  }
}

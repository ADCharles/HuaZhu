import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:huazhu/data/demo_accounts.dart';
import 'package:huazhu/features/settings/settings_models.dart';
import 'package:huazhu/features/workbench/local_communication.dart';
import 'package:huazhu/features/workbench/local_workbench.dart';
import 'package:huazhu/features/workbench/mobile_messages_models.dart';
import 'package:huazhu/features/workbench/mobile_messages_page.dart';
import 'package:huazhu/features/workbench/notices_calendar_body.dart';
import 'package:huazhu/features/workbench/smart_work_widgets.dart';
import 'package:huazhu/features/workbench/workbench_page.dart'
    show WorkbenchSearchButton;
import 'package:huazhu/theme/ecjtu_theme.dart';

Future<void> mount(WidgetTester t, Widget child, {bool desktop = false}) async {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = desktop ? const Size(1200, 900) : const Size(412, 896);
  addTearDown(t.view.reset);
  await t.pumpWidget(
    MaterialApp(
      theme: (desktop ? EcjtuTheme.dark : EcjtuTheme.light).copyWith(
        platform: desktop ? TargetPlatform.windows : TargetPlatform.android,
      ),
      home: Scaffold(body: child),
    ),
  );
  await t.pumpAndSettle();
}

Future<void> tap(WidgetTester t, Finder target) async {
  expect(target, findsOneWidget);
  await t.ensureVisible(target);
  await t.pumpAndSettle();
  await t.tap(target);
  await t.pumpAndSettle();
}

LocalWorkbench workbench(String page, {int index = 1}) => LocalWorkbench(
  index: index,
  page: page,
  onBack: () => fail('意外退出工作台'),
  onOpen: (name) => fail('意外打开 $name'),
);

void main() {
  testWidgets('工作台各入口分派到对应页面', (t) async {
    final opened = <String>[];
    await mount(
      t,
      LocalWorkbench(onBack: () => fail('意外返回'), onOpen: opened.add),
    );
    expect(find.byType(WorkbenchPage), findsOneWidget);
    for (final title in ['智慧学工', '移动应用', '通知', '校历']) {
      await tap(t, find.text(title));
    }
    expect(find.text('通讯'), findsNothing);
    expect(find.byType(WorkbenchSearchButton), findsNothing);
    expect(opened, ['智慧学工', '移动应用', '通知', '校历']);
  });

  testWidgets('桌面工作台可从标题栏搜索和打开浏览器', (t) async {
    final opened = <String>[];
    await mount(
      t,
      LocalWorkbench(onBack: () => fail('意外返回'), onOpen: opened.add),
      desktop: true,
    );
    await tap(t, find.byType(WorkbenchSearchButton));
    await tap(t, find.text('浏览器'));
    expect(opened, ['工作台搜索', '浏览器']);
  });

  testWidgets('工作台搜索过滤结果并打开实验安排', (t) async {
    final opened = <String>[];
    await mount(
      t,
      LocalWorkbench(
        page: '工作台搜索',
        onBack: () => fail('意外退出搜索'),
        onOpen: opened.add,
      ),
      desktop: true,
    );
    final field = find.byType(EditableText);
    await t.enterText(field, '不存在的项目');
    await t.pumpAndSettle();
    expect(find.text('没有找到匹配的应用'), findsOneWidget);
    await t.enterText(field, '实验安排');
    await t.pumpAndSettle();
    await tap(
      t,
      find
          .descendant(of: find.byType(InkWell), matching: find.text('实验安排'))
          .last,
    );
    expect(opened, ['实验安排']);
  });

  testWidgets('收件箱打开详情、全部已读和切换账号', (t) async {
    final account = ValueNotifier(1);
    addTearDown(account.dispose);
    MobileMessagesResult? latest;
    await mount(
      t,
      ValueListenableBuilder<int>(
        valueListenable: account,
        builder: (_, index, _) => LocalCommunication(
          accountIndex: index,
          settings: const AppSettings(messagesEnabled: true),
          onBack: () => fail('意外退出通讯'),
          onMessagesChanged: (result) => latest = result,
        ),
      ),
    );
    expect(find.byType(MobileMessagesPage), findsOneWidget);
    final first = DemoAccounts.messages(1).messages.first;
    final second = DemoAccounts.messages(2).messages.first;
    expect(latest!.unreadCount, 2);
    await tap(t, find.text(first.title));
    expect(find.text(first.body), findsOneWidget);
    expect(latest!.unreadCount, 1);
    expect(
      (await LocalCommunicationData.forAccount(1).loadDetail(first.id)).read,
      isTrue,
    );
    await tap(t, find.byTooltip('返回消息列表'));
    await tap(t, find.text('全部已读'));
    expect(latest!.unreadCount, 0);
    account.value = 2;
    await t.pumpAndSettle();
    expect(find.text(first.title), findsNothing);
    expect(find.text(second.title), findsOneWidget);
    expect(latest!.unreadCount, 2);
    account.value = 1;
    await t.pumpAndSettle();
    expect(latest!.unreadCount, 0);
  });

  testWidgets('从通讯录选择收件人，补全标题后在已发中查看消息', (t) async {
    final contact = DemoAccounts.contacts(2).first;
    await mount(
      t,
      LocalCommunication(
        accountIndex: 2,
        settings: const AppSettings(messagesEnabled: true),
        onBack: () => fail('意外退出通讯'),
      ),
    );
    await tap(t, find.text('发消息'));
    await tap(t, find.text('选择接收者'));
    await tap(t, find.text(contact.organization));
    await tap(t, find.text(contact.name));
    expect(find.text('已选 1 人'), findsOneWidget);
    await tap(t, find.text('确定'));
    await t.enterText(find.byType(EditableText).last, '明天上午九点见');
    await tap(t, find.text('发送'));
    expect(find.textContaining('请填写标题'), findsOneWidget);
    await t.enterText(find.byType(EditableText).first, '实验小组集合');
    await tap(t, find.text('发送'));
    await tap(t, find.text('实验小组集合'));
    expect(find.text('明天上午九点见'), findsOneWidget);
    expect(find.text('收件人：${contact.name}'), findsOneWidget);
    expect(
      LocalCommunicationData.forAccount(
        1,
      ).messages.messages.map((m) => m.title),
      isNot(contains('实验小组集合')),
    );
  });

  test('通讯录搜索、发件去重与跨账号收件人校验', () async {
    final a = LocalCommunicationData.forAccount(1);
    final b = LocalCommunicationData.forAccount(2);
    final root = await a.loadDirectory('-1');
    final people = (await a.loadDirectory(
      root.organizations.single.id,
    )).contacts;
    final recipient = people.first;
    expect(
      (await a.searchContacts(recipient.userId)).single.name,
      recipient.name,
    );
    expect(await b.searchContacts(recipient.userId), isEmpty);
    final before = b.messages;
    final unread = before.messages.firstWhere((m) => !m.sent && !m.read);
    final result = await a.sendMessage('小组安排', '下午讨论', [recipient, recipient]);
    final mail = result.messages.first;
    expect(mail.sent, isTrue);
    expect(mail.recipientIds, [recipient.userId]);
    expect((await a.loadDetail(mail.id)).body, '下午讨论');
    final missing = throwsA(isA<MobileMessagesRequestException>());
    await expectLater(b.loadDetail(mail.id), missing);
    await expectLater(b.sendMessage('小组安排', '下午讨论', [recipient]), missing);
    await expectLater(b.markRead(unread.id, additionalIds: [mail.id]), missing);
    expect(b.messages.messages.length, before.messages.length);
    expect(b.messages.unreadCount, before.unreadCount);
    expect((await b.loadDetail(unread.id)).read, isFalse);
  });

  testWidgets('聊天发送后更新最近会话和本账号记录', (t) async {
    final data = LocalCommunicationData.forAccount(1);
    final peer = data.chat.recent.last;
    final contact = await data.loadContact(peer);
    await mount(
      t,
      LocalCommunication(
        accountIndex: 1,
        initialSection: 1,
        settings: const AppSettings(messagesEnabled: true),
        onBack: () => fail('意外退出通讯'),
      ),
      desktop: true,
    );
    await tap(t, find.text(contact.name));
    const content = '周五一起整理课程资料';
    await t.enterText(find.byType(EditableText), content);
    await tap(t, find.text('发送'));
    expect(data.chat.recent.first, peer);
    expect(data.chat.lines(peer).last.mine, isTrue);
    expect(data.chat.lines(peer).last.text, content);
    expect(find.text(content), findsWidgets);
    expect(LocalCommunicationData.forAccount(2).chat.lines(peer), isEmpty);
  });

  testWidgets('通知按标题搜索并打开匹配正文', (t) async {
    await mount(t, workbench('通知'));
    expect(find.text('课程资料领取通知'), findsOneWidget);
    await tap(t, find.byType(WorkbenchSearchButton));
    await t.enterText(find.byType(EditableText), '图书馆');
    await t.pump(const Duration(milliseconds: 500));
    await t.pumpAndSettle();
    expect(find.text('课程资料领取通知'), findsNothing);
    await tap(t, find.text('图书馆开放安排'));
    expect(
      t.widget<NoticeBody>(find.byType(NoticeBody)).content,
      contains('8:00—22:00'),
    );
  });

  test('通知分类和关键词取交集，详情按账号隔离', () async {
    final data = LocalWorkbenchData(1);
    final page = await data.notices(category: 'academic', keyword: '实验');
    expect(page.totalCount, 1);
    final item = page.items.single;
    expect(item.title, '实验课程安排');
    expect((await data.detail(item.id)).content, contains('排序算法'));
    expect(
      (await data.notices(category: 'campus', keyword: '实验')).items,
      isEmpty,
    );
    await expectLater(LocalWorkbenchData(2).detail(item.id), throwsStateError);
  });

  testWidgets('学工信息打开学籍卡片', (t) async {
    await mount(t, workbench('智慧学工', index: 2), desktop: true);
    await tap(t, find.text('学工信息'));
    await tap(t, find.text('学籍信息'));
    final card = t.widget<SmartWorkProfileCard>(
      find.byType(SmartWorkProfileCard),
    );
    expect(card.profile.studentId, DemoAccounts.identity(2).studentId);
    expect(card.profile.name, DemoAccounts.identity(2).studentName);
  });

  testWidgets('查看工作日程只清除对应账号和分组的未读', (t) async {
    final data = LocalWorkbenchData(1);
    final other = LocalWorkbenchData(2);
    final original = await data.unreadCount();
    final group = (await data.notificationGroups()).singleWhere(
      (g) => g.title == '工作日程',
    );
    expect(group.unreadCount, greaterThan(0));
    await mount(t, workbench('学工通知'));
    await tap(t, find.text(group.title));
    expect(find.text(group.latest), findsOneWidget);
    expect(await data.unreadCount(), original - group.unreadCount);
    expect(await other.unreadCount(), original);
    final groups = await data.notificationGroups();
    expect(
      groups.singleWhere((g) => g.modular == group.modular).unreadCount,
      0,
    );
    await tap(t, find.text(group.latest));
    expect(
      find.byWidgetPredicate(
        (w) => w is SelectableText && w.data == group.latest,
      ),
      findsOneWidget,
    );
  });

  test('学工个人记录及荣誉归属当前账号', () async {
    final a = LocalWorkbenchData(1);
    final b = LocalWorkbenchData(2);
    expect((await a.loadGeneric(name: '我的处分')).records, isEmpty);
    expect((await b.loadGeneric(name: '我的处分')).records.single['状态'], '已解除');
    for (final data in [a, b]) {
      final honors = await data.loadGeneric(name: '我的荣誉');
      expect(honors.records.map((row) => row['荣誉名称']), ['三好学生', '优秀学生干部']);
      expect(
        honors.records.map((row) => row['姓名']),
        everyElement(data.snapshot.studentProfile!.name),
      );
    }
  });
}

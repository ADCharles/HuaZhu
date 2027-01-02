import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:huazhu/features/ai/chat_models.dart';
import 'package:huazhu/features/ai/chat_command_overlay.dart';
import 'package:huazhu/features/ai/chat_context_indicator.dart';
import 'package:huazhu/features/ai/chat_conversation_drawer.dart';
import 'package:huazhu/features/ai/chat_conversations_dialog.dart';
import 'package:huazhu/platform/ios_platform.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:huazhu/widgets/ecjtu_widgets.dart';
import 'package:huazhu/features/ai/chat_permissions_popover.dart';
import 'package:huazhu/features/ai/chat_page.dart';
import 'package:huazhu/features/ai/ai_bridge.dart';
import 'package:huazhu/features/ai/chat_session_store.dart';
import 'package:huazhu/features/ai/agent_instructions_store.dart';
import 'package:huazhu/features/ai/chat_theme.dart';
import 'package:huazhu/theme/ecjtu_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:huazhu/widgets/ecjtu_pane_surface.dart';
import 'package:huazhu/widgets/mobile_sheet.dart';
import 'ai_chat_support.dart';

void main() {
  testWidgets('mobile search returns one row per conversation with visible message hits', (t) async {
    SharedPreferences.setMockInitialValues({});
    final store = AiMemoryChatSessionStore();
    await store.save('guest|shared-chat.v2', [
      AiChatSession(id: 'one', title: '课程安排', updatedAt: DateTime.now(), entries: const [
        AiChatEntry(kind: AiChatEntryKind.user, text: '查期末'),
        AiChatEntry(kind: AiChatEntryKind.assistant, text: '期末考试安排'),
        AiChatEntry(kind: AiChatEntryKind.reasoning, text: '隐藏推理'),
      ]),
    ]);
    final bridge = AiBridge(readCurrentAccount: () => null);
    final controller = AiChatController(
      bridge: bridge, sessionStore: store,
      store: MemoryProviderStore(configFor(AiProviderProtocol.chatCompletions)),
      agentInstructionsStore: AiMemoryAgentInstructionsStore(),
      enableTitleSummaries: false,
    );
    addTearDown(() async {
      await t.pumpWidget(const SizedBox());
      controller.dispose();
      await bridge.close();
    });
    await t.pumpAndSettle();
    await t.pumpWidget(MaterialApp(theme: EcjtuTheme.light, home: Scaffold(
      body: AiChatConversationsDialog(controller: controller))));
    await t.pumpAndSettle();
    await t.tap(find.bySemanticsLabel('搜索对话').first);
    await t.pumpAndSettle();
    final field = find.byKey(const ValueKey('ai-conversation-search'));
    expect(t.testTextInput.isVisible,isTrue);
    expect(find.text('期末考试安排',findRichText:true),findsNothing);
    t.testTextInput.enterText('期末');
    await t.pumpAndSettle();
    expect(find.text('期末考试安排', findRichText: true), findsOneWidget);
    expect(find.text('查期末', findRichText: true), findsNothing);
    await t.enterText(field, '隐藏推理');
    await t.pumpAndSettle();
    expect(find.text('没有找到匹配的对话'), findsOneWidget);
  });

  Future<void> mountHistory(
    WidgetTester t, {
    bool reduced = false,
    int more = 0,
    Set<String> pins = const {'one'},
    ValueChanged<String>? onOpen,
  }) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(390, 844);
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
      theme: EcjtuTheme.light.copyWith(platform: defaultTargetPlatform),
      home: MediaQuery(
        data: MediaQueryData(size: const Size(390, 844), disableAnimations: reduced),
        child: Scaffold(
          body: AiChatConversationListPage(
            sessions: [
              (id: 'one', title: '第一条'),
              (id: 'two', title: '第二条'),
              (id: 'three', title: '第三条标题很长需要在可用宽度内显示省略号'),
              for (var i = 0; i < more; i++) (id: 'extra$i', title: '其余对话 $i'),
            ],
            pinnedSessions: pins,
            selected: 'two',
            enabled: true,
            onBack: () {},
            onNew: () async {},
            onSelect: (id) async => onOpen?.call(id),
            onRename: (_, _) async {},
            onDelete: (_) async {},
          ),
        ),
      ),
    ));
    await t.pumpAndSettle();
  }

  testWidgets('mobile history slides markers and titles together in both directions', (t) async {
    await mountHistory(t);
    final titles = [find.text('第一条'), find.text('第二条'), find.textContaining('第三条')];
    final origins = titles.map(t.getTopLeft).toList();
    final heading = t.getTopLeft(find.text('聊天'));
    final checks = find.byIcon(CupertinoIcons.check_mark);
    final search = find.byIcon(CupertinoIcons.search);
    final select = find.text('多选');
    final done = find.text('完成');
    double width(Finder label) => t.getTopRight(label).dx - t.getTopLeft(label).dx;
    double opacity(Finder label) => t.widgetList<Opacity>(
      find.ancestor(of: label, matching: find.byType(Opacity)),
    ).fold(1.0, (value, layer) => value * layer.opacity);
    final normalWidth = width(select);
    void frame(double progress) {
      for (var i = 0; i < titles.length; i++) {
        final offset = t.getTopLeft(titles[i]);
        expect(offset.dx - origins[i].dx, closeTo(progress * 30, .12));
        expect(offset.dy, origins[i].dy);
        if (progress > 0) {
          expect(offset.dx - t.getCenter(checks.at(i)).dx, closeTo(20, .01));
        }
      }
      expect(t.getTopLeft(find.text('聊天')), heading);
    }

    expect(checks, findsNothing);
    await t.tap(select);
    await t.pump();
    frame(0);
    expect(search.hitTestable(), findsNothing);
    expect(select.hitTestable(), findsNothing);
    expect(done.hitTestable(), findsOneWidget);
    await t.pump(const Duration(milliseconds: 50));
    frame(.275);
    expect(width(select), greaterThan(normalWidth * 1.1));
    expect(opacity(done), 0);
    await t.pump(const Duration(milliseconds: 50));
    frame(.611);
    expect(opacity(search), closeTo(.5, .04));
    expect(opacity(done), inExclusiveRange(0, 1));
    expect(opacity(select) + opacity(done), closeTo(1, .01));
    expect(checks, findsNWidgets(3));
    expect(find.byIcon(CupertinoIcons.trash), findsNothing);
    await t.pump(const Duration(milliseconds: 100));
    frame(.920);
    expect(opacity(done), greaterThan(opacity(select)));
    await t.pump(const Duration(milliseconds: 100));
    frame(.987);
    expect(find.ancestor(of: done, matching: find.byWidgetPredicate(
      (widget) => widget is ImageFiltered && widget.enabled,
    )), findsWidgets);
    await t.pumpAndSettle();
    frame(1);
    expect(select, findsNothing);
    expect(search, findsNothing);
    final doneWidth = width(done);
    await t.tapAt(t.getCenter(checks.at(1)));
    await t.pumpAndSettle();
    expect(find.text('已选 1'), findsOneWidget);
    frame(1);
    await t.tap(done);
    await t.pump();
    frame(1);
    expect(done.hitTestable(), findsNothing);
    expect(find.text('删除所选').hitTestable(), findsNothing);
    expect(select.hitTestable(), findsOneWidget);
    await t.pump(const Duration(milliseconds: 100));
    frame(.389);
    expect(width(done), greaterThan(doneWidth * 1.1));
    expect(width(checks.at(1)), closeTo(15, .01));
    await t.pump(const Duration(milliseconds: 100));
    frame(.080);
    await t.pumpAndSettle();
    frame(0);
    expect(checks, findsNothing);
    expect(search.hitTestable(), findsOneWidget);
    expect(done, findsNothing);
  }, variant: const TargetPlatformVariant({TargetPlatform.android, TargetPlatform.iOS}));

  testWidgets('mobile history keeps a partial check when the iOS row menu returns', (t) async {
    final info = IosPlatform.info;
    final messenger = t.binding.defaultBinaryMessenger;
    IosPlatform.info = const IosPlatformInfo(systemVersion: '26.1', nativeTabs: true);
    messenger.setMockMethodCallHandler(SystemChannels.platform_views, (_) async => null);
    addTearDown(() {
      messenger.setMockMethodCallHandler(SystemChannels.platform_views, null);
      IosPlatform.info = info;
    });
    await mountHistory(t);
    await t.tap(find.text('多选'));
    await t.pumpAndSettle();
    await t.tap(find.text('第二条'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 40));
    final check = find.byIcon(CupertinoIcons.check_mark).at(1);
    double width() => t.getTopRight(check).dx - t.getTopLeft(check).dx;
    final partial = width();
    expect(partial, inExclusiveRange(0, 15));
    await t.tap(find.text('完成'));
    await t.pump();
    expect(width(), closeTo(partial, .01));
    await t.pumpAndSettle();
    expect(find.byIcon(CupertinoIcons.check_mark), findsNothing);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('history selection title never paints behind the retiring button', (t) async {
    await mountHistory(t);
    final select = find.text('多选');
    final title = find.text('选择对话');
    double visible(Finder label) => label.evaluate().isEmpty ? 0 :
        t.widgetList<Opacity>(find.ancestor(of: label, matching: find.byType(Opacity)))
          .fold(1.0, (value, layer) => value * layer.opacity);
    for (final (action, ticks) in [(select, 32), (find.text('完成'), 32),
        (select, 9), (find.text('完成'), 4), (select, 32)]) {
      await t.tap(action);
      await t.pump();
      for (var i = 0; i < ticks; i++) {
        await t.pump(const Duration(milliseconds: 16));
        expect(visible(title) * visible(select), 0, reason: 'frame $i');
      }
    }
    expect(visible(title), 1);
    expect(select, findsNothing);
  }, variant: const TargetPlatformVariant({TargetPlatform.android, TargetPlatform.iOS}));

  testWidgets('mobile history retargets without resetting rows or keeping stale actions', (t) async {
    final opened = <String>[];
    await mountHistory(t, onOpen: opened.add);
    final title = find.text('第二条');
    final origin = t.getTopLeft(title);
    final select = find.text('多选');
    await t.tap(select);
    await t.pump();
    await t.pump(const Duration(milliseconds: 95));
    final entering = t.getTopLeft(title);
    expect(entering.dx - origin.dx, inExclusiveRange(0, 30));
    await t.tap(title);
    await t.pump();
    expect(t.getTopLeft(title), entering);
    expect(find.text('已选 1'), findsOneWidget);
    expect(opened, isEmpty);
    await t.tap(find.text('完成'));
    await t.pump();
    expect(t.getTopLeft(title), entering);
    await t.pump(const Duration(milliseconds: 60));
    final leaving = t.getTopLeft(title);
    expect(leaving.dx, inExclusiveRange(origin.dx, entering.dx));
    await t.tap(select.hitTestable());
    await t.pump();
    expect(t.getTopLeft(title), leaving);
    await t.pumpAndSettle();
    expect(find.text('选择对话'), findsOneWidget);
    expect(find.text('删除所选'), findsNothing);
    expect(t.getTopLeft(title), origin + const Offset(30, 0));

    await t.binding.handlePopRoute();
    await t.pump();
    await t.pump(const Duration(milliseconds: 80));
    expect(t.getTopLeft(title).dx, inExclusiveRange(origin.dx, origin.dx + 30));
    await t.tap(find.bySemanticsLabel('搜索对话'));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const ValueKey('ai-conversation-search')), '第二');
    await t.pumpAndSettle();
    expect(find.text('第二条', findRichText: true), findsNWidgets(2));
    await t.tap(find.bySemanticsLabel('关闭').last);
    await t.pumpAndSettle();
    expect(t.getTopLeft(title), origin);
    await t.tap(title);
    await t.pumpAndSettle();
    expect(opened, ['two']);
  });

  testWidgets('mobile history expands hidden pins without a first-frame jump', (t) async {
    await mountHistory(t, more: 3, pins: {'one', 'extra0', 'extra1', 'extra2'});
    final chat = find.text('第二条');
    final originalRow = t.element(find.byKey(const ValueKey('two')));
    final origin = t.getTopLeft(chat);
    await t.tap(find.text('多选'));
    await t.pump();
    expect(t.getTopLeft(chat), origin);
    expect(find.text('查看全部').hitTestable(), findsNothing);
    await t.pump(const Duration(milliseconds: 100));
    expect(t.getTopLeft(chat).dy, inExclusiveRange(origin.dy, origin.dy + 48));
    await t.pumpAndSettle();
    expect(find.text('其余对话 2').hitTestable(), findsOneWidget);
    final expanded = t.getTopLeft(chat);
    await t.tap(find.text('完成'));
    await t.pump();
    expect(t.getTopLeft(chat), expanded);
    await t.pumpAndSettle();
    expect(t.getTopLeft(chat), origin);
    expect(t.element(find.byKey(const ValueKey('two'))), same(originalRow));
    expect(find.text('其余对话 2'), findsNothing);
    expect(find.text('查看全部').hitTestable(), findsOneWidget);
  });

  testWidgets('mobile history keeps the bottom row anchored when selection starts', (t) async {
    await mountHistory(t, more: 40);
    final list = find.byKey(const ValueKey('ai-conversation-popover-list'));
    final scroll = t.state<ScrollableState>(
      find.descendant(of: list, matching: find.byType(Scrollable)),
    ).position;
    scroll.jumpTo(scroll.maxScrollExtent);
    await t.pumpAndSettle();
    scroll.jumpTo(scroll.maxScrollExtent);
    await t.pumpAndSettle();
    expect(scroll.pixels, scroll.maxScrollExtent);
    final last = find.text('其余对话 39');
    final origin = t.getTopLeft(last);
    await t.tap(find.text('多选'));
    await t.pump();
    expect(t.getTopLeft(last), origin);
    await t.pump(const Duration(milliseconds: 16));
    expect(t.getTopLeft(last).dy, closeTo(origin.dy, .5));
    await t.pumpAndSettle();
    expect(t.getTopLeft(last).dx, origin.dx + 30);
    final selected = t.getTopLeft(last);
    await t.tap(last);
    await t.pumpAndSettle();
    expect(t.getTopLeft(last), selected);
    expect(find.text('已选 1'), findsOneWidget);
  });

  testWidgets('mobile history skips motion when animations are disabled', (t) async {
    await mountHistory(t, reduced: true);
    final title = find.text('第一条');
    final origin = t.getTopLeft(title);
    await t.tap(find.text('多选'));
    await t.pump();
    expect(t.getTopLeft(title), origin + const Offset(30, 0));
    expect(find.text('多选'), findsNothing);
    await t.tap(find.text('完成'));
    await t.pump();
    expect(t.getTopLeft(title), origin);
    expect(find.byIcon(CupertinoIcons.check_mark), findsNothing);
    expect(find.text('完成'), findsNothing);
  });

  testWidgets('history actions stay above the drawer inside the app overlay', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(390, 840);
    addTearDown(t.view.reset);
    final removed = <String>[];
    await t.pumpWidget(MaterialApp(
      theme: EcjtuTheme.light,
      builder: (_, child) => Overlay.wrap(child: child!),
      home: EcjtuPaneSurface(
        ownsSystemBack: true,
        child: Builder(builder: (pane) => Scaffold(
          body: AiChatConversationDrawer(
            open: true,
            onClose: () {},
            chat: const SizedBox.expand(),
            drawer: AiChatConversationListPage(
              sessions: const [(id: 'a', title: '第一条'), (id: 'b', title: '第二条')],
              enabled: true,
              selected: 'a',
              onNew: () async {},
              onBack: () {},
              onSelect: (_) async {},
              onRename: (_, _) async {},
              onDelete: (id) async => removed.add(id),
              onSettings: () => showMobileSheet<void>(
                context: pane,
                builder: (sheet) => Center(child: TextButton(
                  onPressed: () => Navigator.of(sheet).pop(),
                  child: const Text('返回历史'),
                )),
              ),
            ),
          ),
        )),
      ),
    ));
    await t.pumpAndSettle();
    await t.tap(find.bySemanticsLabel('AI设置').first);
    await t.pumpAndSettle();
    expect(find.text('返回历史').hitTestable(), findsOneWidget);
    await t.tap(find.text('返回历史'));
    await t.pumpAndSettle();
    await t.longPress(find.text('第一条'));
    await t.pumpAndSettle();
    expect(find.text('删除').hitTestable(), findsOneWidget);
    await t.tap(find.text('删除'));
    await t.pumpAndSettle();
    await t.tap(find.text('取消').hitTestable());
    await t.pumpAndSettle();
    expect(removed, isEmpty);
    await t.tap(find.bySemanticsLabel('多选').first);
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('ai-conversation-search')), findsNothing);
    expect(find.byIcon(CupertinoIcons.trash), findsNothing);
    final position = t.getCenter(find.text('第二条'));
    await t.tap(find.text('第二条'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 65));
    expect(t.getCenter(find.text('第二条')), position);
    await t.pumpAndSettle();
    expect(t.getCenter(find.text('第二条')), position);
    expect(find.text('已选 1'), findsOneWidget);
    await t.tap(find.byIcon(CupertinoIcons.trash).hitTestable());
    await t.pumpAndSettle();
    expect(removed, isEmpty);
    await t.tap(find.text('删除').hitTestable());
    await t.pumpAndSettle();
    expect(removed, ['b']);
    expect(find.text('第一条').hitTestable(), findsOneWidget);
  });

  testWidgets('cancel preserves a chat and only confirmation deletes selected chats', (t) async {
    final deleted = <String>[];
    await t.pumpWidget(MaterialApp(theme: EcjtuTheme.light,home:Scaffold(
      body:AiChatConversationListPage(
        sessions:const [(id:'a',title:'第一条'),(id:'b',title:'第二条')],
        selected:'a',enabled:true,onBack:(){},onNew:()async{},
        onSelect:(_)async{},onDelete:(id)async{deleted.add(id);},onRename:(_,_)async{},
      ),
    )));
    await t.longPress(find.text('第一条'));
    await t.pumpAndSettle();
    await t.tap(find.text('删除'));
    await t.pumpAndSettle();
    expect(deleted,isEmpty);
    await t.tap(find.text('取消'));
    await t.pumpAndSettle();
    expect(deleted,isEmpty);
    await t.tap(find.byIcon(CupertinoIcons.checkmark_circle).first);
    await t.pumpAndSettle();
    await t.tap(find.text('全选'));
    await t.pumpAndSettle();
    expect(find.text('已选 2'), findsOneWidget);
    expect(find.text('取消全选'), findsOneWidget);
    await t.tap(find.byIcon(CupertinoIcons.trash));
    await t.pumpAndSettle();
    expect(deleted,isEmpty);
    await t.tap(find.text('删除'));
    await t.pumpAndSettle();
    expect(deleted,['a','b']);
  });

  testWidgets('rename replaces the title in its existing row', (tester) async {
    final feedback = <Object?>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'HapticFeedback.vibrate') feedback.add(call.arguments);
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));
    String? renamed;
    await tester.pumpWidget(
      MaterialApp(
        theme: EcjtuTheme.light,
        home: Scaffold(
          body: AiChatConversationListPage(
            sessions: const [(id: 'one', title: '原来的标题')],
            selected: 'one',
            enabled: true,
            onBack: () {},
            onSelect: (_) async {},
            onNew: () async {},
            onDelete: (_) async {},
            onRename: (_, value) async => renamed = value,
          ),
        ),
      ),
    );
    final titleCenter = tester.getCenter(find.text('原来的标题'));
    await tester.longPress(find.text('原来的标题'));
    await tester.pumpAndSettle();
    expect(feedback.where((value) => value == 'HapticFeedbackType.selectionClick'), hasLength(1));
    await tester.tap(find.text('重命名'));
    await tester.pumpAndSettle();
    final field = find.byKey(const ValueKey('ai-conversation-rename'));
    expect(find.text('对话名称'), findsNothing);
    expect(tester.getCenter(field).dy, closeTo(titleCenter.dy, 10));
    await tester.enterText(field, '新的标题');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(renamed, '新的标题');
    expect(field, findsNothing);
  });
  testWidgets('pane presentation callbacks do not replace chat or draft', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final bridge = AiBridge(readCurrentAccount: () => null);
    final controller = AiChatController(
      bridge: bridge,
      store: MemoryProviderStore(configFor(AiProviderProtocol.chatCompletions)),
      sessionStore: AiMemoryChatSessionStore(),
      agentInstructionsStore: AiMemoryAgentInstructionsStore(),
      enableTitleSummaries: false,
    );
    final input = TextEditingController(text: '保留草稿');
    var merged = 0, separated = 0;
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      controller.dispose();
      input.dispose();
      await bridge.close();
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: EcjtuTheme.light.copyWith(platform: TargetPlatform.windows),
        home: AiChatPage(
          bridge: bridge,
          controller: controller,
          draftController: input,
          docked: true,
          onMergeWithBrowser: () => merged++,
          onSeparatePane: () => separated++,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final session = controller.activeSessionId;
    final editor = tester.element(find.byKey(const ValueKey('ai-chat-input')));
    for (final label in ['与浏览器合并', '独立侧栏']) {
      await tester.tap(find.byKey(const ValueKey('ai-pane-menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }
    expect(merged, 1);
    expect(separated, 1);
    expect(input.text, '保留草稿');
    expect(controller.activeSessionId, session);
    expect(
      tester.element(find.byKey(const ValueKey('ai-chat-input'))),
      same(editor),
    );
  });
  for (final platform in [TargetPlatform.windows, TargetPlatform.android]) {
    testWidgets(
      'slash rows only complete input by pointer and have no redundant tooltip $platform',
      (tester) async {
        final input = TextEditingController();
        addTearDown(input.dispose);
        final executed = <String>[];
        await tester.pumpWidget(
          MaterialApp(
            theme: EcjtuTheme.light.copyWith(platform: platform),
            home: Scaffold(
              body: Align(
                alignment: Alignment.bottomCenter,
                child: AiChatCommandOverlay(
                  input: input,
                  onExecute: () async {
                    executed.add(input.text);
                    input.clear();
                  },
                  builder: (_, focus) => TextField(
                    controller: input,
                    focusNode: focus,
                    onSubmitted: (_) {
                      executed.add(input.text);
                      input.clear();
                    },
                  ),
                ),
              ),
            ),
          ),
        );
        for (final name in [
          'compact',
          'new',
          'model',
          'permissions',
          'agent',
          'help',
          'stop',
        ]) {
          await tester.enterText(find.byType(TextField), '/');
          await tester.pumpAndSettle();
          final menu = find.byKey(const ValueKey('ai-command-menu'));
          expect(
            find.descendant(of: menu, matching: find.byType(Tooltip)),
            findsNothing,
          );
          await tester.tap(find.byKey(ValueKey('ai-command-$name')));
          await tester.pumpAndSettle();
          expect(input.text, '/$name');
          expect(
            executed.length,
            [
              'compact',
              'new',
              'model',
              'permissions',
              'agent',
              'help',
              'stop',
            ].indexOf(name),
          );
          if (platform == TargetPlatform.android) {
            await tester.testTextInput.receiveAction(TextInputAction.done);
          } else {
            await tester.sendKeyEvent(LogicalKeyboardKey.enter);
          }
          await tester.pumpAndSettle();
          expect(executed.last, '/$name');
          expect(input.text, isEmpty);
          expect(menu, findsNothing);
        }
        expect(executed.length, 7);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'permissions click commits locally and error permits retry without navigation',
    (tester) async {
      var mode = ChatPermissionMode.askChanges;
      var fail = true;
      var saves = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: EcjtuTheme.dark,
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, update) => Align(
                alignment: Alignment.bottomLeft,
                child: AiChatTheme(
                  child: AiChatPermissionsPopover(
                    mode: mode,
                    onSelect: (next) async {
                      saves++;
                      if (fail) throw const AiProviderException('save', '请重试');
                      update(() => mode = next);
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byType(AiChatPermissionsPopover));
      await tester.pumpAndSettle();
      final choice = find.byKey(
        const ValueKey('ai-permission-mode-askEveryAction'),
      );
      await tester.tap(choice);
      await tester.pumpAndSettle();
      expect(find.text('请重试'), findsOneWidget);
      expect(find.byType(Dialog), findsNothing);
      expect(
        find.byKey(const ValueKey('ai-permissions-popover')),
        findsOneWidget,
      );
      fail = false;
      await tester.tap(choice);
      await tester.pumpAndSettle();
      expect(mode, ChatPermissionMode.askEveryAction);
      expect(saves, 2);
      expect(
        find.byKey(const ValueKey('ai-permissions-popover')),
        findsNothing,
      );
    },
  );

  testWidgets('context menu releases its overlay before the sheet opens',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    var taps = 0;
    var opens = 0;
    await tester.pumpWidget(MaterialApp(
      theme: EcjtuTheme.dark,
      home: Scaffold(
        body: Builder(
          builder: (context) => Align(
            alignment: Alignment.bottomRight,
            child: AiChatContextIndicator(
              used: 0,
              limit: 256000,
              onConfigure: () {
                opens++;
                showMobileSheet<void>(
                  context: context,
                  builder: (_) => Align(
                    alignment: Alignment.bottomCenter,
                    child: TextButton(
                      onPressed: () => taps++,
                      child: const Text('工具调用'),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.byType(AiChatContextIndicator));
    await tester.pumpAndSettle();
    await tester.tap(find.text('调整上下文'));
    await tester.pump();
    expect(find.byKey(const ValueKey('ai-context-details')), findsNothing);
    await tester.pumpAndSettle();
    expect(opens, 1);
    await tester.tap(find.text('工具调用'));
    await tester.pump();
    expect(taps, 1);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(AiChatContextIndicator).hitTestable(), findsOneWidget);
    expect(find.byKey(const ValueKey('ai-context-details')), findsNothing);
  });

  testWidgets(
    'context ring updates exact numbers within same rounded percentage',
    (tester) async {
      var used = 4000;
      var configured = false;
      late StateSetter update;
      await tester.pumpWidget(
        MaterialApp(
          theme: EcjtuTheme.light,
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) {
                update = setState;
                return Align(
                  alignment: Alignment.bottomLeft,
                  child: AiChatContextIndicator(
                    used: used,
                    limit: 16384,
                    usage: AiChatUsageSummary(const [AiChatGenerationStats(
                      inputTokens: 16611899, outputTokens: 66304,
                      cachedInputTokens: 14950800, modelMilliseconds: 259700,
                    )]),
                    onConfigure: () => configured = true,
                  ),
                );
              },
            ),
          ),
        ),
      );
      await tester.tap(find.byType(AiChatContextIndicator));
      await tester.pumpAndSettle();
      expect(find.text('已用 4000 / 上限 16384 tokens'), findsOneWidget);
      final details = find.byKey(const ValueKey('ai-context-details'));
      if (details.evaluate().isNotEmpty) {
        expect(find.textContaining('16611899'), findsOneWidget);
        expect(tester.getBottomLeft(find.text('调整上下文')).dy,
          lessThan(tester.getBottomLeft(details).dy));
      }
      update(() => used = 4010);
      await tester.pump();
      expect(find.text('已用 4010 / 上限 16384 tokens'), findsOneWidget);
      final painter = tester
          .widgetList<CustomPaint>(find.byType(CustomPaint))
          .map((w) => w.painter)
          .whereType<AiChatContextRingPainter>()
          .single;
      expect(painter.fraction, 4010 / 16384);
      expect(painter.usedColor, EcjtuTheme.light.colorScheme.primary);
      await tester.tap(find.text('调整上下文'));
      await tester.pumpAndSettle();
      expect(configured, true);
      expect(find.byKey(const ValueKey('ai-context-details')), findsNothing);
    },
  );

  for (final width in [390.0, 960.0]) {
    testWidgets(
      'local drawer preserves mounted chat draft and does not block workspace $width',
      (tester) async {
        tester.view.physicalSize = Size(width, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final input = TextEditingController(text: '保留草稿');
        addTearDown(input.dispose);
        var open = false;
        var clicks = 0;
        late StateSetter update;
        final chat = TextField(controller: input);
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Row(
                children: [
                  SizedBox(
                    width: 36,
                    child: IconButton(
                      key: const ValueKey('workspace-action'),
                      onPressed: () => clicks++,
                      icon: const Icon(Icons.add),
                    ),
                  ),
                  Expanded(
                    child: StatefulBuilder(
                      builder: (context, setState) {
                        update = setState;
                        return AiChatConversationDrawer(
                          chat: chat,
                          open: open,
                          onClose: () => update(() => open = false),
                          drawer: const Text('对话记录'),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
        final editor = tester.element(find.byType(TextField));
        update(() => open = true);
        await tester.pumpAndSettle();
        expect(tester.element(find.byType(TextField)), same(editor));
        final drawer = find.byKey(const ValueKey('ai-conversation-drawer'));
        expect(tester.getSize(drawer).width, 288);
        expect(
          tester
              .getRect(find.byKey(const ValueKey('ai-conversation-scrim')))
              .left,
          36,
        );
        await tester.tap(find.byKey(const ValueKey('workspace-action')));
        expect(clicks, 1);
        await tester.tapAt(Offset(width - 10, 400));
        await tester.pumpAndSettle();
        expect(drawer, findsNothing);
        expect(input.text, '保留草稿');
        expect(tester.element(find.byType(TextField)), same(editor));
      },
    );
  }
}

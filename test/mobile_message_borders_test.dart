import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:huazhu/data/app_models.dart';
import 'package:huazhu/features/settings/settings_models.dart';
import 'package:huazhu/features/settings/settings_rows.dart';
import 'package:huazhu/features/workbench/mobile_message_controls.dart';
import 'package:huazhu/features/workbench/mobile_messages_models.dart';
import 'package:huazhu/features/workbench/mobile_messages_page.dart';

void main() {
  testWidgets('only the last communication settings row omits its divider', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MobileMessageSettingsContent(
            settings: const AppSettings(),
            onChanged: (_) {},
          ),
        ),
      ),
    );
    final rows = tester.widgetList<SettingsRow>(find.byType(SettingsRow));
    expect(rows.map((row) => row.showBottomBorder), [true, true, false]);
    expect(rows.last.title, '隐藏标题栏入口');
  });

  testWidgets(
    'enabling communication uses a single borderless row and still saves',
    (tester) async {
      AppSettings? saved;
      await tester.pumpWidget(
        MaterialApp(
          home: MobileMessagesPage(
            visible: true,
            authMode: AuthMode.mobile,
            offline: true,
            showNavigation: false,
            settings: const AppSettings(messagesEnabled: false),
            onSettingsChanged: (value) => saved = value,
            loadMessages: ({bool force = false, bool offline = false}) async =>
                const MobileMessagesResult(),
            loadDetail: (_, {bool offline = false}) async =>
                throw StateError('unexpected detail'),
            markRead: (_, {bool offline = false}) async =>
                const MobileMessagesResult(),
            loadDirectory: (_) async => throw StateError('unexpected directory'),
            loadRecipientDirectory: (_) async =>
                throw StateError('unexpected recipient'),
            searchContacts: (_) async => [],
            loadContact: (_) async => throw StateError('unexpected contact'),
            sendMessage: (_, _, _) async => const MobileMessagesResult(),
            loadChatIdentity: ({bool force = false}) async =>
                throw StateError('unexpected chat'),
            onBack: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('开启通讯 (Beta)'));
      await tester.pumpAndSettle();
      final row = tester.widget<SettingsRow>(find.byType(SettingsRow));
      expect(row.title, '启用通讯');
      expect(row.showBottomBorder, isFalse);
      expect(saved, isNull);
      await tester.tap(find.text('完成'));
      await tester.pumpAndSettle();
      expect(saved?.messagesEnabled, isTrue);
      await tester.pumpWidget(const SizedBox.shrink());
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );
}

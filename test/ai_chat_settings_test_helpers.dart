import 'package:huazhu/features/ai/chat_settings_dialog.dart';
import 'package:huazhu/widgets/ecjtu_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> selectAiSettingsSection(
  WidgetTester tester,
  AiChatSettingsSection section,
) async {
  final canonical = switch (section) {
    AiChatSettingsSection.credentials ||
    AiChatSettingsSection.model ||
    AiChatSettingsSection.context => AiChatSettingsSection.configuration,
    AiChatSettingsSection.advanced => AiChatSettingsSection.permissions,
    _ => section,
  };
  final nav = find.byKey(ValueKey('ai-settings-nav-${canonical.name}'));
  if (section == AiChatSettingsSection.model ||
      section == AiChatSettingsSection.context) {
    final field = find.byKey(
      ValueKey(
        section == AiChatSettingsSection.context
            ? 'ai-context-limit'
            : 'ai-model',
      ),
    );
    if (field.evaluate().isEmpty) {
      if (nav.evaluate().isNotEmpty) {
        await tester.tap(nav);
      } else {
        tester
            .widget<EcjtuSelectBox<AiChatSettingsSection>>(
              find.byKey(const ValueKey('ai-settings-section')),
            )
            .onChanged(section);
      }
      await tester.pumpAndSettle();
    }
    if (section == AiChatSettingsSection.context && field.evaluate().isEmpty) {
      final advanced = find
          .byWidgetPredicate(
            (widget) =>
                widget.key is ValueKey<String> &&
                (widget.key! as ValueKey<String>).value.startsWith(
                  'ai-model-advanced-',
                ),
          )
          .first;
      await tester.ensureVisible(advanced);
      await tester.tap(advanced);
      await tester.pumpAndSettle();
    }
    await tester.ensureVisible(field);
    await tester.pumpAndSettle();
    return;
  }
  if (nav.evaluate().isNotEmpty) {
    await tester.tap(nav);
  } else {
    tester
        .widget<EcjtuSelectBox<AiChatSettingsSection>>(
          find.byKey(const ValueKey('ai-settings-section')),
        )
        .onChanged(section);
  }
  await tester.pumpAndSettle();
}

import 'package:flutter/cupertino.dart' show CupertinoSheetRoute;
import 'package:flutter/material.dart';

import '../../theme/ecjtu_theme.dart';
import '../../widgets/ecjtu_text_context_menu.dart';
import '../../widgets/mobile_sheet_header.dart';
import 'chat_composer_panel.dart';
import 'chat_controller.dart';
import 'chat_inline_page.dart';
import 'chat_ui_widgets.dart';

enum AiChatSettingsSection { configuration, context }

class AiChatSettingsDialog extends StatefulWidget {
  const AiChatSettingsDialog({
    super.key,
    required this.controller,
    required this.initialSection,
    required this.onBack,
    required this.running,
    required this.onStop,
  });

  final AiChatController controller;
  final AiChatSettingsSection initialSection;
  final VoidCallback onBack;
  final bool running;
  final VoidCallback onStop;

  @override
  State<AiChatSettingsDialog> createState() => _AiChatSettingsDialogState();
}

class _AiChatSettingsDialogState extends State<AiChatSettingsDialog> {
  final _form = GlobalKey<FormState>();
  final _contextAnchor = GlobalKey();
  late final _contextLimit = TextEditingController(
    text: widget.controller.contextTokenLimit.toString(),
  );
  late String _model = widget.controller.model;
  late var _effort = widget.controller.reasoningEffort;

  @override
  void dispose() {
    _contextLimit.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_form.currentState?.validate() != true) return;
    await widget.controller.configure(
      _model,
      _effort,
      int.parse(_contextLimit.text.trim()),
    );
    if (mounted) widget.onBack();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controller,
    builder: (context, _) {
      final controller = widget.controller;
      final direct = widget.initialSection == AiChatSettingsSection.context;
      final title = direct ? '上下文' : 'AI 设置';
      return AiChatInlinePage(
        key: const ValueKey('ai-settings-inline'),
        title: title,
        close: true,
        settingsHeader: true,
        onBack: widget.onBack,
        running: widget.running && controller.busy,
        onStop: widget.onStop,
        actions: [
          AiChatAction(label: '取消', onPressed: widget.onBack),
          AiChatAction(
            label: controller.saving ? '正在保存' : '保存',
            emphasized: true,
            onPressed: controller.busy || controller.saving ? null : _save,
          ),
        ],
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (CupertinoSheetRoute.hasParentSheet(context))
              MobileSheetHeader(
                title: title,
                close: true,
                onBack: widget.onBack,
              ),
            Expanded(
              child: Form(
                key: _form,
                child: ListView(
                  children: [
                    if (!direct)
                      _modelField(
                        '模型',
                        AiChatModelPopover(
                          combinedMenu: !EcjtuMetrics.phoneLayout(context),
                          enabled: !controller.busy && !controller.saving,
                          model: _model,
                          effort: _effort,
                          models: AiChatController.configuredModels,
                          onSelectModel: (model) async =>
                              setState(() => _model = model),
                          onSelectEffort: (effort) async =>
                              setState(() => _effort = effort),
                        ),
                      ),
                    _contextField(),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    },
  );

  Widget _modelField(String title, Widget control) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          title,
          style: CupertinoSheetRoute.hasParentSheet(context)
              ? Theme.of(context).textTheme.bodyMedium
              : Theme.of(context).textTheme.labelMedium,
        ),
        const SizedBox(height: 6),
        control,
      ],
    ),
  );
  Widget _contextField() => KeyedSubtree(
    key: _contextAnchor,
    child: _modelField('上下文上限', _contextControls()),
  );

  ({bool enabled, Widget child})? _contextInput;

  Widget _contextControls() {
    final enabled = !widget.controller.busy;
    final cached = _contextInput;
    if (cached != null && cached.enabled == enabled) return cached.child;
    int? lastLimit;
    Widget? presets;
    final child = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: _contextLimit,
          builder: (context, value, _) {
            final limit = int.tryParse(value.text);
            if (presets != null && limit == lastLimit) return presets!;
            lastLimit = limit;
            return presets = Wrap(
              spacing: 4,
              runSpacing: 4,
              children: [
                for (final preset in const [
                  (label: '64K', tokens: AiChatController.defaultContextLimit),
                  (label: '128k', tokens: 128000),
                  (label: '256k', tokens: 256000),
                  (label: '312k', tokens: 312000),
                  (label: '500k', tokens: 500000),
                  (label: '1M', tokens: 1000000),
                ])
                  AiChatCompactAction(
                    key: ValueKey('ai-context-preset-${preset.tokens}'),
                    tooltip: preset.label,
                    showTooltip: false,
                    label: preset.label,
                    outlined: true,
                    selected: limit == preset.tokens,
                    onPressed: !enabled
                        ? null
                        : () {
                            _contextLimit.text = '${preset.tokens}';
                          },
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: 6),
        TextFormField(
          key: const ValueKey('ai-context-limit'),
          controller: _contextLimit,
          enabled: enabled,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(suffixText: 'tokens'),
          validator: (value) {
            final limit = int.tryParse(value?.trim() ?? '');
            return limit == null ||
                    limit < AiChatController.minContextLimit ||
                    limit > AiChatController.maxContextLimit
                ? '请填写 2048 至 67108864'
                : null;
          },
          contextMenuBuilder: buildEcjtuPlatformTextContextMenu,
        ),
      ],
    );
    _contextInput = (enabled: enabled, child: child);
    return child;
  }
}

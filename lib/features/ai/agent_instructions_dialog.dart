import '../../widgets/mobile_sheet_header.dart';
import 'package:flutter/cupertino.dart' show CupertinoSheetRoute;
import 'package:huazhu/widgets/ecjtu_text_field.dart';
import 'package:huazhu/widgets/ecjtu_text_context_menu.dart';
import 'package:flutter/material.dart';

import 'ai_chat_settings_port.dart';
import 'chat_controller.dart';
import 'chat_inline_page.dart';
import 'chat_settings_local_adapter.dart';
import 'chat_ui_widgets.dart';
import 'provider_models.dart';

class AiAgentInstructionsDialog extends StatefulWidget {
  const AiAgentInstructionsDialog({
    super.key,
    this.controller,
    this.port,
    this.onBack,
    this.embedded = false,
    this.running = false,
    this.onStop,
    this.draftController,
    this.pendingRead,
    this.draftLoaded = false,
    this.onDraftLoaded,
  }) : assert(controller != null || port != null);
  final AiChatController? controller;
  final AiChatSettingsPort? port;
  final VoidCallback? onBack;
  final bool embedded, running;
  final VoidCallback? onStop;
  final TextEditingController? draftController;
  final Future<String>? pendingRead;
  final bool draftLoaded;
  final VoidCallback? onDraftLoaded;
  @override
  State<AiAgentInstructionsDialog> createState() =>
      _AiAgentInstructionsDialogState();
}

class _AiAgentInstructionsDialogState extends State<AiAgentInstructionsDialog> {
  late final _text = widget.draftController ?? TextEditingController();
  late final AiChatSettingsPort _port =
      widget.port ?? AiChatLocalSettingsAdapter(widget.controller!);
  bool _loading = true, _saving = false;
  String? _error;
  @override
  void initState() {
    super.initState();
    if (widget.draftLoaded) {
      _loading = false;
    } else {
      _load();
    }
  }

  Future<void> _load() async {
    try {
      final text = await (widget.pendingRead ?? _port.loadAgentInstructions());
      if (mounted) {
        _text.text = text;
        widget.onDraftLoaded?.call();
      }
    } on AiProviderException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) setState(() => _error = '长期指令暂时无法读取，请重试');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _save() async {
    if (_loading || _saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await _port.saveAgentInstructions(_text.text);
      if (mounted) widget.onBack?.call();
    } on AiProviderException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) setState(() => _error = '长期指令保存失败，请稍后重试');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  void dispose() {
    if (widget.draftController == null) _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final actions = [
      AiChatAction(label: '取消', onPressed: () => widget.onBack?.call()),
      AiChatAction(
        key: const ValueKey('ai-agent-save'),
        label: _saving ? '正在保存' : '保存',
        onPressed: _saving || _loading ? null : _save,
      ),
    ];
    final sheet = CupertinoSheetRoute.hasParentSheet(context);
    final content = SingleChildScrollView(
      padding: sheet
          ? const EdgeInsets.fromLTRB(16, MobileSheetViewport.inset, 16, 16)
          : const EdgeInsets.all(16),
      child: RepaintBoundary(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('agent.md', style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 12),
            EcjtuTextField(
              key: const ValueKey('ai-agent-instructions'),
              controller: _text,
              readOnly: _loading || _saving,
              minLines: 8,
              maxLines: 16,
              decoration: const InputDecoration(labelText: '长期指令'),

              contextMenuBuilder: buildEcjtuPlatformTextContextMenu,
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Text(_error!),
              ),
          ],
        ),
      ),
    );
    if (widget.embedded) {
      final buttons = Wrap(
        alignment: WrapAlignment.end,
        spacing: 8,
        children: actions,
      );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: content),
          Padding(
            padding: const EdgeInsets.all(12),
            child: sheet ? RepaintBoundary(child: buttons) : buttons,
          ),
        ],
      );
    }
    return AiChatInlinePage(
      title: '长期指令',
      onBack: () => widget.onBack?.call(),
      running: widget.running,
      onStop: widget.onStop,
      actions: actions,
      child: content,
    );
  }
}

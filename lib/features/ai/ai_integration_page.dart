import '../../platform/native_document_save.dart';
import 'dart:async';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../widgets/ecjtu_widgets.dart';
import '../settings/settings_rows.dart';
import 'ai_integration_controller.dart';

class AiIntegrationPage extends StatefulWidget {
  const AiIntegrationPage({
    super.key,
    required this.controller,
  });

  final AiIntegrationController controller;

  @override
  State<AiIntegrationPage> createState() => _AiIntegrationPageState();
}

class _AiIntegrationPageState extends State<AiIntegrationPage> {
  String? _message;
  Future<void> _exportSkill() async {
    try {
      final data = await rootBundle.load('assets/ai/huazhu-skill.zip');
      final saved = await saveNativeDocument(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
        'huazhu-skill.zip',
      );
      if (saved == null) return;
      if (mounted) setState(() => _message = 'Skill 已导出');
    } catch (_) {
      if (mounted) setState(() => _message = '暂时无法导出 Skill');
    }
  }

  Future<void> _copyEndpoint() async {
    final endpoint = widget.controller.endpoint;
    if (endpoint == null) return;
    try {
      await Clipboard.setData(ClipboardData(text: endpoint.toString()));
      if (mounted) setState(() => _message = '连接地址已复制');
    } catch (_) {
      if (mounted) setState(() => _message = '暂时无法复制，请选择地址复制');
    }
  }

  Future<bool> _selectConnector() async {
    try {
      final file = await openFile(
        acceptedTypeGroups: [
          if (Platform.isWindows)
            const XTypeGroup(label: '连接器', extensions: ['exe']),
        ],
      );
      if (file == null || !mounted) return false;
      widget.controller.selectConnectorExecutable(file.path);
      return true;
    } catch (_) {
      if (mounted) setState(() => _message = '暂时无法选择连接器');
      return false;
    }
  }

  Future<void> _copyPrompt() async {
    final controller = widget.controller;
    try {
      final text = await controller.connectionPrompt();
      if (!mounted || controller != widget.controller) return;
      await Clipboard.setData(ClipboardData(text: text));
      if (mounted) setState(() => _message = '连接提示词已复制');
    } catch (_) {
      if (mounted) setState(() => _message = '暂时无法复制连接提示词');
    }
  }

  Future<void> _copyConfiguration() async {
    final controller = widget.controller;
    if (!await File(controller.connectorExecutable).exists()) {
      if (!await _selectConnector()) return;
    }
    if (!mounted || controller != widget.controller) return;
    try {
      await Clipboard.setData(
        ClipboardData(text: controller.clientConfiguration),
      );
      if (mounted) setState(() => _message = '客户端配置已复制');
    } catch (_) {
      if (mounted) setState(() => _message = '暂时无法复制客户端配置');
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controller,
    builder: (context, _) {
      final controller = widget.controller;
      if (!controller.supportsExternalConnection) {
        return const SizedBox.shrink();
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (controller.state == AiConnectionState.failed)
            SettingsRow(
              title: '连接服务启动失败',
              detail: controller.error,
              trailing: EcjtuDialogAction(
                label: '重试',
                onPressed: () => unawaited(controller.start()),
              ),
            ),
          SettingsRow(
            title: '让 AI 连接华助',
            detail: '将提示词发给能访问本机的 AI 助手，即可尝试连接',
            trailing: EcjtuDialogAction(
              label: '复制提示词',
              onPressed: controller.endpoint == null ? null : _copyPrompt,
            ),
          ),
          SettingsRow(
            title: '客户端配置',
            detail: '复制后添加到 AI 客户端的 MCP 设置',
            trailing: EcjtuDialogAction(
              label: '复制配置',
              onPressed: _copyConfiguration,
            ),
          ),
          SettingsRow(
            title: '连接器',
            detail: controller.connectorExecutable,
            trailing: EcjtuDialogAction(
              label: '选择文件',
              onPressed: _selectConnector,
            ),
          ),
          if (controller.endpoint != null)
            SettingsRow(
              title: '连接地址',
              trailing: EcjtuDialogAction(
                label: '复制',
                onPressed: _copyEndpoint,
              ),
              detail: controller.endpoint.toString(),
            ),
          SettingsRow(
            title: 'Skill',
            showBottomBorder: false,
            detail: '供 AI 客户端使用的华助技能',
            trailing: EcjtuDialogAction(
              label: '导出',
              onPressed: _exportSkill,
            ),
          ),
          if (_message != null)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(_message!),
            ),
        ],
      );
    },
  );
}

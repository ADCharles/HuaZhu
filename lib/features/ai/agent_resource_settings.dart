import 'package:huazhu/widgets/ecjtu_text_context_menu.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'agent_resource_library.dart';
import 'chat_ui_widgets.dart';
import '../../widgets/ecjtu_widgets.dart';

class AiAgentResourceSettings extends StatefulWidget {
  const AiAgentResourceSettings({super.key});
  @override
  State<AiAgentResourceSettings> createState() =>
      _AiAgentResourceSettingsState();
}

class _AiAgentResourceSettingsState extends State<AiAgentResourceSettings> {
  final _library = AiAgentResourceLibrary();
  List<String> _roots = [];
  List<AiInstalledSkill> _skills = [];
  bool _global = false;
  List<String> _instructionFiles = [];
  String? _error;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final config = await _library.settings();
      final skills = await _library.discover();
      if (mounted)
        setState(() {
          _roots = config.roots;
          _global = config.globalInstructions;
          _instructionFiles = config.instructionFiles;
          _skills = skills;
        });
    } catch (_) {
      if (mounted) setState(() => _error = '技能目录暂时无法读取');
    }
  }

  Future<void> _save(
    List<String> roots,
    bool global, {
    List<String>? instructionFiles,
  }) async {
    try {
      await _library.save(roots, global, instructionFiles: instructionFiles);
      if (mounted)
        setState(() {
          _roots = roots;
          _global = global;
          _error = null;
        });
      await _load();
    } catch (_) {
      if (mounted) setState(() => _error = '技能设置未保存，请重试');
    }
  }

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      Text('文档', style: Theme.of(context).textTheme.titleSmall),
      const SizedBox(height: 8),
      const Text('PDF · Word (DOCX) · Excel (XLSX) · PowerPoint (PPTX) · CSV'),
      const SizedBox(height: 20),
      Row(
        children: [
          Expanded(
            child: Text('全局指令', style: Theme.of(context).textTheme.titleSmall),
          ),
          EcjtuSwitch(
            value: _global,
            onChanged: (value) => _save(_roots, value),
          ),
        ],
      ),
      const SizedBox(height: 8),
      Align(
        alignment: Alignment.centerLeft,
        child: AiChatAction(
          label: '添加指令文件',
          onPressed: () async {
            final file = await openFile(
              acceptedTypeGroups: const [
                XTypeGroup(
                  label: 'Markdown',
                  extensions: ['md'],
                  uniformTypeIdentifiers: ['public.text'],
                ),
              ],
            );
            if (file != null && mounted)
              await _save(
                _roots,
                true,
                instructionFiles: [..._instructionFiles, file.path],
              );
          },
        ),
      ),
      for (final path in _instructionFiles)
        Row(
          children: [
            Expanded(
              child: SelectableText(
                path,
                contextMenuBuilder: buildEcjtuPlatformTextContextMenu,
              ),
            ),
            AiChatCompactAction(
              tooltip: '移除文件',
              icon: Icons.close,
              onPressed: () => _save(
                _roots,
                _global,
                instructionFiles: _instructionFiles
                    .where((file) => file != path)
                    .toList(),
              ),
            ),
          ],
        ),
      const SizedBox(height: 20),
      Row(
        children: [
          Expanded(
            child: Text('技能目录', style: Theme.of(context).textTheme.titleSmall),
          ),
          AiChatAction(
            label: '添加目录',
            onPressed: () async {
              final path = await getDirectoryPath();
              if (path != null && mounted)
                await _save({..._roots, path}.toList(), _global);
            },
          ),
        ],
      ),
      for (final root in _roots)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              Expanded(
                child: SelectableText(
                  root,
                  contextMenuBuilder: buildEcjtuPlatformTextContextMenu,
                ),
              ),
              AiChatCompactAction(
                tooltip: '移除目录',
                icon: Icons.close,
                onPressed: () => _save(
                  _roots.where((path) => path != root).toList(),
                  _global,
                ),
              ),
            ],
          ),
        ),
      const SizedBox(height: 12),
      for (final skill in _skills)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(skill.name, style: Theme.of(context).textTheme.titleSmall),
              if (skill.description.isNotEmpty)
                Text(
                  skill.description,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
            ],
          ),
        ),
      if (_error != null) Text(_error!),
    ],
  );
}

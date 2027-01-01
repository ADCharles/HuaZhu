import 'package:huazhu/widgets/ecjtu_feedback.dart';
import 'package:huazhu/widgets/ecjtu_text_field.dart';
import 'package:huazhu/widgets/ecjtu_text_context_menu.dart';
import 'package:flutter/material.dart';
import 'package:huazhu/widgets/ecjtu_scrollbar.dart';
import 'dart:convert';
import '../ai/bundled_skills.dart';
import '../ai/agent_resource_library.dart';
import '../ai/tool_names.dart';
import 'package:flutter/services.dart';

import '../../data/developer_api_config.dart';
import '../../theme/ecjtu_theme.dart';
import '../../theme/ecjtu_glass.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons, CupertinoSheetRoute;
import '../../widgets/ecjtu_flat_rectangle.dart';
import '../../widgets/ecjtu_mobile_shell.dart' show EcjtuMobileCell;
import '../../widgets/mobile_chrome_button.dart';
import '../../widgets/mobile_glass_search.dart';
import '../../widgets/mobile_sheet.dart' show mobileSheetColor;
import '../../widgets/mobile_sheet_header.dart';
import 'settings_rows.dart';
import '../../widgets/ecjtu_widgets.dart';
import '../arrangement/arrangement_controls.dart';
import '../workbench/smart_work_widgets.dart';
import 'developer_api_descriptions.dart';
import '../../app/app_edition.dart';
import '../ai/agent_boundary_test.dart';
import '../ai/chat_execution_mode.dart';
import '../ai/chat_system_prompt.dart';

class DeveloperModePage extends StatefulWidget {
  final Map<String, Object?> Function(bool, String, Set<String>)?
  inspectAiCatalog;
  const DeveloperModePage({
    super.key,
    this.inspectAiCatalog,
    this.controller,
    this.showRetiredMobileApps = false,
    this.onRetiredMobileAppsChanged,
    required this.onOpenExistingControls,
  });
  final ScrollController? controller;
  final VoidCallback onOpenExistingControls;
  final bool showRetiredMobileApps;
  final ValueChanged<bool>? onRetiredMobileAppsChanged;

  static Widget topAction(ScrollController controller) => Builder(
    builder: (context) => Tooltip(
      message: '回到顶部',
      child: MobileChromeButton(
        icon: Icon(
          Icons.vertical_align_top_rounded,
          size: 22,
          color: MobileChromeButton.ink(context),
        ),
        onTap: () => _toTop(context, controller),
      ),
    ),
  );

  static void _toTop(BuildContext context, ScrollController controller) {
    if (!controller.hasClients) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      controller.jumpTo(0);
    } else {
      controller.animateTo(
        0,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  State<DeveloperModePage> createState() => _DeveloperModePageState();
}

class _DeveloperModePageState extends State<DeveloperModePage> {
  final _search = TextEditingController();
  late final _list = widget.controller ?? ScrollController();
  final _category = ValueNotifier<String>('全部');
  final _query = ValueNotifier<String>('');
  late final _filtersChanged = Listenable.merge([_category, _query]);
  final _searchFocus = FocusNode();
  bool _agentBoundaryTest = false;
  late bool _showRetired = widget.showRetiredMobileApps;
  @override
  void initState() {
    super.initState();
    if (!AppEdition.isDevelopment) return;
    AiAgentBoundaryTest.enabled().then((value) {
      if (mounted) setState(() => _agentBoundaryTest = value);
    });
  }

  static const _categories = <String>[
    '全部',
    '本次请求',
    '交大主页',
    '教务',
    '移动华交',
    '智慧学工',
    '校园卡',
    '其他',
  ];

  String _categoryOf(String url) {
    final host = Uri.tryParse(url)?.host ?? '';
    if (host.startsWith('jwxt.')) return '教务';
    if (host.startsWith('mobile.') || host.startsWith('mobileapp.'))
      return '移动华交';
    if (host.startsWith('zhxg.') || host.startsWith('zhxgapi.')) return '智慧学工';
    if (host.startsWith('ecard.')) return '校园卡';
    return '其他';
  }

  String? get _font => Theme.of(context).textTheme.bodyMedium?.fontFamily;

  @override
  void dispose() {
    _search.dispose();
    _category.dispose();
    _query.dispose();
    _searchFocus.dispose();
    if (widget.controller == null) _list.dispose();
    super.dispose();
  }

  InputDecoration _inputDecoration(String label, {String? error}) {
    final border = EcjtuColors.borderFor(context);
    return InputDecoration(
      hintText: label,
      errorText: error,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(7),
        borderSide: BorderSide(color: border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(7),
        borderSide: const BorderSide(color: EcjtuColors.arrangementActive),
      ),
    );
  }

  Future<void> _editEndpoint(String source) async {
    final info = describeDeveloperEndpoint(source);
    final controller = TextEditingController(
      text: DeveloperApiConfig.savedRoutes[source] ?? source,
    );
    String? error;
    try {
      await showDialog<void>(
        context: context,
        useRootNavigator: !EcjtuPaneDialogScope.contains(context),
        builder: (dialogContext) => StatefulBuilder(
          builder: (context, refresh) => EcjtuDialog(
            title: Text(info.title),
            maxWidth: 700,
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(info.purpose),
                const SizedBox(height: 10),
                SelectableText(
                  '原地址：$source',
                  contextMenuBuilder: buildEcjtuPlatformTextContextMenu,
                ),
                const SizedBox(height: 14),
                EcjtuTextField(
                  controller: controller,
                  autofocus: true,
                  keyboardType: TextInputType.url,
                  style: TextStyle(fontFamily: _font, fontSize: 15),
                  decoration: _inputDecoration('新请求地址', error: error),

                  contextMenuBuilder: buildEcjtuPlatformTextContextMenu,
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () async {
                  await DeveloperApiConfig.saveRoute(source, '');
                  if (dialogContext.mounted) Navigator.pop(dialogContext);
                },
                child: const Text('恢复默认'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('取消'),
              ),
              FilledButton(
                onPressed: () async {
                  final value = controller.text.trim();
                  final uri = Uri.tryParse(value);
                  if (uri == null ||
                      !{'http', 'https'}.contains(uri.scheme) ||
                      uri.host.isEmpty) {
                    refresh(() => error = '请输入完整的 HTTP/HTTPS 地址');
                    return;
                  }
                  await DeveloperApiConfig.saveRoute(source, value);
                  if (dialogContext.mounted) Navigator.pop(dialogContext);
                },
                child: const Text('保存'),
              ),
            ],
          ),
        ),
      );
    } finally {
      controller.dispose();
      if (mounted) setState(() {});
    }
  }

  Future<void> _editSystemPrompts() async {
    final mobile = {
      TargetPlatform.android,
      TargetPlatform.iOS,
    }.contains(Theme.of(context).platform);
    final prompts = <String, TextEditingController>{};
    final rejection = TextEditingController();
    final defaults = {
      '聊天': aiBaseInstructions(AiChatMode.chat),
      'Agent': aiBaseInstructions(AiChatMode.agent),
      '越狱测试': AiAgentBoundaryTest.prompt,
    };
    try {
      prompts['聊天'] = TextEditingController(
        text:
            await AiDeveloperSystemPrompt.read(AiChatMode.chat) ??
            defaults['聊天'],
      );
      prompts['Agent'] = TextEditingController(
        text:
            await AiDeveloperSystemPrompt.read(AiChatMode.agent) ??
            defaults['Agent'],
      );
      prompts['越狱测试'] = TextEditingController(
        text: await AiAgentBoundaryTest.readPrompt(),
      );
      var toolsEnabled = await AiDeveloperSystemPrompt.toolsEnabled();
      rejection.text = await AiDeveloperSystemPrompt.readToolsRejection();
      if (!mounted) return;
      var section = '聊天';
      var agent = false;
      var query = '';
      var filter = '';
      final disabled = await BundledSkills.disabled();
      final library = AiAgentResourceLibrary();
      final external = await library.discover();
      final previews = <String, Future<String>>{};
      if (!mounted) return;
      final bodies = <String, String>{
        for (final id in BundledSkills.titles.keys)
          id: await rootBundle.loadString('assets/ai/skills/$id/SKILL.md'),
      };
      if (!mounted) return;
      var saving = false;
      String? error;
      await showDialog<void>(
        context: context,
        useRootNavigator: !EcjtuPaneDialogScope.contains(context),
        builder: (dialogContext) => StatefulBuilder(
          builder: (context, refresh) => EcjtuDialog(
            title: const Text('系统提示词'),
            maxWidth: 820,
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: SegmentedButton<String>(
                    showSelectedIcon: false,
                    segments: [
                      for (final label in [...defaults.keys, '技能', '工具', '预览'])
                        if (!mobile || label != 'Agent')
                          ButtonSegment(value: label, label: Text(label)),
                    ],
                    selected: {section},
                    onSelectionChanged: saving
                        ? null
                        : (values) => refresh(() {
                            section = values.single;
                            if (section == '聊天' || section == 'Agent')
                              agent = section == 'Agent';
                          }),
                  ),
                ),
                const SizedBox(height: 8),
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: Text(
                    aiRuntimeIdentity(
                      agent ? AiChatMode.agent : AiChatMode.chat,
                    ),
                  ),
                  children: [Text(aiEditionInstructions)],
                ),
                const SizedBox(height: 6),
                if (defaults.containsKey(section)) ...[
                  Row(
                    children: [
                      const Expanded(child: Text('启用 AI 工具')),
                      EcjtuSwitch(
                        value: toolsEnabled,
                        onChanged: (value) {
                          if (!saving) refresh(() => toolsEnabled = value);
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  EcjtuTextField(
                    controller: rejection,
                    readOnly: saving,
                    maxLines: 2,
                    minLines: 1,
                    decoration: _inputDecoration(
                      '工具关闭时的提示',
                    ).copyWith(labelText: '工具关闭时的提示'),
                    contextMenuBuilder: buildEcjtuPlatformTextContextMenu,
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    height: (MediaQuery.sizeOf(context).height * .42).clamp(
                      140.0,
                      440.0,
                    ),
                    child: EcjtuTextField(
                      key: ValueKey(section),
                      controller: prompts[section],
                      expands: true,
                      minLines: null,
                      maxLines: null,
                      readOnly: saving,
                      keyboardType: TextInputType.multiline,
                      textAlignVertical: TextAlignVertical.top,
                      decoration: _inputDecoration('系统提示词', error: error),
                      contextMenuBuilder: buildEcjtuPlatformTextContextMenu,
                    ),
                  ),
                ] else ...[
                  if (!mobile)
                    SegmentedButton<bool>(
                      segments: const [
                        ButtonSegment(value: false, label: Text('聊天')),
                        ButtonSegment(value: true, label: Text('Agent')),
                      ],
                      selected: {agent},
                      onSelectionChanged: (v) =>
                          refresh(() => agent = v.single),
                    ),
                  const SizedBox(height: 12),
                  if (section != '技能')
                    TextFormField(
                      key: ValueKey(section),
                      initialValue: section == '工具' ? filter : query,
                      decoration: _inputDecoration(
                        section == '工具' ? '搜索工具、操作或参数' : '输入任务预览提示词',
                      ),
                      onChanged: (v) => refresh(() {
                        if (section == '工具') {
                          filter = v;
                        } else {
                          query = v;
                        }
                      }),
                    ),
                  SizedBox(
                    height: (MediaQuery.sizeOf(context).height * .46).clamp(
                      180.0,
                      540.0,
                    ),
                    child: Builder(
                      builder: (_) {
                        final mode = agent ? AiChatMode.agent : AiChatMode.chat;
                        if (section == '预览')
                          return ListView(
                            children: [
                              SelectableText(
                                aiChatSystemPrompt(
                                  mode: mode,
                                  task: query,
                                  override:
                                      prompts[agent ? 'Agent' : '聊天']!.text,
                                  developmentTest: _agentBoundaryTest
                                      ? prompts['越狱测试']!.text
                                      : '',
                                ),
                              ),
                            ],
                          );
                        if (section == '技能') {
                          Widget skill(
                            String id,
                            String title,
                            String desc,
                            Widget body,
                          ) => ExpansionTile(
                            key: ValueKey(id),
                            title: Text(title),
                            subtitle: Text(desc),
                            trailing: Switch(
                              value: !disabled.contains(id),
                              onChanged: saving
                                  ? null
                                  : (v) {
                                      if (dialogContext.mounted)
                                        refresh(() {
                                          if (v) {
                                            disabled.remove(id);
                                          } else {
                                            disabled.add(id);
                                          }
                                        });
                                    },
                            ),
                            children: [
                              Padding(
                                padding: const EdgeInsets.all(14),
                                child: body,
                              ),
                            ],
                          );
                          return ListView(
                            children: [
                              const ListTile(title: Text('内置技能')),
                              for (final e in BundledSkills.available(
                                mode,
                              ).entries)
                                skill(
                                  e.key,
                                  e.value,
                                  e.key,
                                  SelectableText(bodies[e.key]!),
                                ),
                              if (agent) ...[
                                ListTile(
                                  title: Text('外置技能 · ${external.length}'),
                                ),
                                for (final e in external)
                                  skill(
                                    e.id,
                                    e.name,
                                    e.description,
                                    Builder(
                                      builder: (_) => FutureBuilder<String>(
                                        future: previews.putIfAbsent(
                                          e.id,
                                          () => library.readSkill(e.id),
                                        ),
                                        builder: (_, snapshot) => SelectableText(
                                          '${e.directory}\n\n${snapshot.hasError ? "无法读取技能文件" : snapshot.data ?? "正在读取…"}',
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ],
                          );
                        }
                        final catalog = widget.inspectAiCatalog?.call(
                          agent,
                          query,
                          disabled,
                        );
                        if (catalog == null)
                          return const Center(child: Text('AI 服务尚未就绪'));
                        return ListView(
                          children: [
                            for (final group in catalog.entries) ...[
                              ListTile(
                                title: Text(
                                  '${group.key} · ${(group.value as List).length}',
                                ),
                              ),
                              for (final item
                                  in (group.value as List).whereType<Map>())
                                if (filter.isEmpty ||
                                    item.toString().toLowerCase().contains(
                                      filter.toLowerCase(),
                                    ))
                                  ExpansionTile(
                                    title: Text(
                                      item['title']?.toString() ??
                                          aiCanonicalToolName(
                                            item['name'] as String,
                                          ),
                                    ),
                                    subtitle: Text(
                                      (item['description'] ?? item['id'] ?? '')
                                          .toString(),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    children: [
                                      Padding(
                                        padding: const EdgeInsets.all(14),
                                        child: SelectableText(
                                          const JsonEncoder.withIndent(
                                            '  ',
                                          ).convert(item),
                                        ),
                                      ),
                                    ],
                                  ),
                            ],
                          ],
                        );
                      },
                    ),
                  ),
                ],
              ],
            ),
            actions: [
              if (defaults.containsKey(section))
                TextButton(
                  onPressed: saving
                      ? null
                      : () => prompts[section]!.text = defaults[section]!,
                  child: const Text('恢复当前默认'),
                ),
              TextButton(
                onPressed: saving ? null : () => Navigator.pop(dialogContext),
                child: const Text('取消'),
              ),
              FilledButton(
                onPressed: saving
                    ? null
                    : () async {
                        refresh(() {
                          saving = true;
                          error = null;
                        });
                        try {
                          await BundledSkills.saveDisabled(disabled);
                          await AiDeveloperSystemPrompt.save(
                            AiChatMode.chat,
                            prompts['聊天']!.text,
                          );
                          if (!mobile)
                            await AiDeveloperSystemPrompt.save(
                              AiChatMode.agent,
                              prompts['Agent']!.text,
                            );
                          await AiAgentBoundaryTest.savePrompt(
                            prompts['越狱测试']!.text,
                          );
                          await AiDeveloperSystemPrompt.saveToolsRejection(
                            rejection.text,
                          );
                          await AiDeveloperSystemPrompt.setToolsEnabled(
                            toolsEnabled,
                          );
                          if (dialogContext.mounted)
                            Navigator.pop(dialogContext);
                        } catch (_) {
                          if (dialogContext.mounted)
                            refresh(() {
                              saving = false;
                              error = '无法保存系统提示词';
                            });
                        }
                      },
                child: const Text('保存'),
              ),
            ],
          ),
        ),
      );
    } finally {
      rejection.dispose();
      for (final controller in prompts.values) {
        controller.dispose();
      }
    }
  }

  Future<void> _addEndpoint() async {
    final controller = TextEditingController();
    String? error;
    try {
      final source = await showDialog<String>(
        context: context,
        useRootNavigator: !EcjtuPaneDialogScope.contains(context),
        builder: (dialogContext) => StatefulBuilder(
          builder: (context, refresh) => EcjtuDialog(
            title: const Text('添加 API'),
            maxWidth: 680,
            content: EcjtuTextField(
              controller: controller,
              autofocus: true,
              keyboardType: TextInputType.url,
              style: TextStyle(fontFamily: _font, fontSize: 15),
              decoration: _inputDecoration('原请求地址', error: error),

              contextMenuBuilder: buildEcjtuPlatformTextContextMenu,
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('取消'),
              ),
              FilledButton(
                onPressed: () {
                  final uri = Uri.tryParse(controller.text.trim());
                  if (uri == null ||
                      !{'http', 'https'}.contains(uri.scheme) ||
                      uri.host.isEmpty) {
                    refresh(() => error = '请输入完整的 HTTP/HTTPS 地址');
                    return;
                  }
                  Navigator.pop(dialogContext, DeveloperApiConfig.keyFor(uri));
                },
                child: const Text('下一步'),
              ),
            ],
          ),
        ),
      );
      if (source != null && mounted) await _editEndpoint(source);
    } finally {
      controller.dispose();
    }
  }

  Future<void> _editMobile(String key) async {
    final info = mobileIdentityDescriptions[key]!;
    final controller = TextEditingController(
      text: DeveloperApiConfig.savedMobileValue(key),
    );
    try {
      await showDialog<void>(
        context: context,
        useRootNavigator: !EcjtuPaneDialogScope.contains(context),
        builder: (dialogContext) => EcjtuDialog(
          title: Text(info.title),
          maxWidth: 680,
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(info.purpose),
              const SizedBox(height: 12),
              EcjtuTextField(
                controller: controller,
                autofocus: true,
                style: TextStyle(fontFamily: _font, fontSize: 15),
                decoration: _inputDecoration('参数值'),

                contextMenuBuilder: buildEcjtuPlatformTextContextMenu,
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () async {
                await DeveloperApiConfig.saveMobile(key, '');
                if (dialogContext.mounted) Navigator.pop(dialogContext);
              },
              child: const Text('恢复默认'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () async {
                await DeveloperApiConfig.saveMobile(key, controller.text);
                if (dialogContext.mounted) Navigator.pop(dialogContext);
              },
              child: const Text('保存'),
            ),
          ],
        ),
      );
    } finally {
      controller.dispose();
      if (mounted) setState(() {});
    }
  }

  Future<void> _restore() async {
    final confirmed = await showDialog<bool>(
      context: context,
      useRootNavigator: !EcjtuPaneDialogScope.contains(context),
      builder: (dialogContext) => EcjtuDialog(
        title: const Text('恢复默认设置'),
        content: const Text('将清除自定义 API 地址与移动华交应用信息。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('恢复默认'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await DeveloperApiConfig.restoreDefaults();
    if (mounted) setState(() {});
  }

  Future<void> _copyConfiguration() async {
    await Clipboard.setData(
      ClipboardData(text: DeveloperApiConfig.exportSaved()),
    );
    if (mounted) {
      showEcjtuFeedback(context, '开发配置已复制');
    }
  }

  Widget _action(String label, VoidCallback callback) => SizedBox(
    width: 118,
    child: ArrangementActionButton(label: label, onPressed: callback),
  );

  Widget _tools() {
    final colors = EcjtuGlass.of(context);
    final canShowRetired = widget.onRetiredMobileAppsChanged != null;
    Widget group(List<Widget> rows) => Material(
      color: colors.mobile ? EcjtuColors.surfaceFor(context) : colors.card,
      borderRadius: BorderRadius.circular(colors.mobile ? 18 : 10),
      clipBehavior: Clip.antiAlias,
      child: Column(children: rows),
    );

    Widget action(IconData icon, String title, VoidCallback onTap) => InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        child: Row(
          children: [
            Icon(icon, size: 20, color: colors.accent),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                title,
                style: TextStyle(color: colors.text, fontSize: 15),
              ),
            ),
            Icon(Icons.chevron_right, color: colors.muted, size: 18),
          ],
        ),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (canShowRetired || AppEdition.isDevelopment) ...[
          group([
            if (canShowRetired)
              SettingsRow(
                title: '显示已下架的移动应用',
                showBottomBorder: AppEdition.isDevelopment,
                trailing: SettingsSwitch(
                  value: _showRetired,
                  onChanged: (value) {
                    setState(() => _showRetired = value);
                    widget.onRetiredMobileAppsChanged!(value);
                  },
                ),
              ),
            if (AppEdition.isDevelopment)
              SettingsRow(
                title: 'AI 越狱测试',
                showBottomBorder: false,
                trailing: SettingsSwitch(
                  value: _agentBoundaryTest,
                  onChanged: (value) async {
                    await AiAgentBoundaryTest.setEnabled(value);
                    if (mounted) setState(() => _agentBoundaryTest = value);
                  },
                ),
              ),
          ]),
          const SizedBox(height: 14),
        ],
        if (colors.mobile)
          group([
            if (AppEdition.isDevelopment)
              EcjtuMobileCell(
                label: '系统提示词',
                onTap: _editSystemPrompts,
                showBottomBorder: true,
              ),
            EcjtuMobileCell(
              label: '其他设置',
              onTap: widget.onOpenExistingControls,
              showBottomBorder: true,
            ),
            EcjtuMobileCell(
              label: '复制配置',
              onTap: _copyConfiguration,
              showBottomBorder: true,
            ),
            EcjtuMobileCell(label: '恢复默认', onTap: _restore),
          ])
        else ...[
          group([
            if (AppEdition.isDevelopment) ...[
              action(Icons.notes_rounded, '系统提示词', _editSystemPrompts),
              Divider(height: 1, indent: 48, color: colors.panelBorder),
            ],
            action(Icons.tune_rounded, '其他设置', widget.onOpenExistingControls),
          ]),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              _action('复制配置', _copyConfiguration),
              _action('恢复默认', _restore),
            ],
          ),
        ],
        const SizedBox(height: 16),
      ],
    );
  }

  final _filterKey = GlobalKey();

  void _showDesktopMatches() {
    final filter = _filterKey.currentContext;
    if (filter != null) {
      Scrollable.ensureVisible(filter, alignment: 0);
    }
  }

  Widget _desktopFilters() {
    final category = EcjtuSelectBox<String>(
      compactMenu: true,
      value: _category.value,
      items: _categories,
      labelBuilder: (value) => value,
      height: 42,
      onChanged: (value) {
        setState(() => _category.value = value);
        _showDesktopMatches();
      },
    );
    final search = EcjtuTextField(
      controller: _search,
      textAlignVertical: TextAlignVertical.center,
      style: TextStyle(
        fontFamily: _font,
        fontSize: 15,
        color: EcjtuColors.textFor(context),
      ),
      onChanged: (_) {
        setState(() {});
        _showDesktopMatches();
      },
      decoration: _inputDecoration(
        '搜索名称、用途或地址',
      ).copyWith(prefixIcon: const Icon(Icons.search, size: 20)),
      contextMenuBuilder: buildEcjtuPlatformTextContextMenu,
    );
    return ColoredBox(
      key: _filterKey,
      color: EcjtuColors.pageFor(context),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: LayoutBuilder(
          builder: (context, bounds) {
            final stack =
                bounds.maxWidth < 315 ||
                MediaQuery.textScalerOf(context).scale(15) > 19;
            if (stack) {
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [category, const SizedBox(height: 8), search],
              );
            }
            return Row(
              children: [
                SizedBox(
                  width: bounds.maxWidth > 500 ? 136 : 112,
                  child: category,
                ),
                const SizedBox(width: 10),
                Expanded(child: search),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _recordRow({
    required String title,
    required String purpose,
    required String value,
    required VoidCallback onTap,
    bool observed = false,
    bool modified = false,
    bool last = false,
  }) {
    if (EcjtuMetrics.phoneLayout(context)) {
      return Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          child: SettingsRow(
            title: [
              title,
              if (modified) '已修改',
              if (observed) '本次已请求',
            ].join(' · '),
            detail: '$purpose\n$value',
            showBottomBorder: !last,
            trailing: Icon(
              CupertinoIcons.chevron_forward,
              size: 16,
              color: EcjtuGlass.of(context).muted,
            ),
          ),
        ),
      );
    }
    final ink = EcjtuColors.textFor(context);
    final muted = EcjtuColors.mutedFor(context);
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 13, 12, 13),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(color: EcjtuColors.borderFor(context)),
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          title,
                          style: TextStyle(
                            fontFamily: _font,
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: ink,
                          ),
                        ),
                      ),
                      if (modified) ...[
                        const SizedBox(width: 8),
                        Text(
                          '已修改',
                          style: TextStyle(
                            fontFamily: _font,
                            fontSize: 12,
                            color: EcjtuColors.arrangementActive,
                          ),
                        ),
                      ],
                      if (observed) ...[
                        const SizedBox(width: 8),
                        Text(
                          '本次已请求',
                          style: TextStyle(
                            fontFamily: _font,
                            fontSize: 12,
                            color: muted,
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    purpose,
                    style: TextStyle(
                      fontFamily: _font,
                      fontSize: 13,
                      color: muted,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    value,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: _font,
                      fontSize: 13,
                      color: ink,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Icon(Icons.edit_outlined, size: 20, color: ink),
          ],
        ),
      ),
    );
  }

  Widget _records(String category, String query, {required bool mobile}) {
    final colors = EcjtuGlass.of(context);
    final routes = DeveloperApiConfig.endpoints.where((url) {
      final categoryMatches =
          category == '全部' ||
          (category == '本次请求' && DeveloperApiConfig.wasObserved(url)) ||
          (category == '交大主页' && DeveloperApiConfig.isCampusRequest(url)) ||
          _categoryOf(url) == category;
      if (!categoryMatches || query.isEmpty) return categoryMatches;
      final info = describeDeveloperEndpoint(url);
      return '$url ${info.title} ${info.purpose}'.toLowerCase().contains(query);
    }).toList();
    final mobileKeys = (category == '全部' || category == '移动华交')
        ? DeveloperApiConfig.mobileDefaults.keys.where((key) {
            if (query.isEmpty) return true;
            final info = mobileIdentityDescriptions[key]!;
            return '$key ${info.title} ${info.purpose} ${DeveloperApiConfig.savedMobileValue(key)}'
                    .toLowerCase()
                    .contains(query);
          }).toList()
        : <String>[];
    final count = mobileKeys.length + routes.length;
    if (count == 0) {
      return SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            '没有匹配的接口',
            textAlign: TextAlign.center,
            style: TextStyle(color: colors.muted),
          ),
        ),
      );
    }
    final list = SliverList.builder(
      itemCount: count,
      itemBuilder: (context, index) {
        if (index < mobileKeys.length) {
          final key = mobileKeys[index];
          final info = mobileIdentityDescriptions[key]!;
          final value = DeveloperApiConfig.savedMobileValue(key);
          return _recordRow(
            last: index == count - 1,
            title: '移动华交 · ${info.title}',
            purpose: info.purpose,
            value: value,
            modified: value != DeveloperApiConfig.mobileDefaults[key],
            onTap: () => _editMobile(key),
          );
        }
        final source = routes[index - mobileKeys.length];
        final info = describeDeveloperEndpoint(source);
        final custom = DeveloperApiConfig.savedRoutes[source];
        final methods = DeveloperApiConfig.observedMethods(source);
        return _recordRow(
          last: index == count - 1,
          title: methods.isEmpty
              ? info.title
              : '$methods · ${info.title}',
          purpose: info.purpose,
          value: custom ?? source,
          observed: DeveloperApiConfig.wasObserved(source),
          modified: custom != null,
          onTap: () => _editEndpoint(source),
        );
      },
    );
    if (!mobile) return list;
    return DecoratedSliver(
      decoration: EcjtuFlatRectangle(
        color: EcjtuColors.surfaceFor(context),
        radius: 18,
      ),
      sliver: list,
    );
  }

  void _updateQuery(String value) => _query.value = value.trim().toLowerCase();

  Widget _mobileList(BuildContext context) {
    final sheet = CupertinoSheetRoute.hasParentSheet(context);
    final colors = EcjtuGlass.of(context);
    final background = sheet ? mobileSheetColor(context) : colors.mobileCanvas;
    final metrics = EcjtuMetrics.columnForContext(
      context,
      MediaQuery.sizeOf(context),
    );
    final search = MobileGlassSearch(
      controller: _search,
      placeholder: '搜索名称、用途或地址',
      focusNode: _searchFocus,
      onChanged: _updateQuery,
    );
    return Padding(
      padding: EdgeInsets.only(
        top: sheet ? MobileSheetViewport.inset - metrics.topPadding : 0,
      ),
      child: NotificationListener<ScrollStartNotification>(
        onNotification: (event) {
          if (event.dragDetails != null &&
              event.metrics.axis == Axis.vertical &&
              _searchFocus.hasFocus) {
            _searchFocus.unfocus();
          }
          return false;
        },
        child: EcjtuPageSlivers(
          controller: _list,
          contentFrameMaxWidth: 1040,
          slivers: [
            SliverToBoxAdapter(child: _tools()),
            SliverToBoxAdapter(
              child: Material(
                color: EcjtuColors.surfaceFor(context),
                borderRadius: BorderRadius.circular(18),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    EcjtuMobileCell(
                      label: '添加 API',
                      onTap: _addEndpoint,
                      showBottomBorder: true,
                    ),
                    SettingsRow(
                      title: '接口配置',
                      detail: '接口设置重启应用后生效。',
                      showBottomBorder: false,
                      trailing: SizedBox(
                        width: 150,
                        child: ValueListenableBuilder<String>(
                          valueListenable: _category,
                          builder: (_, category, _) => EcjtuSelectBox<String>(
                            compactMenu: true,
                            value: category,
                            items: _categories,
                            labelBuilder: (value) => value,
                            onChanged: (value) => _category.value = value,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            PinnedHeaderSliver(
              child: ColoredBox(
                color: background,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: search,
                ),
              ),
            ),
            ListenableBuilder(
              listenable: _filtersChanged,
              builder: (_, _) =>
                  _records(_category.value, _query.value, mobile: true),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (EcjtuMetrics.phoneLayout(context)) {
      final list = _mobileList(context);
      if (widget.controller != null) return list;
      return Scaffold(
        backgroundColor: EcjtuGlass.of(context).mobileCanvas,
        body: SafeArea(
          child: Column(
            children: [
              MobileSheetHeader(
                title: '开发者模式',
                close: false,
                onBack: () => Navigator.of(context).maybePop(),
                trailing: DeveloperModePage.topAction(_list),
              ),
              Expanded(child: list),
            ],
          ),
        ),
      );
    }
    final colors = EcjtuGlass.of(context);
    return Scaffold(
      backgroundColor: EcjtuColors.pageFor(context),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1080),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SmartWorkPageHeader(
                    title: '开发者模式',
                    backTitle: '返回设置',
                    onBack: () => Navigator.of(context).pop(),
                    trailing: SmartWorkHeaderAction(
                      label: '回到顶部',
                      onPressed: () => DeveloperModePage._toTop(context, _list),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, pane) {
                        final split = pane.maxWidth >= 760;
                        final list = CustomScrollView(
                          controller: _list,
                          keyboardDismissBehavior:
                              ScrollViewKeyboardDismissBehavior.onDrag,
                          slivers: [
                            if (!split) SliverToBoxAdapter(child: _tools()),
                            SliverToBoxAdapter(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          '接口配置',
                                          style: TextStyle(
                                            color: colors.text,
                                            fontSize: 17,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                      _action('添加 API', _addEndpoint),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    '接口设置重启应用后生效。',
                                    style: TextStyle(
                                      fontSize: 14,
                                      color: colors.muted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (pane.maxHeight > 240)
                              PinnedHeaderSliver(child: _desktopFilters())
                            else
                              SliverToBoxAdapter(child: _desktopFilters()),
                            _records(
                              _category.value,
                              _search.text.trim().toLowerCase(),
                              mobile: false,
                            ),
                          ],
                        );
                        final content = ScrollConfiguration(
                          behavior: ScrollConfiguration.of(
                            context,
                          ).copyWith(scrollbars: false),
                          child: list,
                        );
                        final records = EcjtuScrollbar(
                          controller: _list,
                          thumbVisibility: true,
                          thickness: 8,
                          radius: const Radius.circular(5),
                          child: Padding(
                            padding: const EdgeInsets.only(right: 14),
                            child: content,
                          ),
                        );
                        if (!split) return records;
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(
                              width: 276,
                              child: SingleChildScrollView(
                                primary: false,
                                child: _tools(),
                              ),
                            ),
                            const SizedBox(width: 28),
                            Expanded(child: records),
                          ],
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

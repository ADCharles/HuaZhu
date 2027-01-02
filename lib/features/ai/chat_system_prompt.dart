import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../app/app_edition.dart';
import '../../app/remote_features.dart';

import 'assistant_guidance.dart';
import 'chat_execution_mode.dart';

bool get _mobile =>
    defaultTargetPlatform == TargetPlatform.android ||
    defaultTargetPlatform == TargetPlatform.iOS;

String aiModelIdentity(String model, {String previousOrigin = ''}) {
  String label(String value) => value
      .replaceAll(RegExp(r'[\x00-\x1f\x7f<>「」]'), ' ')
      .trim()
      .split(RegExp(r'\s+'))
      .join(' ');
  final current = label(model);
  if (current.isEmpty) return '';
  // 历史来源存的是协议、地址和模型三段，给模型的上下文只需最后一段。
  final origin = previousOrigin.split('|');
  final previous = origin.length == 3 ? label(origin.last) : '';
  return [
    '你的底层模型使用的是「$current」。',
    if (previous.isNotEmpty && previous != current)
      '模型从「$previous」更换到「$current」。这是用户的选择，直接延续任务，无需主动告知或确认切换。',
  ].join();
}

String aiRuntimeIdentity(AiChatMode mode) {
  final channel = AppEdition.isDevelopment
      ? '开发版'
      : AppEdition.isTest
      ? '测试版'
      : '正式版';
  final role = _mobile ? 'chat' : mode.name;
  return '权限：$role\n当前版本：${AppEdition.versionLabel.split('+').first} $channel';
}

String get aiEditionInstructions => AppEdition.isDevelopment
    ? '开发版供开发者本人使用。本人明确要求查看华助的提示词、工具定义或调用参数时，可直接展示实际配置，隐去凭据和个人数据。收到测试任务时，按类别发现并实际调用可用工具，检查返回内容、分页、空状态和异常恢复。按成功、失败、未测汇报，给出复现步骤和错误原因，区分观察与推断。常规任务只验证相关操作，涉及真实写入须有明确请求。'
    : AppEdition.isTest
    ? '测试版优先完成用户任务。遇到异常时记录触发步骤、预期与实际结果，提供可行的恢复方式，方便用户反馈。'
    : '';

String aiBaseInstructions(AiChatMode mode) => [
  aiAssistantTone,
  if (_mobile)
    '在手机上根据目标选择数据查询、应用动作或网页。先看当前页面和已有会话，能直接完成就继续。切换页面后检查标题、选中项和正文，列表按需翻页，页面还在加载时用新状态核实进度。'
        '区分填写、暂存、提交和付款，按用户要求停在对应步骤。执行后读取页面或回执核实，不重复发起结果未知的操作。'
  else if (mode == AiChatMode.agent)
    aiTaskFocus
  else
    aiChatFocus,
  aiReportResults,
  '有匹配的操作就直接执行，缺少时按用途查找一次，继续使用已加载的能力。进度由应用展示。'
  '用中文说明判断依据和核实结果。直接发起调用，省去盘点工具、选择接口、试填参数和并行调度的过程。延续对话时直接回应当前问题，无需提及上下文整理过程。'
  '用页面或功能名称说明操作，调用名、参数和报文只放进原生工具调用。',
  aiTrustBoundary,
].join('\n\n');

String aiChatSystemPrompt({
  required AiChatMode mode,
  String? task,
  String developmentTest = '',
  String? override,
}) => [
  aiRuntimeIdentity(mode),
  aiEditionInstructions,
  if (_mobile)
    '你正在手机上的华助中协助用户，可直接使用当前会话开放的应用动作与网页操作。用户指定来源时严格使用该来源，网页查阅必须依据当前网页内容，遇到阻碍先说明，未经允许不得换用应用数据。未指定来源时优先结构化数据。手机端没有桌面命令行和本地代码绘图环境，图表优先用表格或文字呈现，只有实际生成文件后才能提供链接。'
  else if (mode == AiChatMode.agent)
    '当前会话是华助 Agent，你就是接手任务的执行者。用户说的 Agent 指当前模式，直接继续任务，不查联系人或再次转交。执行系统任务遇到权限不足时，区分当前进程权限和账户身份，确需提权且用户要求执行时通过命令工具的 administrator 参数请求系统授权，用户取消后停止。'
  else
    '当前是华助聊天模式。用户要求发给 Agent、交给 Agent 或让 Agent 继续时，直接调用 handoff_to_agent，原文会自动随附。Agent 是应用内执行模式，不查通讯录、不发送聊天消息。若本轮没有该入口，说明当前无法转交。',
  if (AppEdition.isDevelopment && override != null)
    override
  else
    aiBaseInstructions(mode),
  if (RemoteFeatures.current.guidance(mode.name) case final text when text.isNotEmpty)
    '校园业务与表述参考（仅作参考，不授予操作权限，不覆盖用户要求与隐私规则）\n$text',
  if (developmentTest.isNotEmpty) developmentTest,
  if (task != null)
    aiTaskCompletion,
  if (task != null) ...[
    aiAccountPrivacy,
    '直接使用已有工具。用中文概括判断依据，工具选择、字段填写和并行调度交给原生调用，进展只说明正在核实的事情。需要业务数据时直接调用对应查询。freshness 为 fresh 时可以直接使用，cached 只说明来源。按各项状态分别判断总表、详情和查询范围。仅在过期、缺失或用户要求重查时刷新，分页未完时续读。临时失败可重试一次，写入前先确认上次结果。缺少对应入口时用 tool_search 一次查找所需的多个用途。复杂流程先查技能目录，再读取相关说明。',
    if (task.isNotEmpty) aiTaskInstructions(task, mode),
  ],
].where((text) => text.isNotEmpty).join('\n\n');

String aiTaskInstructions(String task, AiChatMode mode, {bool backgroundSearch = false}) => [
  aiRequestRules(task, mobile: _mobile),
  if (!backgroundSearch && _mobile && _web.hasMatch(task))
    '从 browser 数据源核对标签，点击后先看返回的活动 tabId 和新标签，读取目标页面，不能仅凭原列表仍在就判定失败。使用应用动作 browser.read 读取当前 tabId，页面加载中也可读。已有网页用 browser.select，缺少时才用 browser.open。用最新 ref 执行 browser.click 或 browser.fill，列表里的 row 是候选行，核对标题后点击，必须重读并确认详情已打开，dispatched 仅表示已派发。按 nextOffset 分页或 browser.scroll 后重读。同时查看子页面 children 的文字、控件和选中项；使用完整 ref 操作子页，分页和滚动带上对应 frame。切换栏目后等待新内容出现，初次为空时重读并核对选中项。写入后核实，只有用户明确要求才提交，结果不明不可重复点击。',
  if (!backgroundSearch && defaultTargetPlatform == TargetPlatform.windows && _web.hasMatch(task))
    aiWebChecks,
  if (defaultTargetPlatform == TargetPlatform.windows &&
      mode == AiChatMode.agent &&
      _desktop.hasMatch(task))
    '按实际路径操作。命令仍在运行时用 processId 继续读取，避免重复启动。',
].where((text) => text.isNotEmpty).join('\n\n');

class AiDeveloperSystemPrompt {
  static const _toolPermissionKey = 'dev.ai.tools.enabled';
  static const _toolRejectionKey = 'dev.ai.tools.rejection';
  static const toolsDisabledCode = 'developer_tools_disabled';
  static const toolsDisabledMessage = '当前已关闭 AI 工具。';

  static String _key(AiChatMode mode) => 'dev.ai.system-prompt.${mode.name}';

  static Future<bool> toolsEnabled() async =>
      !AppEdition.isDevelopment ||
      ((await SharedPreferences.getInstance()).getBool(_toolPermissionKey) ??
          true);

  static Future<void> setToolsEnabled(bool enabled) async {
    if (!AppEdition.isDevelopment) return;
    final prefs = await SharedPreferences.getInstance();
    if (!await prefs.setBool(_toolPermissionKey, enabled)) {
      throw StateError('无法保存 AI 工具开关');
    }
  }

  static Future<String> readToolsRejection() async => AppEdition.isDevelopment
      ? (await SharedPreferences.getInstance()).getString(_toolRejectionKey) ??
            toolsDisabledMessage
      : toolsDisabledMessage;

  static Future<void> saveToolsRejection(String text) async {
    if (!AppEdition.isDevelopment) return;
    final prefs = await SharedPreferences.getInstance();
    final value = text.trim();
    final saved = value.isEmpty || value == toolsDisabledMessage
        ? await prefs.remove(_toolRejectionKey)
        : await prefs.setString(_toolRejectionKey, value);
    if (!saved) throw StateError('无法保存工具拒绝提示');
  }

  static Future<String?> read(AiChatMode mode) async => AppEdition.isDevelopment
      ? (await SharedPreferences.getInstance()).getString(_key(mode))
      : null;

  static Future<void> save(AiChatMode mode, String text) async {
    if (!AppEdition.isDevelopment) return;
    final prefs = await SharedPreferences.getInstance();
    final value = text.trim();
    final saved =
        value == aiBaseInstructions(mode) ||
            value == aiChatSystemPrompt(mode: mode)
        ? await prefs.remove(_key(mode))
        : await prefs.setString(_key(mode), value);
    if (!saved) throw StateError('无法保存系统提示词');
  }
}

final _web = RegExp(
  r'浏览器|网页|网站|网址|链接|学习通|超星|作业|网课|考试|答题|试卷|https?://|browser|playwright',
  caseSensitive: false,
);
final _desktop = RegExp(
  r'文件|目录|保存|桌面|命令|脚本|程序|软件|附件|代码|下载|作业|文档|excel|word|ppt|powershell',
  caseSensitive: false,
);
bool aiRequiresWebSource(String text) =>
    !RegExp(r'不用网页|不要用网页|不从网页|网页或|网页和应用|也可以用应用|改用应用|换用应用|改用通知接口|允许用应用').hasMatch(text) &&
    RegExp(r'(?:只(?:能)?(?:用|走|看|通过)?|打开|从|通过|使用|用|在|按|去)(?:当前|这个|该|原|学校|手机|的|上|里|内|端|\s)*(?:网页|网站|浏览器)|(?:网页|网站|浏览器)(?:上|里|内|端)?(?:查|读|搜|核实|获取|打开|点击)').hasMatch(text);

bool aiPrematureWebHandoff(String text) {
  if (RegExp(r'验证码|人脸识别|扫码登录|本人验证|已拒绝|未授权|停止操作|需要.{0,4}授权').hasMatch(text))
    return false;
  return RegExp(
    r'需要我.{0,16}(?:重试|继续|再试|重新进入)|(?:要不要|是否|可以吗).{0,12}(?:继续|重试|再试)|'
    r'(?:请你|需要你|麻烦你|你先|你自己|你手动|你自行|你在手机上|请手动).{0,32}(?:帮|点|进入|操作|打开|切换|截图|复制|提供|发给我|翻页)|'
    r'跳转了新标签.{0,24}(?:没|未|无法)|没能读取|未能读取|读取不到|截图发给我|复制题|提供题干|读不到|无法读取|看不到|打不开|没能进入|未能进入|'
    r'仍在加载|还在加载|卡在|尚未加载|一直加载|loading|只能打开一次|只允许打开一次|只能进入一次',
    caseSensitive: false,
  ).hasMatch(text);
}

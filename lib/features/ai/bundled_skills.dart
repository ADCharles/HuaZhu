import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'chat_execution_mode.dart';
import 'ai_models.dart';
import 'mcp_client_config.dart';
import 'package:shared_preferences/shared_preferences.dart';

class BundledSkills {
  static const titles = <String, String>{
    'handbook': '学生手册、校规与文件检索',
    'physics': '物理实验计算',
    'coursework': '学习通作业核对、填写与暂存',
  };
  static const mcpGuide = mcpServerName;

  static Future<String> loadGuide(String resource) {
    if (resource != 'SKILL.md' && resource != 'references/mcp.md') {
      throw const AiToolException('invalid_arguments', '未找到该技能文档');
    }
    return rootBundle.loadString('skills/$mcpGuide/$resource');
  }

  static Map<String, String> available(AiChatMode mode, {bool mcp = false}) => {
    if (mcp) mcpGuide: '华助操作指南、校园服务、教务、通知和浏览器',
    for (final e in titles.entries)
      if (e.key != 'coursework' ||
          ((mcp || mode == AiChatMode.agent) &&
              defaultTargetPlatform == TargetPlatform.windows))
        e.key: e.value,
  };
  static const _key = 'ai.disabledSkills.v1';
  static Future<Set<String>> disabled() async =>
      ((await SharedPreferences.getInstance()).getStringList(_key) ??
              const <String>[])
          .toSet();
  static Future<List<String>> topics(AiChatMode mode) async {
    try {
      return visibleTopics(mode, await disabled());
    } on MissingPluginException {
      return const [];
    }
  }

  static List<String> visibleTopics(AiChatMode mode, Set<String> off) {
    return [
      for (final e in available(mode).entries)
        if (!off.contains(e.key)) e.value.split('、').first,
    ];
  }

  static Future<void> enable(String id, bool value) async {
    final set = await disabled();
    if (value) {
      set.remove(id);
    } else {
      set.add(id);
    }
    await saveDisabled(set);
  }

  static Future<void> saveDisabled(Set<String> set) async {
    if (!await (await SharedPreferences.getInstance()).setStringList(
      _key,
      set.toList(),
    ))
      throw StateError('保存失败');
  }

  static Future<String> load(String id, AiChatMode mode, {bool mcp = false}) async {
    if ((await disabled()).contains(id) || !available(mode, mcp: mcp).containsKey(id))
      throw const AiToolException('skill_unavailable', '当前模式没有此技能');
    return rootBundle.loadString('assets/ai/skills/$id/SKILL.md');
  }
}

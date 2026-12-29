import 'package:flutter/widgets.dart' show StringCharacters;

import 'chat_models.dart';

const localChatModels = ['离线助手', '复习卡片', '学习计划'];

String localReply({
  required List<AiChatEntry> entries,
  required int question,
  required int variation,
  required String model,
  required AiReasoningEffort effort,
  required int limit,
}) {
  final message = entries[question];
  var input = message.text.trim();
  if (input == '/help') {
    return '**对话指令**\n\n'
        '- `/new` 新建对话\n'
        '- `/model` 选择模型并调整上下文\n'
        '- `/stop` 停止生成\n'
        '- `/help` 查看指令\n\n'
        '输入学习主题生成计划，或按行粘贴「概念：释义」制作复习卡片。';
  }
  if (input.isEmpty && message.attachments.isNotEmpty) {
    final kb =
        message.attachments.fold<int>(0, (n, f) => n + f.byteLength) / 1024;
    return '这条消息附有 ${message.attachments.length} 个文件，共 ${kb.ceil()} KB。'
        '把笔记中的重点粘贴到对话里，就可以制作复习卡片。';
  }
  if (const ['你好', '您好', 'hi', 'hello', '你好！'].contains(input.toLowerCase())) {
    return variation.isEven
        ? '你好！今天想复习什么？可以试试「帮我安排英语复习计划」，也可以粘贴笔记整理成卡片。'
        : '你好！发来一个学习主题，或输入 `/help` 查看对话指令。';
  }
  final continuation = const ['继续', '再来一组', '换一组'].contains(input);
  if (continuation) {
    var remaining = limit - input.length;
    for (var i = question - 1; i >= 0 && remaining > 0; i--) {
      final entry = entries[i];
      remaining -= entry.text.length;
      if (remaining < 0) break;
      if (entry.kind == AiChatEntryKind.user &&
          entry.text.isNotEmpty &&
          !entry.text.startsWith('/') &&
          !const ['继续', '再来一组', '换一组'].contains(entry.text)) {
        input = entry.text;
        variation += (question - i) ~/ 2;
        break;
      }
    }
  }
  final notes = input
      .split(RegExp(r'[\r\n；;]+'))
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .take(40)
      .toList();
  if (notes.isEmpty) return '发来一个学习主题，试试制作一份复习计划。';
  String label(String text) => text.characters
      .take(64)
      .toString()
      .replaceAll(RegExp(r'[`<>\[\]!*_~|\\]'), '');
  final count = effort.index + 1;
  if (model == '复习卡片' ||
      (model == '离线助手' &&
          (input.contains('卡片') || notes.length > 1 || input.contains('：')))) {
    final cards = <String>[];
    for (var i = 0; i < notes.length && i < count; i++) {
      final note = notes[(i + variation) % notes.length];
      final split = note.indexOf(RegExp('[:：]'));
      final hasAnswer = split > 0 && split < note.length - 1;
      final term = label(hasAnswer ? note.substring(0, split) : note);
      final answer = hasAnswer ? label(note.substring(split + 1).trim()) : null;
      final question = switch (variation % 3) {
        0 => '如何解释「$term」？',
        1 => '举例说明「$term」的用法。',
        _ => '「$term」有哪些容易混淆的要点？',
      };
      cards.add(
        '**${i + 1}. $question**\n\n${answer == null ? '提示：先回忆定义，再写出一个例子。' : '笔记：$answer'}',
      );
    }
    return '**复习卡片**\n\n${cards.join('\n\n')}';
  }
  final topic = label(
    notes.first
        .replaceFirst(RegExp(r'^(帮我|请)?(制定|安排|做一份|生成)?(一下|一份)?'), '')
        .replaceFirst(RegExp(r'的?(复习|学习)?计划[。！!]*$'), '')
        .trim(),
  );
  final minutes = 10 + effort.index * 5;
  final steps = [
    '合上笔记，写下已经掌握的三个要点。',
    '对照教材，用自己的话重写最难理解的概念。',
    '选一道例题，遮住答案独立完成。',
    '核对解题过程，标出第一处出错的位置。',
    '给容易混淆的概念各举一个反例。',
    '把还没掌握的内容写成问题，留到明天自测。',
  ];
  return [
    '**${topic.isEmpty ? '今日复习' : topic} · $minutes 分钟学习计划**',
    for (var i = 0; i < count; i++)
      '${i + 1}. ${steps[(i + variation) % steps.length]}',
    '最后留 5 分钟，合上资料复述今天的收获。',
  ].join('\n\n');
}

import 'package:huazhu/widgets/ecjtu_text_context_menu.dart';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:huazhu/widgets/ecjtu_scrollbar.dart';
import 'package:flutter/services.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;

import '../../theme/source_han_fonts.dart';
import 'chat_activity_labels.dart';
import 'chat_search_results.dart';
import 'chat_models.dart';
import 'chat_ui_widgets.dart';
import 'chat_markdown_body.dart';
import 'chat_file_changes.dart';
import 'chat_command_view.dart';

bool _isProcessTool(AiChatEntry entry) => const {
  'run_powershell',
  'read_process',
  'write_process',
  'stop_process',
}.contains(entry.toolName);

String? aiChatToolCommand(AiChatEntry entry) {
  final command = aiChatCommandExecution(entry)?['command'];
  return command is String && command.isNotEmpty ? command : null;
}

bool isAiChatBrowserActivity(AiChatEntry entry) =>
    entry.kind == AiChatEntryKind.tool &&
    (entry.toolTarget == '应用内浏览器' ||
        entry.toolTarget == 'browser' ||
        entry.toolTarget == 'page.browser' ||
        (entry.toolTarget?.startsWith('browser.') ?? false) ||
        entry.toolName == 'huazhu_playwright_browser' ||
        (entry.toolName?.startsWith('browser_') ?? false));

String aiChatActivityName(AiChatEntry entry) =>
    entry.toolLabel ?? aiChatToolLabel(entry.toolName ?? '', entry.toolTarget);

String aiChatActivitySummary(AiChatEntry entry, {bool preview = false}) {
  if (entry.kind == AiChatEntryKind.tool) {
    final command = aiChatToolCommand(entry);
    final process = _isProcessTool(entry);
    final data = process
        ? (entry.result?['structuredContent'] ?? entry.result)
        : null;
    final status = process && entry.result?['preparing'] == true
        ? '准备调用'
        : entry.text.startsWith('等待授权')
        ? '等待确认'
        : entry.isPending || (data is Map && data['running'] == true)
        ? '执行中'
        : entry.isError
        ? '未完成'
        : '已执行';
    if (command != null) return '$status $command';
    if (entry.fileChanges.isNotEmpty && !entry.isError) {
      return '${entry.isPending ? '正在修改' : '已修改'} ${entry.fileChanges.map((e) => e.path.split(RegExp(r'[/\\]')).last).join('、')}';
    }
    if (status == '等待确认') return status;
    final name = aiChatActivityName(entry);
    if (entry.isError) {
      if (entry.text == '操作已中断') return '$name已中断';
      final text = entry.text
          .substring(0, entry.text.length.clamp(0, 240))
          .trimLeft();
      final detail = text.startsWith('{') || text.startsWith('[')
          ? ''
          : text.split('\n').first.trim();
      return detail.isEmpty ||
              detail == '操作未完成' ||
              detail == '操作失败' ||
              detail.startsWith('正在')
          ? '$name失败'
          : '$name失败 · $detail';
    }
    if (entry.text.startsWith('正在') &&
        (entry.toolName == null ||
            (entry.isPending &&
                (entry.toolTarget == null || entry.toolLabel != null)))) {
      return entry.text.split(' · ').first;
    }
    if (entry.isPending || status == '执行中') return '正在$name';
    return '$name完成';
  }
  String? latestLine;
  if ((entry.kind == AiChatEntryKind.reasoning &&
          (entry.isPending || preview)) ||
      ((entry.kind == AiChatEntryKind.progress ||
              entry.kind == AiChatEntryKind.assistant) &&
          preview)) {
    // Preview work stays bounded as a streamed reasoning entry grows.
    final tailStart = (entry.text.length - 1024).clamp(0, entry.text.length);
    final tail = entry.text.substring(tailStart);
    var end = tail.length;
    while (end > 0) {
      final start = tail.lastIndexOf('\n', end - 1) + 1;
      final line = tail.substring(start, end).trim();
      if (line.isNotEmpty) {
        latestLine = line.length > 240
            ? '…${line.substring(line.length - 240)}'
            : line;
        break;
      }
      end = start - 1;
    }
  }
  if (entry.kind == AiChatEntryKind.reasoning) {
    return (entry.isPending || preview) && latestLine != null
        ? latestLine
        : '思考过程';
  }
  if (entry.kind == AiChatEntryKind.progress ||
      entry.kind == AiChatEntryKind.assistant) {
    return preview && latestLine != null ? '处理进度 · $latestLine' : '处理进度';
  }
  final text = entry.text.length > 180
      ? entry.text.substring(0, 180)
      : entry.text;
  final feedback =
      text.trimLeft().startsWith('{') || text.trimLeft().startsWith('[')
      ? ''
      : text.trim().split('\n').first;
  return feedback.isNotEmpty ? feedback : (entry.isError ? '操作未完成' : '应用操作');
}

class AiChatActivityRow extends StatefulWidget {
  const AiChatActivityRow({
    super.key,
    required this.entry,
    this.onOpenLink,
    this.compact = false,
    this.repeatCount = 1,
    this.expanded,
    this.onExpansionChanged,
    this.showReasoningContent = true,
  });
  final AiChatEntry entry;
  final ValueChanged<Uri>? onOpenLink;
  final bool compact;
  final int repeatCount;
  final bool? expanded;
  final ValueChanged<bool>? onExpansionChanged;
  final bool showReasoningContent;

  @override
  State<AiChatActivityRow> createState() => _AiChatActivityRowState();
}

class _AiChatActivityRowState extends State<AiChatActivityRow> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final entry = widget.entry;
    final reasoning = entry.kind == AiChatEntryKind.reasoning;
    final progress =
        entry.kind == AiChatEntryKind.progress ||
        entry.kind == AiChatEntryKind.assistant;
    final colors = Theme.of(context).colorScheme;
    final color = entry.isError ? colors.error : colors.onSurfaceVariant;
    final expanded = widget.expanded ?? _expanded;
    final command = aiChatToolCommand(entry);
    final search = ChatSearchResults.fromEntry(entry);
    final failure = entry.kind == AiChatEntryKind.tool && entry.isError;
    final expandable =
        failure ||
        reasoning ||
        (!widget.compact &&
            (search != null || command != null ||
                (entry.links.isNotEmpty && widget.onOpenLink != null) ||
                (entry.fileChanges.isNotEmpty && widget.onOpenLink != null) ||
                (isAiChatBrowserActivity(entry) &&
                    !entry.isPending &&
                    entry.result != null)));
    if (progress) {
      return Padding(
        key: ValueKey('ai-intermediate-${entry.entryId}'),
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
        child: AiChatMarkdownBody(
          data: entry.text,
          streaming: entry.isPending,
          onTapLink: (_, href, _) {
            final uri = Uri.tryParse(href ?? '');
            if (uri != null && uri.hasScheme) widget.onOpenLink?.call(uri);
          },
        ),
      );
    }
    final nameOnly =
        (expanded && failure && command == null) ||
        (widget.compact &&
            !entry.isPending &&
            !failure &&
            entry.toolName != null);
    final summary = search != null
        ? ChatSearchResults.headline(search, entry.toolName)
        : expanded && reasoning
        ? '思考过程'
        : nameOnly
        ? aiChatActivityName(entry)
        : aiChatActivitySummary(entry);
    final label = reasoning
        ? '思考过程'
        : progress
        ? '处理进度'
        : '工具调用';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          container: true,
          excludeSemantics: true,
          button: expandable,
          expanded: expandable ? expanded : null,
          label: expandable ? '${expanded ? '收起' : '展开'}$label' : summary,
          value: expandable
              ? summary
              : widget.repeatCount > 1
              ? '${widget.repeatCount} 次'
              : null,
          child: Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(6),
            child: InkWell(
              key: const ValueKey('ai-activity-toggle'),
              borderRadius: BorderRadius.circular(6),
              onTap: !expandable
                  ? null
                  : () {
                      if (expanded) FocusScope.of(context).unfocus();
                      if (widget.expanded == null) {
                        setState(() => _expanded = !expanded);
                      }
                      widget.onExpansionChanged?.call(!expanded);
                    },
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 4),
                child: Row(
                  children: [
                    AiChatIcon(
                      failure
                          ? Icons.error_outline
                          : search != null
                          ? entry.toolName == 'search_images' ? Icons.image_search : Icons.search
                          : widget.compact && !entry.isPending
                          ? Icons.check
                          : isAiChatBrowserActivity(entry)
                          ? Icons.language
                          : reasoning
                          ? Icons.psychology_outlined
                          : progress
                          ? Icons.format_list_bulleted
                          : entry.fileChanges.isNotEmpty
                          ? Icons.edit_outlined
                          : command != null
                          ? Icons.terminal
                          : Icons.terminal_outlined,
                      size: 17,
                      color: color,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        key: const ValueKey('ai-activity-summary'),
                        summary,
                        maxLines: failure || widget.compact ? 2 : 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          fontFamily: sourceHanFamily,
                          color: color,
                        ),
                      ),
                    ),
                    if (entry.isPending) ...[
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 12,
                        height: 12,
                        child: CircularProgressIndicator(
                          strokeWidth: 1.4,
                          color: color,
                        ),
                      ),
                    ],
                    if (widget.repeatCount > 1)
                      Text(
                        ' ×${widget.repeatCount}',
                        style: TextStyle(color: color),
                      ),
                    if (!widget.compact && entry.elapsedMilliseconds != null &&
                        (search == null || entry.elapsedMilliseconds! >= 1000))
                      Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: Text(
                          '${entry.elapsedMilliseconds! ~/ 1000}s',
                          style: Theme.of(
                            context,
                          ).textTheme.bodySmall?.copyWith(color: color),
                        ),
                      ),
                    if (expandable) ...[
                      const SizedBox(width: 6),
                      AiChatIcon(
                        expanded ? Icons.expand_more : Icons.chevron_right,
                        size: 16,
                        color: color,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
        if (expandable &&
            expanded &&
            (!reasoning || widget.showReasoningContent))
          Padding(
            padding: const EdgeInsets.only(left: 29, top: 4, bottom: 8),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: widget.compact ? 96 : 260),
              child: widget.compact && failure
                  ? _ActivityText(
                      text: AiChatToolPresentation.fromEntry(entry).feedback,
                    )
                  : reasoning || progress
                  ? Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Flexible(child: _ActivityText(text: entry.text)),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: AiChatCompactAction(
                            tooltip: '复制内容',
                            icon: Icons.content_copy_outlined,
                            onPressed: () => Clipboard.setData(
                              ClipboardData(text: entry.text),
                            ),
                          ),
                        ),
                        if (entry.links.isNotEmpty) _links(entry),
                      ],
                    )
                  : entry.fileChanges.isNotEmpty &&
                        command == null &&
                        !failure &&
                        widget.onOpenLink != null
                  ? AiChatFileDiffPreview(
                      change: entry.fileChanges.first,
                      onOpenLink: widget.onOpenLink!,
                    )
                  : command != null
                  ? AiChatCommandView(entry: entry)
                  : search != null
                  ? ChatSearchResults(data: search, onOpenLink: widget.onOpenLink)
                  : AiChatToolResultView(
                      entry: entry,
                      trailing: [if (entry.links.isNotEmpty) _links(entry)],
                    ),
            ),
          ),
      ],
    );
  }

  Widget _links(AiChatEntry entry) => Wrap(
    spacing: 6,
    children: [
      if (widget.onOpenLink != null)
        for (final link in entry.links)
          AiChatLinkAction(
            title: link.title,
            uri: link.uri,
            onPressed: () => widget.onOpenLink!(link.uri),
          ),
    ],
  );
}

class AiChatToolPresentation {
  const AiChatToolPresentation({required this.data, required this.feedback});
  final Object? data;
  final String feedback;
  static final _cache = Expando<AiChatToolPresentation>();

  factory AiChatToolPresentation.fromEntry(AiChatEntry entry) {
    final cached = _cache[entry];
    if (cached != null) return cached;
    Object? decode(String text) {
      if (text.length > 65536) return null;
      try {
        return jsonDecode(text);
      } catch (_) {
        return null;
      }
    }

    final text = entry.text.trim();
    final encoded = text.startsWith('{') || text.startsWith('[');
    final data = _toolBusinessData(
      entry.result ?? (encoded ? decode(text) : null),
    );
    if (entry.isError) {
      final message = data is Map ? aiChatFailureMessage(data) : null;
      return _cache[entry] = AiChatToolPresentation(
        data: data is String ? null : data,
        feedback:
            message ??
            (data is String && data.trim().isNotEmpty
                ? data
                : !encoded && text.isNotEmpty
                ? text
                : '操作未完成'),
      );
    }
    String? message;
    if (!encoded && text.isNotEmpty) {
      message = text;
    } else if (data is Map && data['message'] is String) {
      message = data['message'] as String;
    } else if (data is String) {
      message = data;
    }
    if (isAiChatBrowserActivity(entry) &&
        (message == aiChatActivitySummary(entry) ||
            message == '操作已完成' ||
            message == '已取得网页操作结果' ||
            message == '已收到操作结果')) {
      message = null;
    }
    final bounded = message == null
        ? ''
        : message.substring(0, message.length.clamp(0, 500));
    final feedback =
        bounded
            .split('\n')
            .map((line) => line.trim())
            .where((line) => line.isNotEmpty)
            .firstOrNull ??
        '';
    return _cache[entry] = AiChatToolPresentation(
      data: data is String ||
              const {'huazhu_list_actions', 'tool_search'}.contains(entry.toolName)
          ? null
          : data,
      feedback: feedback.length > 160
          ? '${feedback.substring(0, 160)}…'
          : feedback,
    );
  }
}

Object? _toolBusinessData(Object? value, [int depth = 0]) {
  if (depth > 4) return null;
  if (value is! Map) return value;
  if (value['structuredContent'] case final Object data) {
    return _toolBusinessData(data, depth + 1);
  }
  if (value.containsKey('jsonrpc') && value.containsKey('result')) {
    return _toolBusinessData(value['result'], depth + 1);
  }
  if (value['content'] case final List blocks) {
    if (blocks
        .take(8)
        .every((block) => block is Map && block['type'] is String)) {
      final messages = <String>[];
      for (final block in blocks.take(8).whereType<Map>()) {
        if (block['type'] != 'text' || block['text'] is! String) continue;
        final text = block['text'] as String;
        try {
          if (text.length > 65536) continue;
          final decoded = jsonDecode(text);
          if (decoded is Map || decoded is List) {
            return _toolBusinessData(decoded, depth + 1);
          }
        } catch (_) {}
        if (!text.trimLeft().startsWith('{') &&
            !text.trimLeft().startsWith('[')) {
          messages.add(text);
        }
      }
      return messages.join('\n');
    }
  }
  if (value['queries'] case final List queries) {
    final data = queries
        .whereType<Map>()
        .where(
          (query) =>
              query['records'] is List ||
              query['pages'] is List ||
              query['text'] is String,
        )
        .lastOrNull;
    if (data != null) return data;
  }
  return value;
}

const _technicalToolFields = {
  'content',
  'structuredContent',
  'jsonrpc',
  'isError',
  '_meta',
  'meta',
  'debug',
  'diagnostics',
  'trace',
  'traceId',
  'stack',
  'stackTrace',
  'logs',
  'links',
  'requestId',
  'toolCallId',
  'arguments',
  'inputSchema',
  'outputSchema',
  'schema',
  'revision',
  'rootId',
  'controlId',
  'actionId',
  'accountId',
  'apiKey',
  'authorization',
  'headers',
  'cookies',
  'token',
  'raw',
  'rawResponse',
  'code',
  'id',
  'actions',
  'categories',
  'category',
  'source',
  'queries',
  'discoverActions',
  'section',
  'kind',
  'parameters',
  'units',
  'constants',
};

const _toolFieldLabels = <String, String>{
  'data': '数据',
  'result': '结果',
  'summary': '概况',
  'statistics': '统计',
  'courses': '课程',
  'schedule': '课表',
  'entries': '记录',
  'items': '条目',
  'scores': '成绩',
  'records': '记录',
  'actions': '功能目录',
  'categories': '分类',
  'experiments': '实验',
  'parameters': '参数',
  'units': '单位',
  'constants': '常量',
  'name': '名称',
  'title': '标题',
  'label': '名称',
  'description': '说明',
  'courseName': '课程',
  'course': '课程',
  'courseCode': '课程代码',
  'semester': '学期',
  'term': '学期',
  'score': '分数',
  'grade': '成绩',
  'credit': '学分',
  'credits': '学分',
  'gpa': 'GPA',
  'averageScore': '平均分',
  'weightedAverage': '加权平均',
  'totalCredits': '总学分',
  'teacher': '教师',
  'teacherName': '教师',
  'date': '日期',
  'fromDate': '开始日期',
  'toDate': '结束日期',
  'noClassDates': '确认无课日期',
  'missingCalendarDates': '未核实日期',
  'classCount': '课程安排数',
  'week': '教学周',
  'weekday': '星期',
  'dayOfWeek': '星期',
  'period': '节次',
  'periods': '节次',
  'startTime': '开始时间',
  'endTime': '结束时间',
  'time': '时间',
  'startPeriod': '开始节次',
  'endPeriod': '结束节次',
  'classroom': '教室',
  'location': '地点',
  'building': '楼栋',
  'room': '房间',
  'status': '状态',
  'count': '数量',
  'total': '总计',
  'value': '数值',
  'unit': '单位',
  'message': '说明',
  'error': '错误',
  'category': '分类',
  'source': '数据来源',
  'updatedAt': '更新时间',
  'cachedAt': '缓存时间',
  'cached': '已有缓存',
  'available': '可用',
  'success': '成功',
  'opened': '已打开',
  'balance': '余额',
  'electricity': '电量',
  'notes': '备注',
  'text': '正文',
  'pageNumber': '页码',
  'pageCount': '页数',
  'size': '大小',
  'path': '路径',
  'type': '类型',
  'seats': '座位数',
};

String _toolLabel(String key) =>
    _toolFieldLabels[key] ?? key.replaceAll('_', ' ');
bool _toolVisibleField(Object? key) =>
    key is String &&
    (_toolFieldLabels.containsKey(key) ||
        RegExp(r'[\u4e00-\u9fff]').hasMatch(key)) &&
    !key.startsWith('_') &&
    !_technicalToolFields.contains(key) &&
    !RegExp(
      r'(debug|stacktrace|secret|password|credential)',
      caseSensitive: false,
    ).hasMatch(key);

String _toolValue(Object? value, [int depth = 0]) {
  if (depth > 3) return '—';
  if (value == null) return '—';
  if (value is bool) return value ? '是' : '否';
  if (value is Map) {
    final label =
        value['name'] ?? value['title'] ?? value['label'] ?? value['message'];
    return label == null ? '—' : _toolValue(label, depth + 1);
  }
  if (value is List) {
    return value.take(12).map((item) => _toolValue(item, depth + 1)).join('、');
  }
  final text = value.toString();
  if (text.trimLeft().startsWith('{') || text.trimLeft().startsWith('[')) {
    return '—';
  }
  return text.length > 800 ? '${text.substring(0, 800)}…' : text;
}

class AiChatToolResultView extends StatefulWidget {
  const AiChatToolResultView({
    super.key,
    required this.entry,
    this.leading = const [],
    this.trailing = const [],
  });
  final AiChatEntry entry;
  final List<Widget> leading;
  final List<Widget> trailing;

  @override
  State<AiChatToolResultView> createState() => _AiChatToolResultViewState();
}

enum _ToolDetailKind { feedback, title, scalar, text, table }

class _ToolDetail {
  const _ToolDetail(this.kind, this.value, [this.label]);
  final _ToolDetailKind kind;
  final Object? value;
  final String? label;
}

class _AiChatToolResultViewState extends State<AiChatToolResultView> {
  late AiChatToolPresentation _result;
  late List<_ToolDetail> _details;
  final _scroll = ScrollController();
  final _tablePages = <int, int>{};

  @override
  void initState() {
    super.initState();
    _readResult();
  }

  @override
  void didUpdateWidget(AiChatToolResultView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.entry, widget.entry)) _readResult();
  }

  void _readResult() {
    final result = AiChatToolPresentation.fromEntry(widget.entry);
    _result = result;
    _tablePages.clear();
    _details = [
      if (result.feedback.isNotEmpty)
        _ToolDetail(_ToolDetailKind.feedback, result.feedback),
      if (widget.entry.elapsedMilliseconds != null && !widget.entry.isPending)
        _ToolDetail(
          _ToolDetailKind.scalar,
          '${(widget.entry.elapsedMilliseconds! / 1000).toStringAsFixed(1)}s',
          '耗时',
        ),
    ];
    if (const {
          'run_powershell',
          'read_process',
          'write_process',
          'stop_process',
        }.contains(widget.entry.toolName) &&
        result.data is Map) {
      final execution = (result.data as Map)['execution'];
      if (execution is Map) {
        for (final field in const {
          'shell': 'Shell',
          'executable': '程序',
          'directory': '工作目录',
          'command': '命令',
          'text': '输出',
          'error': '错误输出',
          'exitCode': '退出码',
        }.entries) {
          final value = execution[field.key];
          if (value == null || value.toString().isEmpty) continue;
          _details.add(_ToolDetail(_ToolDetailKind.title, null, field.value));
          _details.add(_ToolDetail(_ToolDetailKind.text, value));
        }
        return;
      }
    }
    var budget = 32;
    void sections(Object? value, int depth) {
      if (depth > 3 || value == null || budget-- <= 0) return;
      if (value is List) {
        _details.add(
          value.isEmpty
              ? const _ToolDetail(_ToolDetailKind.text, '暂无条目')
              : _ToolDetail(
                  value.take(10).any((item) => item is Map)
                      ? _ToolDetailKind.table
                      : _ToolDetailKind.text,
                  value,
                ),
        );
        return;
      }
      if (value is! Map) {
        _details.add(_ToolDetail(_ToolDetailKind.text, value));
        return;
      }
      final fields = value.entries
          .take(64)
          .where(
            (field) =>
                _toolVisibleField(field.key) &&
                field.key != 'message' &&
                field.key != 'error',
          )
          .toList();
      for (final field
          in fields
              .where((field) => field.value is! Map && field.value is! List)
              .take(24)) {
        _details.add(
          _ToolDetail(
            _ToolDetailKind.scalar,
            field.value,
            _toolLabel(field.key as String),
          ),
        );
      }
      for (final field
          in fields
              .where((field) => field.value is Map || field.value is List)
              .take(12)) {
        _details.add(
          _ToolDetail(
            _ToolDetailKind.title,
            null,
            _toolLabel(field.key as String),
          ),
        );
        sections(field.value, depth + 1);
      }
    }

    sections(result.data, 0);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Widget _detail(BuildContext context, int index) {
    final detail = _details[index];
    final theme = Theme.of(context);
    final style = theme.textTheme.bodySmall?.copyWith(height: 1.5);
    return switch (detail.kind) {
      _ToolDetailKind.feedback => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: SelectionArea(
          contextMenuBuilder: buildEcjtuPlatformSelectionContextMenu,
          child: Text(_result.feedback, style: style),
        ),
      ),
      _ToolDetailKind.title => Padding(
        padding: const EdgeInsets.only(top: 10, bottom: 6),
        child: Text(
          detail.label!,
          style: theme.textTheme.labelMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      _ToolDetailKind.scalar => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 112,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(0, 4, 8, 4),
              child: Text(
                detail.label!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: SelectionArea(
                contextMenuBuilder: buildEcjtuPlatformSelectionContextMenu,
                child: Text(_toolValue(detail.value), style: style),
              ),
            ),
          ),
        ],
      ),
      _ToolDetailKind.text => SelectionArea(
        contextMenuBuilder: buildEcjtuPlatformSelectionContextMenu,
        child: Text(_toolValue(detail.value), style: style),
      ),
      _ToolDetailKind.table => _ToolResultTable(
        key: ValueKey(index),
        rows: detail.value as List,
        initialPage: _tablePages[index] ?? 0,
        onPageChanged: (page) => _tablePages[index] = page,
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final count =
        widget.leading.length + _details.length + widget.trailing.length;
    Widget item(int index) {
      if (index < widget.leading.length) return widget.leading[index];
      index -= widget.leading.length;
      if (index < _details.length) return _detail(context, index);
      return widget.trailing[index - _details.length];
    }

    // Shrink-wrap only small bounded results. Long detail trees must receive a
    // finite viewport rather than lay out every selectable field in a Column.
    if (count <= 8) {
      return SingleChildScrollView(
        controller: _scroll,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [for (var i = 0; i < count; i++) item(i)],
        ),
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) => SizedBox(
        height: constraints.hasBoundedHeight
            ? constraints.maxHeight.clamp(0, 260)
            : 260,
        child: ListView.builder(
          key: const ValueKey('ai-tool-detail-list'),
          controller: _scroll,
          primary: false,
          padding: EdgeInsets.zero,
          scrollCacheExtent: const ScrollCacheExtent.pixels(0),
          addAutomaticKeepAlives: false,
          itemCount: count,
          itemBuilder: (_, index) => item(index),
        ),
      ),
    );
  }
}

class _ToolResultTable extends StatefulWidget {
  const _ToolResultTable({
    super.key,
    required this.rows,
    this.initialPage = 0,
    this.onPageChanged,
  });
  final List rows;
  final int initialPage;
  final ValueChanged<int>? onPageChanged;
  @override
  State<_ToolResultTable> createState() => _ToolResultTableState();
}

class _ToolResultTableState extends State<_ToolResultTable> {
  late int _page = widget.initialPage;
  final _scroll = ScrollController();
  void _changePage(int page) {
    setState(() => _page = page);
    widget.onPageChanged?.call(page);
  }

  @override
  void didUpdateWidget(_ToolResultTable oldWidget) {
    super.didUpdateWidget(oldWidget);
    _page = _page.clamp(
      0,
      ((widget.rows.length - 1) / 10).floor().clamp(0, 100000),
    );
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final keys = <String>{
      for (
        var i = _page * 10;
        i < widget.rows.length && i < (_page + 1) * 10;
        i++
      )
        if (widget.rows[i] case final Map row)
          for (final key in row.keys.take(64))
            if (_toolVisibleField(key)) key as String,
    };
    final columns = [
      for (final key in [
        'courseName',
        'name',
        'title',
        'label',
        'date',
        'semester',
        'score',
        'grade',
        'credit',
        'credits',
        'gpa',
        'startTime',
        'endTime',
        'classroom',
        'location',
        'status',
        'description',
      ])
        if (keys.contains(key)) key,
      ...keys.where(
        (key) => !const [
          'courseName',
          'name',
          'title',
          'label',
          'date',
          'semester',
          'score',
          'grade',
          'credit',
          'credits',
          'gpa',
          'startTime',
          'endTime',
          'classroom',
          'location',
          'status',
          'description',
        ].contains(key),
      ),
    ].take(8).toList();
    if (columns.isEmpty) return const SizedBox.shrink();
    final colors = Theme.of(context).colorScheme;
    Widget cell(String text, {bool header = false}) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      child: Text(
        text,
        maxLines: header ? 2 : 3,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
          height: 1.45,
          fontWeight: header ? FontWeight.w600 : null,
        ),
      ),
    );
    final width = columns.fold<double>(
      0,
      (sum, key) =>
          sum +
          ([
                'score',
                'grade',
                'credit',
                'credits',
                'gpa',
                'status',
                'count',
              ].contains(key)
              ? 90
              : 160),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Builder(
          builder: (context) {
            final content = SingleChildScrollView(
              controller: _scroll,
              scrollDirection: Axis.horizontal,
              child: SizedBox(
                width: width,
                child: Table(
                  border: TableBorder.all(
                    color: colors.outlineVariant.withValues(alpha: .6),
                  ),
                  columnWidths: {
                    for (var index = 0; index < columns.length; index++)
                      index: FixedColumnWidth(
                        [
                              'score',
                              'grade',
                              'credit',
                              'credits',
                              'gpa',
                              'status',
                              'count',
                            ].contains(columns[index])
                            ? 90
                            : 160,
                      ),
                  },
                  defaultVerticalAlignment: TableCellVerticalAlignment.middle,
                  children: [
                    TableRow(
                      decoration: BoxDecoration(
                        color: colors.surfaceContainerLow,
                      ),
                      children: [
                        for (final key in columns)
                          cell(_toolLabel(key), header: true),
                      ],
                    ),
                    for (
                      var i = _page * 10;
                      i < widget.rows.length && i < (_page + 1) * 10;
                      i++
                    )
                      if (widget.rows[i] case final Map row)
                        TableRow(
                          children: [
                            for (final key in columns)
                              cell(_toolValue(row[key])),
                          ],
                        ),
                  ],
                ),
              ),
            );
            final platform = Theme.of(context).platform;
            if (platform == TargetPlatform.android ||
                platform == TargetPlatform.iOS) {
              return ScrollConfiguration(
                behavior: ScrollConfiguration.of(
                  context,
                ).copyWith(scrollbars: false),
                child: content,
              );
            }
            return EcjtuScrollbar(
              controller: _scroll,
              thumbVisibility: true,
              child: content,
            );
          },
        ),
        if (widget.rows.length > 10)
          Row(
            children: [
              Expanded(
                child: Text(
                  '${_page + 1} / ${(widget.rows.length / 10).ceil()} · 共 ${widget.rows.length} 项',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
              AiChatCompactAction(
                tooltip: '上一页',
                icon: Icons.chevron_left,
                onPressed: _page == 0 ? null : () => _changePage(_page - 1),
              ),
              AiChatCompactAction(
                tooltip: '下一页',
                icon: Icons.chevron_right,
                onPressed: (_page + 1) * 10 >= widget.rows.length
                    ? null
                    : () => _changePage(_page + 1),
              ),
            ],
          ),
      ],
    );
  }
}

class _ActivityText extends StatefulWidget {
  const _ActivityText({required this.text});
  final String text;
  @override
  State<_ActivityText> createState() => _ActivityTextState();
}

class _ActivityTextState extends State<_ActivityText> {
  final _scroll = ScrollController();
  final _chunks = <int, ({String text, Widget child})>{};

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Keep unchanged streamed blocks mounted without laying out the entire transcript.
    const blockSize = 6000;
    int boundary(int offset) {
      final end = offset.clamp(0, widget.text.length);
      if (end > 0 && end < widget.text.length) {
        final code = widget.text.codeUnitAt(end - 1);
        if (code >= 0xD800 && code <= 0xDBFF) return end - 1;
      }
      return end;
    }

    _chunks.removeWhere((index, _) => index * blockSize >= widget.text.length);
    return Builder(
      builder: (context) {
        final content = ListView.builder(
          key: const ValueKey('ai-reasoning-text'),
          controller: _scroll,
          primary: false,
          shrinkWrap: true,
          padding: EdgeInsets.zero,
          scrollCacheExtent: const ScrollCacheExtent.pixels(0),
          itemCount: (widget.text.length / blockSize).ceil(),
          itemBuilder: (_, index) {
            final text = widget.text.substring(
              boundary(index * blockSize),
              boundary((index + 1) * blockSize),
            );
            final cached = _chunks[index];
            if (cached != null && cached.text == text) return cached.child;
            final child = SelectionArea(
              contextMenuBuilder: buildEcjtuPlatformSelectionContextMenu,
              child: Text(
                text,

                style: const TextStyle(
                  fontFamily: sourceHanFamily,
                  fontSize: 13,
                  height: 1.5,
                ),
              ),
            );
            if (_chunks.length >= 16) _chunks.remove(_chunks.keys.first);
            _chunks[index] = (text: text, child: child);
            return child;
          },
        );
        final platform = Theme.of(context).platform;
        if (platform == TargetPlatform.android ||
            platform == TargetPlatform.iOS) {
          return ScrollConfiguration(
            behavior: ScrollConfiguration.of(
              context,
            ).copyWith(scrollbars: false),
            child: content,
          );
        }
        return EcjtuScrollbar(controller: _scroll, child: content);
      },
    );
  }
}

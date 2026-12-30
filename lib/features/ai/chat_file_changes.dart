import 'package:huazhu/widgets/ecjtu_text_context_menu.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import '../../theme/ecjtu_control_palette.dart';
import 'package:diff_match_patch/diff_match_patch.dart';
import 'package:path/path.dart' as p;
import '../../widgets/ecjtu_widgets.dart';
import 'chat_models.dart';
import 'chat_ui_widgets.dart';
import 'file_change.dart';

Future<List<AiFileChange>> aiAggregateFileChanges(
  List<AiFileChange> changes,
) async {
  final grouped = <String, AiFileChange>{};
  final created = <String>{};
  for (final change in changes) {
    final key = change.path.toLowerCase();
    final first =
        grouped.remove(change.previousPath?.toLowerCase() ?? key) ??
        grouped[key];
    if (first == null && change.operation == 'create') created.add(key);
    if (change.previousPath case final previous?) {
      if (created.remove(previous.toLowerCase())) created.add(key);
    }
    grouped[key] = first == null
        ? change
        : AiFileChange(
            path: change.path,
            operation: change.operation == 'delete'
                ? 'delete'
                : first.operation == 'delete'
                ? 'edit'
                : first.operation,
            previousPath: first.previousPath ?? change.previousPath,
            before: first.before,
            after: change.after,
            source: change.source,
          );
  }
  final result = <AiFileChange>[];
  for (final change in grouped.values) {
    if (change.operation == 'delete' &&
        created.contains(change.path.toLowerCase()))
      continue;
    if (change.before != null &&
        change.after != null &&
        change.before == change.after &&
        change.previousPath == null)
      continue;
    result.add(
      await AiFileChange.compare(
        path: change.path,
        operation: change.operation,
        previousPath: change.previousPath,
        before: change.before,
        after: change.after,
        source: change.source,
      ),
    );
  }
  return result;
}

class AiChatFileChangesBar extends StatefulWidget {
  const AiChatFileChangesBar({
    super.key,
    required this.entries,
    required this.onOpenLink,
  });
  final List<AiChatEntry> entries;
  final ValueChanged<Uri> onOpenLink;
  @override
  State<AiChatFileChangesBar> createState() => _AiChatFileChangesBarState();
}

class _AiChatFileChangesBarState extends State<AiChatFileChangesBar> {
  List<AiFileChange> _raw = [], _changes = [];
  int _revision = 0;
  bool _open = false;
  final _expanded = <String>{};
  final _diffs = <String, List<AiFileDiffLine>>{};
  @override
  void initState() {
    super.initState();
    _update();
  }

  @override
  void didUpdateWidget(AiChatFileChangesBar old) {
    super.didUpdateWidget(old);
    if (!identical(old.entries, widget.entries)) _update();
  }

  void _update() {
    final next = [for (final entry in widget.entries) ...entry.fileChanges];
    if (next.length == _raw.length &&
        List.generate(
          next.length,
          (i) => identical(next[i], _raw[i]),
        ).every((e) => e))
      return;
    _raw = next;
    final revision = ++_revision;
    unawaited(() async {
      final changes = await aiAggregateFileChanges(next);
      if (!mounted || revision != _revision) return;
      setState(() {
        _changes = changes;
        _diffs.clear();
        _expanded.clear();
      });
    }());
  }

  Future<void> _expand(AiFileChange change) async {
    if (_expanded.remove(change.path)) {
      setState(() {});
      return;
    }
    final revision = _revision;
    if (change.before != null && change.after != null) {
      final lines = await aiFileDiffAsync(change.before!, change.after!);
      if (!mounted || revision != _revision) return;
      _diffs[change.path] = lines;
    }
    if (mounted) setState(() => _expanded.add(change.path));
  }

  @override
  Widget build(BuildContext context) {
    if (_changes.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context), colors = Theme.of(context).colorScheme;
    final added = _changes.fold(0, (n, e) => n + (e.added ?? 0));
    final removed = _changes.fold(0, (n, e) => n + (e.removed ?? 0));
    final rows = <WidgetBuilder>[];
    if (_open)
      for (final change in _changes) {
        rows.add(
          (context) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: AiChatCompactAction(
                      tooltip: change.path,
                      label: p.windows.basename(change.path),
                      icon: Icons.edit_outlined,
                      trailingIcon: _expanded.contains(change.path)
                          ? Icons.expand_more
                          : Icons.chevron_right,
                      onPressed: () => unawaited(_expand(change)),
                      showTooltip: false,
                    ),
                  ),
                  if (change.added != null || change.removed != null)
                    _Counts(
                      added: change.added ?? 0,
                      removed: change.removed ?? 0,
                    ),
                  if (change.operation != 'delete')
                    AiChatCompactAction(
                      tooltip: '打开文件',
                      icon: Icons.open_in_new,
                      onPressed: () => widget.onOpenLink(
                        Uri.file(change.path, windows: true),
                      ),
                    ),
                ],
              ),
              if (_expanded.contains(change.path))
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 2, 8, 6),
                  child: SelectableText(
                    change.previousPath == null
                        ? change.path
                        : '${change.previousPath}\n→ ${change.path}',
                    style: theme.textTheme.bodySmall,

                    contextMenuBuilder: buildEcjtuPlatformTextContextMenu,
                  ),
                ),
            ],
          ),
        );
        if (!_expanded.contains(change.path)) continue;
        final lines = _diffs[change.path];
        if (lines == null) {
          rows.add(
            (_) => Padding(
              padding: const EdgeInsets.all(8),
              child: Text(
                change.operation == 'move' ? '文件已移动' : '此文件不提供文本差异预览',
                style: theme.textTheme.bodySmall,
              ),
            ),
          );
        } else
          for (final line in lines) {
            rows.add((_) => AiChatDiffLine(line: line));
          }
      }
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 2, 16, 4),
      child: Align(
        alignment: Alignment.bottomCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: aiChatReadingWidth - 32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_open)
                Container(
                  margin: const EdgeInsets.only(bottom: 6),
                  decoration: BoxDecoration(
                    color: colors.surface,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: colors.outlineVariant),
                  ),
                  constraints: BoxConstraints(
                    maxHeight: (MediaQuery.sizeOf(context).height * .38).clamp(
                      120,
                      360,
                    ),
                  ),
                  child: ListView.builder(
                    primary: false,
                    shrinkWrap: true,
                    itemCount: rows.length,
                    padding: const EdgeInsets.all(8),
                    itemBuilder: (c, i) => rows[i](c),
                  ),
                ),
              EcjtuDialogAction(
                label: '${_changes.length} 个文件已修改',
                onPressed: () => setState(() => _open = !_open),
                content: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('${_changes.length} 个文件已修改'),
                    const SizedBox(width: 10),
                    if (added > 0 || removed > 0)
                      _Counts(added: added, removed: removed),
                    const SizedBox(width: 6),
                    AiChatIcon(
                      _open ? Icons.expand_more : Icons.chevron_right,
                      size: 14,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Counts extends StatelessWidget {
  const _Counts({required this.added, required this.removed});
  final int added, removed;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        '+$added',
        style: TextStyle(
          color:
              EcjtuControlPalette.maybeOf(context)?.success ??
              const Color(0xFF2B9167),
          fontSize: 12,
        ),
      ),
      const SizedBox(width: 6),
      Text(
        '-$removed',
        style: TextStyle(
          color: Theme.of(context).colorScheme.error,
          fontSize: 12,
        ),
      ),
    ],
  );
}

class AiChatDiffLine extends StatelessWidget {
  const AiChatDiffLine({super.key, required this.line});
  final AiFileDiffLine line;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final color = line.operation == DIFF_INSERT
        ? EcjtuControlPalette.maybeOf(context)?.success ??
              const Color(0xFF2B9167)
        : line.operation == DIFF_DELETE
        ? colors.error
        : colors.onSurfaceVariant;
    return ColoredBox(
      color: line.operation == DIFF_EQUAL
          ? Colors.transparent
          : color.withValues(alpha: .09),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 30,
              child: Text(
                '${line.oldLine ?? ''}',
                style: TextStyle(color: colors.onSurfaceVariant, fontSize: 11),
              ),
            ),
            SizedBox(
              width: 30,
              child: Text(
                '${line.newLine ?? ''}',
                style: TextStyle(color: colors.onSurfaceVariant, fontSize: 11),
              ),
            ),
            SizedBox(
              width: 16,
              child: Text(
                line.operation == DIFF_INSERT
                    ? '+'
                    : line.operation == DIFF_DELETE
                    ? '−'
                    : '',
                style: TextStyle(color: color),
              ),
            ),
            Expanded(
              child: SelectableText(
                line.text,
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(height: 1.45),

                contextMenuBuilder: buildEcjtuPlatformTextContextMenu,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class AiChatFileDiffPreview extends StatefulWidget {
  const AiChatFileDiffPreview({
    super.key,
    required this.change,
    required this.onOpenLink,
  });
  final AiFileChange change;
  final ValueChanged<Uri> onOpenLink;
  @override
  State<AiChatFileDiffPreview> createState() => _AiChatFileDiffPreviewState();
}

class _AiChatFileDiffPreviewState extends State<AiChatFileDiffPreview> {
  late Future<List<AiFileDiffLine>> _lines;
  void _load() {
    final change = widget.change;
    _lines = change.before != null && change.after != null
        ? aiFileDiffAsync(change.before!, change.after!)
        : Future.value([]);
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(AiChatFileDiffPreview old) {
    super.didUpdateWidget(old);
    if (!identical(old.change, widget.change)) _load();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<AiFileDiffLine>>(
    future: _lines,
    builder: (context, snapshot) {
      final lines = snapshot.data ?? const <AiFileDiffLine>[];
      return ListView.builder(
        primary: false,
        shrinkWrap: true,
        itemCount: lines.length + 1,
        itemBuilder: (context, index) => index == 0
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SelectableText(
                    widget.change.path,
                    style: Theme.of(context).textTheme.bodySmall,

                    contextMenuBuilder: buildEcjtuPlatformTextContextMenu,
                  ),
                  if (widget.change.operation != 'delete')
                    AiChatCompactAction(
                      label: '打开文件',
                      tooltip: '打开文件',
                      icon: Icons.open_in_new,
                      onPressed: () => widget.onOpenLink(
                        Uri.file(widget.change.path, windows: true),
                      ),
                    ),
                ],
              )
            : AiChatDiffLine(line: lines[index - 1]),
      );
    },
  );
}

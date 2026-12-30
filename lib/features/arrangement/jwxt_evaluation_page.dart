import 'package:flutter/material.dart';

import '../../theme/ecjtu_theme.dart';
import '../../widgets/ecjtu_back_gesture.dart';
import '../../widgets/ecjtu_ink_center.dart';
import '../../widgets/ecjtu_text_context_menu.dart';
import '../../widgets/ecjtu_text_field.dart';
import '../../widgets/ecjtu_widgets.dart';
import '../workbench/smart_work_widgets.dart';
import 'jwxt_evaluation_client.dart';

const kJwxtToolEvaluation = 9;

class _EvaluationAction extends StatelessWidget {
  const _EvaluationAction({
    required this.label,
    required this.onPressed,
    this.busy = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool busy;

  @override
  Widget build(BuildContext context) => EcjtuDialogAction(
    label: label,
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
    onPressed: onPressed,
    busy: busy,
  );
}

class ScoreEvaluationNotice extends StatelessWidget {
  const ScoreEvaluationNotice({
    super.key,
    required this.message,
    this.availability,
    this.reserveActionSpace = false,
    this.readingScores = false,
    this.onEvaluate,
    this.onDetails,
  });

  final String message;
  final JwxtEvaluationAvailability? availability;
  final bool reserveActionSpace;
  final bool readingScores;
  final VoidCallback? onEvaluate, onDetails;

  @override
  Widget build(BuildContext context) {
    final label = switch (availability) {
      JwxtEvaluationAvailability.pending => '去评教',
      JwxtEvaluationAvailability.completed => '查看评教',
      _ => null,
    };
    final action = label == null || onEvaluate == null
        ? null
        : EcjtuDialogAction(
            label: label,
            minimumSize: const Size(0, 32),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            content: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(label),
                const SizedBox(width: 4),
                SizedBox(
                  width: 14,
                  child: Center(
                    child: RotatedBox(
                      quarterTurns:
                          Directionality.of(context) == TextDirection.rtl
                          ? 1
                          : 3,
                      child: const EcjtuChevronGlyph(),
                    ),
                  ),
                ),
              ],
            ),
            onPressed: onEvaluate,
          );
    if (reserveActionSpace) {
      final fontSize = EcjtuMetrics.fontCaptionFor(MediaQuery.sizeOf(context));
      final scaled = MediaQuery.textScalerOf(context).scale(fontSize);
      return EcjtuCard(
        child: Row(
          children: [
            Flexible(child: Text(message)),
            const SizedBox(width: 8),
            SizedBox(
              width: scaled * 4 + 42,
              height: (scaled + 16).clamp(34.0, double.infinity),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: action,
              ),
            ),
          ],
        ),
      );
    }
    return EcjtuCard(
      child: Wrap(
        spacing: 12,
        runSpacing: 10,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(message),
          ?action,
          if (onDetails != null)
            EcjtuDialogAction(label: '成绩详情', onPressed: onDetails),
          if (readingScores) const SmartWorkLoadingText(message: '正在读取成绩'),
        ],
      ),
    );
  }
}

class _EvaluationComment extends StatefulWidget {
  const _EvaluationComment({
    super.key,
    required this.label,
    required this.onChanged,
    this.initialText = '',
    this.enabled = true,
    this.trailing,
  });

  final String label, initialText;
  final ValueChanged<String> onChanged;
  final bool enabled;
  final Widget? trailing;

  @override
  State<_EvaluationComment> createState() => _EvaluationCommentState();
}

class _EvaluationCommentState extends State<_EvaluationComment>
    with WidgetsBindingObserver {
  late final _controller = TextEditingController(text: widget.initialText);
  final _focus = FocusNode();
  final _field = GlobalKey();
  bool _editing = false;
  bool _revealScheduled = false;
  double _keyboardInset = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeMetrics() {
    if (!_editing || !_focus.hasFocus) return;
    final inset = View.of(context).viewInsets.bottom;
    if (inset == _keyboardInset) return;
    _keyboardInset = inset;
    _revealField();
  }

  void _revealField({bool focus = false}) {
    if (_revealScheduled) return;
    _revealScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _revealScheduled = false;
      final field = _field.currentContext;
      if (!mounted || !_editing || field == null) return;
      if (focus) _focus.requestFocus();
      Scrollable.ensureVisible(
        field,
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
      );
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasComment = _controller.text.trim().isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: widget.trailing == null
              ? WrapAlignment.start
              : WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 4,
          children: [
            _EvaluationAction(
              label: _editing
                  ? '完成${widget.label}'
                  : hasComment
                  ? '编辑${widget.label}'
                  : '添加${widget.label}',
              busy: !widget.enabled,
              onPressed: () {
                if (_editing) {
                  _focus.unfocus();
                  setState(() => _editing = false);
                } else {
                  setState(() => _editing = true);
                  _keyboardInset = View.of(context).viewInsets.bottom;
                  _revealField(focus: true);
                }
              },
            ),
            ?widget.trailing,
          ],
        ),
        if (_editing) ...[
          const SizedBox(height: 8),
          Padding(
            key: _field,
            padding: const EdgeInsets.only(bottom: 16),
            child: Semantics(
              label: widget.label,
              child: EcjtuTextField(
                controller: _controller,
                focusNode: _focus,
                enabled: widget.enabled,
                minLines: 2,
                maxLines: 4,
                maxLength: 250,
                onChanged: (value) {
                  widget.onChanged(value);
                  _revealField();
                },
                scrollPadding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
                decoration: const InputDecoration(
                  hintText: '请填写该教师在教学上的优秀之处和不足之处',
                  hintMaxLines: 3,
                  counterText: '',
                  contentPadding: EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                ),
                contextMenuBuilder: buildEcjtuPlatformTextContextMenu,
              ),
            ),
          ),
        ] else if (hasComment)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              _controller.text.trim(),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyMedium,
            ),
          ),
      ],
    );
  }
}

class JwxtEvaluationPage extends StatefulWidget {
  const JwxtEvaluationPage({
    super.key,
    required this.client,
    required this.studentId,
    required this.onBack,
    required this.offline,
    this.backTitle = '返回教务工具',
    this.onSubmitted,
  });

  final String backTitle;
  final JwxtEvaluationClient? client;
  final String studentId;
  final VoidCallback onBack;
  final VoidCallback? onSubmitted;
  final bool offline;

  @override
  State<JwxtEvaluationPage> createState() => JwxtEvaluationPageState();
}

class _EvaluationDraft {
  _EvaluationDraft(this.form) : marks = List.filled(form.items.length, null);

  final EvaluationForm form;
  List<EvaluationMark?> marks;
  String comment = '';

  num get score => form.total(marks);
  bool get complete => !marks.contains(null);
  bool get canSubmit => complete && marks.toSet().length > 1 && score >= 60;
}

class JwxtEvaluationPageState extends State<JwxtEvaluationPage> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _visible) _load();
  }

  final _forms = <String, EvaluationForm>{};
  final _drafts = <(String, String), _EvaluationDraft>{};
  List<EvaluationTask>? _tasks;
  (String, String)? _selectedKey;
  double _listOffset = 0;
  bool _showRatingGuide = false;
  bool _busy = false;
  bool _refreshPending = false;
  bool _visible = false;
  String? _error, _progress;

  bool get _available =>
      !widget.offline && widget.client != null && widget.studentId.isNotEmpty;
  List<EvaluationTask> get _pending =>
      _tasks?.where((task) => task.submittedScore == null).toList() ?? [];
  (String, String) _key(EvaluationTask task) => (task.term, task.id);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final visible = EcjtuNavigationActivity.of(context);
    if (visible && !_visible) {
      _tasks = null;
      _forms.clear();
      _selectedKey = null;
      _listOffset = 0;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _visible) _load();
      });
    }
    _visible = visible;
  }

  @override
  void didUpdateWidget(covariant JwxtEvaluationPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.studentId != widget.studentId || oldWidget.offline != widget.offline) {
      _tasks = null;
      _forms.clear();
      _drafts.clear();
      _selectedKey = null;
      if (_available && _visible) _load();
    }
  }

  void _publishTasks(List<EvaluationTask> tasks) {
    _tasks = tasks.toList();
    final pending = _pending.map(_key).toSet();
    _drafts.removeWhere((key, _) => !pending.contains(key));
    if (!pending.contains(_selectedKey)) {
      _selectedKey = null;
    }
  }

  void _finishOperation() {
    if (!mounted) return;
    setState(() => _busy = false);
    if (_refreshPending) {
      _refreshPending = false;
      if (_visible && _available) _load();
    }
  }

  Future<void> _load() async {
    if (!_available) return;
    if (_busy) {
      _refreshPending = true;
      return;
    }
    setState(() {
      _busy = true;
      _tasks = null;
      _error = null;
      _progress = null;
    });
    try {
      final student = widget.studentId;
      final tasks = await widget.client!.loadTasks(student);
      if (mounted && student == widget.studentId && _available) setState(() => _publishTasks(tasks));
    } catch (error) {
      if (mounted) setState(() => _error = _message(error));
    } finally {
      _finishOperation();
    }
  }

  Future<EvaluationForm> _formFor(EvaluationTask task) async =>
      _forms[task.markType] ??= await widget.client!.loadForm(
        widget.studentId,
        task,
      );

  void _select(EvaluationTask task) {
    _listOffset = Scrollable.maybeOf(context)?.position.pixels ?? 0;
    _selectedKey = _key(task);
    _showRatingGuide = false;
    _scrollTo(0);
  }

  void _scrollTo(double offset) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_visible) return;
      final position = Scrollable.maybeOf(context)?.position;
      if (position != null && position.hasContentDimensions) {
        position.jumpTo(
          offset.clamp(position.minScrollExtent, position.maxScrollExtent),
        );
      }
    });
  }

  bool backToCourses() {
    if (!_visible || _selectedKey == null) return false;
    FocusScope.of(context).unfocus();
    setState(() => _selectedKey = null);
    _scrollTo(_listOffset);
    return true;
  }

  Future<void> _openTask(EvaluationTask task, {bool fill94 = false}) async {
    if (!_available || _busy) return;
    final key = _key(task);
    final existing = _drafts[key];
    if (existing != null) {
      setState(() {
        if (fill94) {
          final marks = existing.form.marksFor94();
          _error = marks == null ? '这门课程的评分项目无法填为 94 分，请逐项评分。' : null;
          if (marks != null) existing.marks = List.of(marks);
        } else {
          _select(task);
        }
      });
      return;
    }
    setState(() {
      if (!fill94 && _selectedKey != key) _select(task);
      _busy = true;
      _error = null;
      _progress = null;
    });
    try {
      final form = await _formFor(task);
      if (!mounted) return;
      final draft = _EvaluationDraft(form);
      final preset = fill94 ? form.marksFor94() : null;
      setState(() {
        _drafts[key] = draft;
        if (preset != null) draft.marks = List.of(preset);
        if (fill94 && preset == null) {
          _error = '这门课程的评分项目无法填为 94 分，请逐项评分。';
        }
      });
    } catch (error) {
      if (mounted) setState(() => _error = _message(error));
    } finally {
      _finishOperation();
    }
  }

  Future<void> _fillAll94(List<EvaluationTask> pending) async {
    if (!_available || _busy || pending.isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
      _progress = null;
    });
    try {
      final presets =
          <((String, String), EvaluationForm, List<EvaluationMark>)>[];
      for (final task in pending) {
        final form = await _formFor(task);
        if (!mounted || !_available) return;
        final marks = form.marksFor94();
        if (marks == null) {
          throw StateError('${task.course}无法填为 94 分，请逐项评分。');
        }
        presets.add((_key(task), form, marks));
      }
      setState(() {
        for (final (key, form, marks) in presets) {
          _drafts.putIfAbsent(key, () => _EvaluationDraft(form)).marks =
              List.of(marks);
        }
      });
    } catch (error) {
      if (mounted) setState(() => _error = _message(error));
    } finally {
      _finishOperation();
    }
  }

  Future<String?> _confirm(List<EvaluationTask> tasks) async {
    final all = tasks.length > 1;
    var comment = '';
    final confirmed = await showEcjtuDialog<bool>(
      context: context,
      builder: (context) => EcjtuDialog(
        title: Text(all ? '提交全部评教' : '提交评教'),
        maxWidth: 460,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              all
                  ? '将提交 ${tasks.length} 门课程的评教。提交后无法修改。'
                  : '${tasks.single.course} · ${tasks.single.teacher}，提交后无法修改。',
            ),
            if (all) ...[
              const SizedBox(height: 12),
              _EvaluationComment(
                label: '统一评语',
                onChanged: (value) => comment = value.trim(),
              ),
            ],
          ],
        ),
        actions: [
          EcjtuDialogAction(
            label: '取消',
            onPressed: () => Navigator.pop(context, false),
          ),
          EcjtuDialogAction(
            label: all ? '提交全部' : '确认提交',
            selected: true,
            onPressed: () => Navigator.pop(context, true),
          ),
        ],
      ),
    );
    return confirmed == true ? comment : null;
  }

  Future<void> _submit(List<EvaluationTask> tasks) async {
    if (!_available ||
        _busy ||
        tasks.isEmpty ||
        tasks.any((task) => _drafts[_key(task)]?.canSubmit != true)) {
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _progress = null;
    });
    var completed = 0;
    var attempted = false;
    var submitted = false;
    try {
      final comment = await _confirm(tasks);
      if (!mounted || comment == null || !_available) return;
      final student = widget.studentId;
      final fresh = await widget.client!.loadTasks(student);
      if (!mounted || !_available || student != widget.studentId) return;
      setState(() => _publishTasks(fresh));
      final requested = tasks.map(_key).toSet();
      final remaining = _pending.where((task) => requested.contains(_key(task))).toList();
      if (remaining.length != tasks.length) {
        setState(() => _progress = '评教状态已更新，请核对待评课程');
        return;
      }
      for (final task in remaining) {
        if (!mounted || !_available || widget.studentId != student) return;
        final draft = _drafts[_key(task)]!;
        setState(() => _progress = '正在提交评教（$completed/${tasks.length}）');
        attempted = true;
        await widget.client!.submit(
          widget.studentId,
          task,
          draft.form,
          draft.marks.cast<EvaluationMark>(),
          comment.isEmpty ? draft.comment.trim() : comment,
        );
        submitted = true;
        completed++;
        if (!mounted) return;
        setState(() {
          final index = _tasks!.indexOf(task);
          _tasks![index] = task.withSubmittedScore(draft.score);
          _drafts.remove(_key(task));
          if (_selectedKey == _key(task)) {
            _selectedKey = null;
            _scrollTo(_listOffset);
          }
        });
      }
      setState(() => _progress = '已提交 $completed 门课程的评教');
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = _message(error);
        _progress = completed == 0 ? null : '已提交 $completed 门课程的评教';
      });
      if (attempted && _available) {
        try {
          final current = await widget.client!.loadTasks(widget.studentId);
          if (!mounted) return;
          final targeted = tasks.map(_key).toSet();
          submitted =
              submitted ||
              current.any(
                (task) =>
                    task.submittedScore != null &&
                    targeted.contains(_key(task)),
              );
          setState(() => _publishTasks(current));
        } catch (_) {
          if (mounted) setState(() => _tasks = null);
        }
      }
    } finally {
      if (mounted) {
        if (submitted) widget.onSubmitted?.call();
        _finishOperation();
      }
    }
  }

  String _message(Object error) => switch (error) {
    StateError(:final message) => message.toString(),
    FormatException(:final message) => message,
    _ => '评教暂时无法完成，请稍后重试',
  };

  String _score(num score) =>
      score.toStringAsFixed(score == score.round() ? 0 : 2);

  @override
  Widget build(BuildContext context) {
    final tasks = _tasks;
    final pending = _pending;
    final selected = pending
        .where((task) => _key(task) == _selectedKey)
        .firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, constraints) => SmartWorkPageHeader(
            title: '快速评教',
            fallbackTitle: '评教',
            backTitle: widget.backTitle,
            backButtonLabel:
                constraints.maxWidth <
                    MediaQuery.textScalerOf(context).scale(180)
                ? '返回'
                : null,
            onBack: widget.onBack,
          ),
        ),
        SizedBox(height: EcjtuMetrics.pageHeaderGapFor(context)),
        if (!_available)
          SmartWorkPersonalNote(
            message: widget.offline ? '离线模式下无法评教' : '请先登录教务系统',
          )
        else ...[
          if (_error != null) ...[
            SmartWorkInlineMessage(message: _error!, error: true),
            const SizedBox(height: 10),
          ],
          if (_progress != null) ...[
            if (_busy)
              SmartWorkLoading(message: _progress!)
            else
              SmartWorkPersonalNote(message: _progress!),
            const SizedBox(height: 10),
          ],
          if (tasks == null)
            _busy || _error == null
                ? const SmartWorkLoading(message: '正在读取评教课程')
                : Align(
                    alignment: Alignment.centerLeft,
                    child: EcjtuDialogAction(label: '重新读取', onPressed: _load),
                  )
          else if (tasks.isEmpty)
            const SmartWorkGenericEmpty(message: '当前未开放评教')
          else if (selected != null)
            _editor(selected)
          else ...[
            if (pending.isNotEmpty) _pendingCourses(pending),
            if (tasks.length > pending.length) ...[
              if (pending.isNotEmpty) const SizedBox(height: 16),
              _taskList(
                '已评教',
                tasks.where((task) => task.submittedScore != null).toList(),
              ),
            ],
          ],
        ],
      ],
    );
  }

  Widget _pendingCourses(List<EvaluationTask> pending) => _taskList(
    '待评教',
    pending,
    actions: Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        _EvaluationAction(
          label: '全部一键 94 分',
          busy: _busy,
          onPressed: () => _fillAll94(pending),
        ),
        _EvaluationAction(
          label: '提交全部评教',
          busy: _busy,
          onPressed:
              pending.any((task) => _drafts[_key(task)]?.canSubmit != true)
              ? null
              : () => _submit(pending),
        ),
      ],
    ),
  );

  Widget _taskList(
    String title,
    List<EvaluationTask> tasks, {
    Widget? actions,
  }) => EcjtuCard(
    padding: const EdgeInsets.symmetric(horizontal: EcjtuMetrics.cardPadding),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: OverflowBar(
            alignment: MainAxisAlignment.spaceBetween,
            spacing: 12,
            overflowSpacing: 6,
            children: [
              Semantics(
                header: true,
                child: Text(
                  '$title · ${tasks.length} 门',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              ?actions,
            ],
          ),
        ),
        const Divider(height: 1),
        for (var index = 0; index < tasks.length; index++) ...[
          if (index > 0) const Divider(height: 1),
          _taskRow(tasks[index]),
        ],
      ],
    ),
  );

  Widget _taskRow(EvaluationTask task) {
    final draft = _drafts[_key(task)];
    final submitted = task.submittedScore;
    final theme = Theme.of(context);
    final title = theme.textTheme.titleSmall;
    final summary = draft != null && draft.marks.any((mark) => mark != null)
        ? [
            if (draft.complete) '${_score(draft.score)} 分',
            for (final mark in EvaluationMark.values)
              if (draft.marks.contains(mark))
                '${mark.value}×${draft.marks.where((value) => value == mark).length}',
          ].join(' · ')
        : null;
    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(task.course, style: title),
        const SizedBox(height: 3),
        Text(
          [
            task.teacher,
            task.term,
            task.courseType,
            task.evaluationType,
          ].where((value) => value.isNotEmpty).join(' · '),
          style: theme.textTheme.bodyMedium,
        ),
        if (summary != null) ...[
          const SizedBox(height: 4),
          Text(summary, style: theme.textTheme.labelLarge),
        ],
      ],
    );
    final rate = _EvaluationAction(
      label: '逐项评分',
      busy: _busy,
      onPressed: () => _openTask(task),
    );
    final preset = _EvaluationAction(
      label: '一键 94 分',
      busy: _busy,
      onPressed: () => _openTask(task, fill94: true),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              if (submitted != null) {
                return Row(
                  children: [
                    Expanded(child: details),
                    const SizedBox(width: 12),
                    Text('${_score(submitted)} 分', style: title),
                  ],
                );
              }
              final actions = Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [rate, preset],
              );
              final scale = MediaQuery.textScalerOf(context).scale(14);
              if (constraints.maxWidth < 194 + scale * 14) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [details, const SizedBox(height: 6), actions],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(child: details),
                  const SizedBox(width: 12),
                  actions,
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _editor(EvaluationTask task) {
    final draft = _drafts[_key(task)];
    final theme = Theme.of(context);
    return EcjtuCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(task.course, style: theme.textTheme.titleMedium),
              ),
              const SizedBox(width: 12),
              Tooltip(
                message: '关闭评分',
                child: EcjtuDialogAction(
                  label: '关闭评分',
                  minimumSize: const Size.square(34),
                  padding: EdgeInsets.zero,
                  content: const Icon(Icons.close_rounded, size: 18),
                  onPressed: backToCourses,
                ),
              ),
            ],
          ),
          Wrap(
            spacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(task.teacher, style: theme.textTheme.bodyMedium),
              if (draft != null)
                Text(
                  draft.complete
                      ? '总体印象分 ${_score(draft.score)}'
                      : '已选 ${draft.marks.whereType<EvaluationMark>().length}/${draft.marks.length}',
                  style: theme.textTheme.labelLarge,
                ),
            ],
          ),
          const SizedBox(height: 6),
          if (draft == null)
            _busy
                ? const SmartWorkLoading(message: '正在读取评分项目')
                : Align(
                    alignment: Alignment.centerLeft,
                    child: EcjtuDialogAction(
                      label: '重新读取',
                      onPressed: () => _openTask(task),
                    ),
                  )
          else ...[
            OverflowBar(
              alignment: MainAxisAlignment.spaceBetween,
              spacing: 8,
              overflowSpacing: 4,
              children: [
                Text('评分项目', style: theme.textTheme.titleSmall),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    _EvaluationAction(
                      label: '一键 94 分',
                      busy: _busy,
                      onPressed: () => _openTask(task, fill94: true),
                    ),
                    EcjtuDialogAction(
                      label: '评分说明',
                      selected: _showRatingGuide,
                      onPressed: () =>
                          setState(() => _showRatingGuide = !_showRatingGuide),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 6),
            AnimatedSize(
              alignment: Alignment.topCenter,
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 160),
              curve: Curves.easeOutCubic,
              child: !_showRatingGuide
                  ? const SizedBox(width: double.infinity)
                  : const Padding(
                      padding: EdgeInsets.only(bottom: 8),
                      child: SmartWorkInlineMessage(
                        message:
                            'A 优：工作非常认真，具有较高的授课水平\n'
                            'B 良：工作认真，具有一定的授课水平\n'
                            'C 中：工作态度一般，授课水平一般\n'
                            'D 差：工作不够认真，授课水平较差',
                      ),
                    ),
            ),
            _rubric(draft),
            if (draft.complete && !draft.canSubmit)
              const SmartWorkPersonalNote(message: '请至少选择两种等级，总体印象分须达到 60 分'),
            const SizedBox(height: 8),
            const SmartWorkInlineMessage(
              message:
                  '注：如教师在教学中存在意识形态方面问题，请立即报教务处质量科（0791-87046537），经核实后实施一票否决，评教结果为“不合格”。',
            ),
            const SizedBox(height: 8),
            _EvaluationComment(
              key: ValueKey(_key(task)),
              label: '评语',
              initialText: draft.comment,
              enabled: !_busy,
              onChanged: (value) => draft.comment = value,
              trailing: _EvaluationAction(
                label: '提交这门评教',
                busy: _busy,
                onPressed: !draft.canSubmit ? null : () => _submit([task]),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _rubric(_EvaluationDraft draft) {
    final groups = <(String, List<int>)>[];
    for (var index = 0; index < draft.form.items.length; index++) {
      final category = draft.form.items[index].category;
      if (groups.isEmpty || groups.last.$1 != category) {
        groups.add((category, []));
      }
      groups.last.$2.add(index);
    }
    final theme = Theme.of(context);
    Widget column(Iterable<(String, List<int>)> sections) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (category, indices) in sections) ...[
          DecoratedBox(
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(5),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Text(
                category.isEmpty ? '评分项目' : category,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          for (var row = 0; row < indices.length; row++) ...[
            if (row > 0) const Divider(height: 1),
            _ratingRow(draft, indices[row]),
          ],
          const SizedBox(height: 5),
        ],
      ],
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final scaled = MediaQuery.textScalerOf(context).scale(14);
        if (groups.length < 2 || constraints.maxWidth < 1040 * scaled / 14) {
          return column(groups);
        }
        var rows = 0;
        var split = 0;
        for (final (_, indices) in groups.take(groups.length - 1)) {
          rows += indices.length;
          split++;
          if (rows >= draft.form.items.length / 2) break;
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: column(groups.take(split))),
            const SizedBox(width: 16),
            Expanded(child: column(groups.skip(split))),
          ],
        );
      },
    );
  }

  Widget _ratingRow(_EvaluationDraft draft, int index) {
    final item = draft.form.items[index];
    final description = '${index + 1}. ${item.description}';
    final selected = draft.marks[index];
    final theme = Theme.of(context);
    void select(EvaluationMark? mark) {
      if (!_busy && mark != null) {
        setState(() => draft.marks[index] = mark);
      }
    }

    Widget choices(double availableWidth, double optionWidth) {
      const gap = 4.0;
      final fitsOneLine = availableWidth >= optionWidth * 4 + gap * 3;
      final width = fitsOneLine
          ? optionWidth
          : ((availableWidth - gap) / 2).clamp(0.0, optionWidth);
      return RadioGroup<EvaluationMark>(
        groupValue: selected,
        onChanged: select,
        child: SizedBox(
          width: fitsOneLine ? width * 4 + gap * 3 : width * 2 + gap,
          child: Wrap(
            spacing: gap,
            children: [
              for (final mark in EvaluationMark.values)
                SizedBox(
                  width: width,
                  child: MergeSemantics(
                    child: InkWell(
                      onTap: _busy ? null : () => select(mark),
                      excludeFromSemantics: true,
                      canRequestFocus: false,
                      splashFactory: NoSplash.splashFactory,
                      overlayColor: const WidgetStatePropertyAll(
                        Colors.transparent,
                      ),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          minHeight:
                              theme.platform == TargetPlatform.windows ||
                                  theme.platform == TargetPlatform.macOS ||
                                  theme.platform == TargetPlatform.linux
                              ? 40
                              : 44,
                        ),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 20,
                              child: Radio<EvaluationMark>(
                                value: mark,
                                enabled: !_busy,
                                overlayColor: const WidgetStatePropertyAll(
                                  Colors.transparent,
                                ),
                                side: WidgetStateBorderSide.resolveWith((
                                  states,
                                ) {
                                  if (!states.contains(WidgetState.focused))
                                    return null;
                                  return BorderSide(
                                    color: theme.colorScheme.primary,
                                    width: 2.5,
                                  );
                                }),
                                visualDensity: VisualDensity.compact,
                                materialTapTargetSize:
                                    MaterialTapTargetSize.shrinkWrap,
                              ),
                            ),
                            const SizedBox(width: 3),
                            Flexible(
                              child: EcjtuInkCenter(
                                inkCenterEm: mark == selected ? .3705 : .3665,
                                text: Text(
                                  mark.value,
                                  style: selected == mark
                                      ? TextStyle(
                                          color: theme.colorScheme.primary,
                                          fontWeight: FontWeight.w700,
                                        )
                                      : null,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    }

    return Semantics(
      key: ValueKey(item.id),
      container: true,
      label: description,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final labelWidth = MediaQuery.textScalerOf(context).scale(14);
            final optionWidth = 34 + labelWidth;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ExcludeSemantics(child: Text(description)),
                choices(constraints.maxWidth, optionWidth),
              ],
            );
          },
        ),
      ),
    );
  }
}

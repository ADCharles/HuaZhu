import 'jwxt_credit_client.dart';
import 'jwxt_evaluation_client.dart';
import 'jwxt_evaluation_page.dart';
import 'jwxt_score_client.dart';
import '../../data/demo_accounts.dart';
import 'score_models.dart';
import '../workbench/mobile_message_controls.dart';
import 'package:flutter/material.dart';

import '../../theme/ecjtu_theme.dart';
import '../workbench/smart_work_widgets.dart';
import 'arrangement_controls.dart';
import 'weixin_credit_client.dart';

class CreditStatisticsPage extends StatefulWidget {
  const CreditStatisticsPage({
    super.key,
    required this.onBack,
    required this.calendarUrl,
    this.preferWechat,
    this.onSourceChanged,
    required this.onOpenCalendarSettings,
    required this.creditClient,
    this.scoreSnapshot = const ScoreSnapshot(),
    this.peekAcademicCredits,
    this.loadAcademicCredits,
    this.loadCachedAcademicCredits,
    this.offline = false,
    this.onRefreshCredits,
    this.evaluationRequired = false,
    this.evaluationAvailable,
    this.checkEvaluationAvailability,
    this.onOpenEvaluation,
    this.evaluationRevision = 0,
  });

  final bool offline;
  final VoidCallback? onRefreshCredits;
  final bool evaluationRequired;
  final JwxtEvaluationAvailability? evaluationAvailable;
  final Future<void> Function()? checkEvaluationAvailability;
  final VoidCallback? onOpenEvaluation;
  final int evaluationRevision;
  final VoidCallback onBack;
  final String calendarUrl;
  final bool? preferWechat;
  final ValueChanged<bool>? onSourceChanged;
  final VoidCallback onOpenCalendarSettings;
  final WeixinCreditClient creditClient;
  final ScoreSnapshot scoreSnapshot;
  final AcademicCreditSummary? Function()? peekAcademicCredits;
  final Future<AcademicCreditSummary> Function()? loadAcademicCredits;
  final Future<AcademicCreditSummary> Function()? loadCachedAcademicCredits;

  @override
  State<CreditStatisticsPage> createState() => _CreditStatisticsPageState();
}

class _CreditStatisticsPageState extends State<CreditStatisticsPage> {
  List<CreditSummary>? _summary;
  SecondaryCreditSummary? _secondary;
  bool _loading = false;
  int _request = 0;
  int _academicRequest = 0;
  bool _detailed = false;
  AcademicCreditSummary? _academic;
  bool _academicLoading = false;
  bool? _evaluationRequired;
  String? _academicError;
  bool get _localDemo => DemoAccounts.contains(widget.scoreSnapshot.studentId);
  String? _error;

  @override
  void initState() {
    super.initState();
    if (_localDemo) {
      _summary = [
        for (final item in widget.scoreSnapshot.creditRequirements)
          CreditSummary(
            title: item.name,
            required: double.parse(item.required),
            done: double.parse(item.completed),
            lack: double.parse(item.missing),
          ),
      ];
      _secondary = DemoAccounts.secondaryCredits(
        DemoAccounts.index(widget.scoreSnapshot.studentId),
      );
      return;
    }
    _startSource();
  }

  bool _restoreCredits(String? id) {
    if (_detailed) {
      if (widget.evaluationRequired) return false;
      final fresh = widget.peekAcademicCredits?.call();
      if (fresh == null) return false;
      _academic = fresh;
      _academicLoading = false;
      _academicError = null;
      _evaluationRequired = null;
    } else {
      if (id == null || id.isEmpty) return false;
      final summary = widget.creditClient.peekCreditSummary(id);
      final secondary = widget.creditClient.peekSecondaryCredit(id);
      if (summary == null || secondary == null) return false;
      _summary = summary;
      _secondary = secondary;
      _loading = false;
      _error = null;
    }
    return true;
  }

  void _startSource() {
    final id = WeixinCreditClient.extractWeiXinId(widget.calendarUrl)?.trim();
    _loading = id != null && id.isNotEmpty && widget.preferWechat != false;
    _detailed = !_loading && widget.loadAcademicCredits != null;
    _academicLoading = _detailed;
    if (_restoreCredits(id)) return;
    final revision = _request;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || revision != _request) return;
      if (_detailed) {
        _selectSource(1, force: true);
      } else if (_loading) {
        _load(id!);
      }
    });
  }

  @override
  void didUpdateWidget(covariant CreditStatisticsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if ((oldWidget.calendarUrl != widget.calendarUrl || oldWidget.offline != widget.offline) && !_localDemo) {
      _request++;
      _academicRequest++;
      _academic = null;
      _academicError = null;
      _evaluationRequired = null;
      _summary = null;
      _secondary = null;
      _error = null;
      _startSource();
      return;
    }
    if (oldWidget.evaluationRevision != widget.evaluationRevision) {
      _academic = null;
      if (_detailed) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _detailed) _selectSource(1, force: true);
        });
      }
    }
  }

  String _errorText(Object error) => error is FormatException
      ? error.message
      : error.toString().replaceFirst('Bad state: ', '').trim();

  Future<void> _load(String weiXinId) async {
    if (_localDemo || weiXinId != WeixinCreditClient.extractWeiXinId(widget.calendarUrl)) return;
    final request = ++_request;
    setState(() {
      _loading = true;
      _summary = null;
      _secondary = null;
      _error = null;
    });
    try {
      final results = await Future.wait([
        widget.creditClient.loadCreditSummary(
          weiXinId,
          offline: widget.offline,
        ),
        widget.creditClient.loadSecondaryCredit(
          weiXinId,
          offline: widget.offline,
        ),
      ]);
      if (!mounted || request != _request) return;
      setState(() {
        _summary = results[0] as List<CreditSummary>;
        _secondary = results[1] as SecondaryCreditSummary;
        _loading = false;
      });
    } catch (error) {
      if (!mounted || request != _request) return;
      setState(() {
        _loading = false;
        _error = _errorText(error);
      });
    }
  }

  Future<void> _selectSource(int index, {bool force = false}) async {
    setState(() => _detailed = index == 1);
    final id = WeixinCreditClient.extractWeiXinId(widget.calendarUrl);
    if (!force && _restoreCredits(id)) return;
    if (!_detailed) {
      if (!_loading && id != null && id.isNotEmpty) await _load(id);
      return;
    }
    if (_academicLoading && !force) return;
    final request = ++_academicRequest;
    bool current() => mounted && request == _academicRequest;
    setState(() {
      _academicLoading = true;
      _academic = null;
      _evaluationRequired = null;
      _academicError = null;
    });
    try {
      final load = widget.offline
          ? widget.loadCachedAcademicCredits ?? widget.loadAcademicCredits
          : widget.loadAcademicCredits;
      final result = load == null
          ? AcademicCreditSummary(requirements: widget.scoreSnapshot.creditRequirements)
          : await load();
      if (current()) {
        setState(() {
          _academic = result;
          if (!widget.offline) _evaluationRequired = false;
        });
      }
    } on JwxtScoreEvaluationRequired {
      if (current()) {
        await widget.checkEvaluationAvailability?.call();
        if (current()) setState(() => _evaluationRequired = true);
      }
    } catch (error) {
      if (current()) setState(() => _academicError = _errorText(error));
    } finally {
      if (current()) setState(() => _academicLoading = false);
    }
  }

  Future<void> _refresh() async {
    widget.creditClient.invalidateCache();
    widget.onRefreshCredits?.call();
    final academicSelected = _detailed;
    if (academicSelected) {
      await _selectSource(1, force: true);
    } else {
      final id = WeixinCreditClient.extractWeiXinId(widget.calendarUrl);
      if (id != null && id.isNotEmpty) await _load(id);
    }
  }

  Widget _heading(String title, {String? caption}) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Text(
            title,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          if (caption != null) ...[
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                caption,
                textAlign: TextAlign.right,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontSize: 16,
                  height: 1.5,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final size = MediaQuery.sizeOf(context);
    final hasId =
        _localDemo ||
        WeixinCreditClient.extractWeiXinId(widget.calendarUrl)?.isNotEmpty ==
            true;
    final secondary = _detailed ? _academic?.secondary : _secondary;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SmartWorkPageHeader(
          title: '学分统计',
          backTitle: '返回教务工具',
          onBack: widget.onBack,
        ),
        SizedBox(height: EcjtuMetrics.pageHeaderGapFor(context)),
        Wrap(
          spacing: 16,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SizedBox(
              width: 240,
              child: MessageViewTabs(
                labels: const ['微信端', '教务端'],
                selected: _detailed ? 1 : 0,
                onChanged: (index) {
                  widget.onSourceChanged?.call(index == 0);
                  _selectSource(index);
                },
              ),
            ),
            if (!_detailed)
              Text(
                hasId ? '更详细的学分统计可切换至教务端' : '使用微信端学分统计需先填写微信日历链接，查询速度更快。',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  fontSize: 14,
                  height: 1.5,
                  color: EcjtuColors.mutedFor(context),
                ),
              ),
          ],
        ),
        const SizedBox(height: 16),
        if (!_detailed) ...[
          if (!hasId) ...[
            ArrangementActionButton(
              label: '填写微信日历链接',
              onPressed: widget.onOpenCalendarSettings,
            ),
          ] else if (_loading)
            const SmartWorkLoading(message: '正在读取学分统计')
          else if (_error != null) ...[
            SmartWorkInlineMessage(message: _error!, error: true),
            if (!widget.offline) TextButton(onPressed: _refresh, child: const Text('重新读取')),
          ]
          else if (_summary != null) ...[
            _heading('学分统计'),
            _creditTable(
              dark: dark,
              size: size,
              columns: const ['学分类型', '应完成', '已完成', '欠学分'],
              rows: [
                for (final row in _summary!)
                  [
                    row.title,
                    _trimZero(row.required),
                    _trimZero(row.done),
                    _trimZero(row.lack),
                  ],
              ],
              boldCell: (row, col) => col == 3 && _summary![row].lack > 0,
            ),
          ],
        ] else if (_academicLoading)
          const SmartWorkLoading(message: '正在读取学分统计')
        else if (_evaluationRequired ?? widget.evaluationRequired)
          ScoreEvaluationNotice(
            message: '教务端学分统计需要完成评教。',
            availability: widget.evaluationAvailable,
            reserveActionSpace: true,
            onEvaluate: widget.onOpenEvaluation,
          )
        else if (_academicError != null) ...[
          SmartWorkInlineMessage(message: _academicError!, error: true),
          if (!widget.offline) TextButton(onPressed: _refresh, child: const Text('重新读取')),
        ]
        else if (_academic != null) ...[
          _heading('学分统计'),
          LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: SizedBox(
                width: constraints.maxWidth,
                child: _creditTable(
                  dark: dark,
                  size: size,
                  columns: const ['学分类型', '应完成', '已完成', '欠学分'],
                  rows: [
                    for (final row in _academic!.requirements)
                      [
                        row.name,
                        row.required,
                        row.completed,
                        row.missing.isEmpty ? '—' : row.missing,
                      ],
                  ],
                  boldCell: (row, col) =>
                      col == 3 &&
                      (double.tryParse(_academic!.requirements[row].missing) ??
                              0) >
                          0,
                ),
              ),
            ),
          ),
        ],
        if (secondary != null) ...[
          const SizedBox(height: 28),
          _heading('素质扩展学分', caption: '合计 ${_trimZero(secondary.total)} 学分'),
          _creditTable(
            dark: dark,
            size: size,
            columns: _detailed
                ? const ['学分类型', '已获得', '占比']
                : const ['学分类型', '学分'],
            rows: [
              for (final row in secondary.items)
                [
                  row.type,
                  _trimZero(row.credit),
                  if (_detailed)
                    secondary.total > 0
                        ? '${(row.credit / secondary.total * 100).toStringAsFixed(1)}%'
                        : '—',
                ],
            ],
          ),
        ],
      ],
    );
  }

  /// Element 风格表格：浅蓝表头 + 行分隔线，两部分（主修/素质拓展）共用一套样式；
  /// 数字列（第 2 列起）表头与内容居中，首列左对齐；行分隔线画在整行上。
  /// [boldCell] 命中的数字格加粗（如欠学分列里大于 0 的数值），默认不加粗。
  Widget _creditTable({
    required bool dark,
    required Size size,
    required List<String> columns,
    required List<List<String>> rows,
    bool Function(int row, int column)? boldCell,
  }) {
    if (rows.isEmpty) return const SizedBox.shrink();
    final headerColor = EcjtuColors.surfaceFrom(
      context,
      dark ? const Color(0xFF16263D) : const Color(0xFFF4F9FC),
    );
    final divider = EcjtuColors.borderFrom(
      context,
      (dark ? const Color(0xFF2C4058) : const Color(0xFFDCE7EF)),
    );
    final font = EcjtuMetrics.fontBodyFor(size).clamp(16.0, 20.0);
    final primaryText = EcjtuColors.textFrom(
      context,
      (dark ? const Color(0xFFE5EEFB) : const Color(0xFF263E53)),
    );
    final secondaryText = EcjtuColors.mutedFrom(
      context,
      (dark ? const Color(0xFF9EACC3) : const Color(0xFF667B8E)),
    );
    if (EcjtuMetrics.phoneLayout(context)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var index = 0; index < rows.length; index++)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: EcjtuColors.surfaceFrom(
                  context,
                  dark ? EcjtuColors.darkSegmentedSurface : Colors.white,
                ),
                border: Border.all(color: divider),
                borderRadius: BorderRadius.circular(7),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    rows[index][0],
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: primaryText,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 16,
                    runSpacing: 6,
                    children: [
                      for (var column = 1; column < columns.length; column++)
                        Text(
                          '${columns[column]} ${rows[index][column]}',
                          style: TextStyle(
                            fontSize: 14,
                            color: secondaryText,
                            fontWeight: (boldCell?.call(index, column) ?? false)
                                ? FontWeight.w600
                                : FontWeight.w400,
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
        ],
      );
    }
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: EcjtuColors.surfaceFrom(
          context,
          dark ? EcjtuColors.darkSegmentedSurface : Colors.white,
        ),
        border: Border.all(
          color: EcjtuColors.borderFrom(
            context,
            dark ? EcjtuColors.darkSegmentedBorder : EcjtuColors.border,
          ),
        ),
        borderRadius: BorderRadius.circular(8),
      ),
      clipBehavior: Clip.antiAlias,
      child: Table(
        defaultVerticalAlignment: TableCellVerticalAlignment.middle,
        columnWidths: const {
          0: FlexColumnWidth(2.0),
          1: FlexColumnWidth(1.0),
          2: FlexColumnWidth(1.0),
          3: FlexColumnWidth(1.0),
        },
        children: [
          TableRow(
            decoration: BoxDecoration(color: headerColor),
            children: [
              for (var column = 0; column < columns.length; column++)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  child: Text(
                    columns[column],
                    textAlign: column == 0 ? TextAlign.left : TextAlign.center,
                    style: TextStyle(
                      color: primaryText,
                      fontSize: font,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
            ],
          ),
          for (var index = 0; index < rows.length; index++)
            TableRow(
              // 分隔线画在整行装饰上，跨列必定相连（窄屏换行不再错位）。
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: divider)),
              ),
              children: [
                for (var column = 0; column < rows[index].length; column++)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    child: Text(
                      rows[index][column],
                      textAlign: column == 0
                          ? TextAlign.left
                          : TextAlign.center,
                      style: TextStyle(
                        color: (boldCell?.call(index, column) ?? false)
                            ? primaryText
                            : secondaryText,
                        fontSize: font,
                        fontWeight: (boldCell?.call(index, column) ?? false)
                            ? FontWeight.w700
                            : FontWeight.w400,
                        height: 1.4,
                      ),
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  static String _trimZero(double value) =>
      value.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');
}

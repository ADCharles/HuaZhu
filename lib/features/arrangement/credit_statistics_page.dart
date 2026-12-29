import 'jwxt_credit_client.dart';
import 'jwxt_evaluation_client.dart';
import 'jwxt_evaluation_page.dart';
import 'score_models.dart';
import '../workbench/mobile_message_controls.dart';
import 'package:flutter/material.dart';

import '../../theme/ecjtu_theme.dart';
import '../workbench/smart_work_widgets.dart';
import 'weixin_credit_client.dart';

class CreditStatisticsPage extends StatefulWidget {
  const CreditStatisticsPage({
    super.key,
    required this.onBack,
    this.preferWechat,
    this.onSourceChanged,
    this.secondaryCredits,
    this.scoreSnapshot = const ScoreSnapshot(),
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
  final bool? preferWechat;
  final ValueChanged<bool>? onSourceChanged;
  final SecondaryCreditSummary? secondaryCredits;
  final ScoreSnapshot scoreSnapshot;
  final Future<AcademicCreditSummary> Function()? loadAcademicCredits;
  final Future<AcademicCreditSummary> Function()? loadCachedAcademicCredits;

  @override
  State<CreditStatisticsPage> createState() => _CreditStatisticsPageState();
}

class _CreditStatisticsPageState extends State<CreditStatisticsPage> {
  late bool _detailed = widget.preferWechat == false;
  int _academicRequest = 0;
  AcademicCreditSummary? _academic;
  bool _academicLoading = false;
  String? _academicError;

  List<CreditSummary> get _summary => [
    for (final item in widget.scoreSnapshot.creditRequirements)
      CreditSummary(
        title: item.name,
        required: double.tryParse(item.required) ?? 0,
        done: double.tryParse(item.completed) ?? 0,
        lack: double.tryParse(item.missing) ?? 0,
      ),
  ];

  @override
  void initState() {
    super.initState();
    if (_detailed) _readCredits();
  }

  @override
  void didUpdateWidget(covariant CreditStatisticsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.preferWechat != oldWidget.preferWechat && widget.preferWechat != null) {
      _detailed = !widget.preferWechat!;
    }
    if (_detailed && (widget.scoreSnapshot != oldWidget.scoreSnapshot ||
        widget.evaluationRevision != oldWidget.evaluationRevision ||
        widget.preferWechat != oldWidget.preferWechat)) {
      _readCredits();
    }
  }

  void _selectSource(int index) {
    setState(() => _detailed = index == 1);
    if (_detailed) _readCredits();
  }

  Future<void> _readCredits() async {
    final request = ++_academicRequest;
    setState(() {
      _academicLoading = true;
      _academicError = null;
    });
    try {
      final load = widget.offline
          ? widget.loadCachedAcademicCredits ?? widget.loadAcademicCredits
          : widget.loadAcademicCredits;
      final result = load == null
          ? AcademicCreditSummary(requirements: widget.scoreSnapshot.creditRequirements,
              secondary: widget.secondaryCredits)
          : await load();
      if (mounted && request == _academicRequest) setState(() => _academic = result);
    } catch (error) {
      if (mounted && request == _academicRequest) {
        setState(() => _academicError = '$error'.replaceFirst('Bad state: ', ''));
      }
    } finally {
      if (mounted && request == _academicRequest) setState(() => _academicLoading = false);
    }
  }

  void _refresh() {
    widget.onRefreshCredits?.call();
    _readCredits();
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
    final secondary = _detailed ? _academic?.secondary : widget.secondaryCredits;
    final summary = _summary;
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
                '更详细的学分统计可切换至教务端',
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
            _heading('学分统计'),
            _creditTable(
              dark: dark,
              size: size,
              columns: const ['学分类型', '应完成', '已完成', '欠学分'],
              rows: [
                for (final row in summary)
                  [
                    row.title,
                    _trimZero(row.required),
                    _trimZero(row.done),
                    _trimZero(row.lack),
                  ],
              ],
              boldCell: (row, col) => col == 3 && summary[row].lack > 0,
            ),
        ] else if (_academicLoading)
          const SmartWorkLoading(message: '正在读取学分统计')
        else if (widget.evaluationRequired)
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

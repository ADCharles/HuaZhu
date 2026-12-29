import 'package:flutter/material.dart';

import '../../theme/ecjtu_theme.dart';
import 'arrangement_models.dart';

class ExamArrangementView extends StatelessWidget {
  const ExamArrangementView({
    super.key,
    required this.records,
    required this.term,
    required this.type,
    this.synced = false,
    this.loading = false,
    this.showLoadingIndicator = true,
    this.asSliver = false,
    this.showSmallClass = true,
  });

  final List<ExamRecord> records;
  final String? term;
  final ExamArrangementType type;
  final bool synced;
  final bool loading;
  final bool showLoadingIndicator;
  final bool asSliver;
  final bool showSmallClass;

  @override
  Widget build(BuildContext context) {
    final filtered = <ExamRecord>[];
    final sortKeys = <ExamRecord, String>{};
    for (final record in records) {
      if (record.type != type ||
          (term != null && term != 'all' && record.term != term)) {
        continue;
      }
      filtered.add(record);
      sortKeys[record] = '${record.date} ${record.startTime}';
    }
    if (loading || filtered.isEmpty) {
      final empty = _empty();
      return asSliver ? SliverToBoxAdapter(child: empty) : empty;
    }
    filtered.sort((left, right) {
      final termResult = right.term.compareTo(left.term);
      if (termResult != 0) return termResult;
      return sortKeys[right]!.compareTo(sortKeys[left]!);
    });
    final groups = <String, ({int start, int end})>{};
    for (var start = 0; start < filtered.length;) {
      final term = filtered[start].term;
      var end = start + 1;
      while (end < filtered.length && filtered[end].term == term) {
        end++;
      }
      groups[term] = (start: start, end: end);
      start = end;
    }
    return ListenableBuilder(
      listenable: PaintingBinding.instance.systemFonts,
      builder: (context, _) => _rows(context, filtered, groups),
    );
  }

  Widget _empty() {
    if (loading) {
      if (!showLoadingIndicator) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 20),
        child: Text(
          type == ExamArrangementType.retake ? '正在读取补考安排' : '正在读取考试安排',
        ),
      );
    }
    if (!synced) return const SizedBox.shrink();
    return ArrangementEmptyState(
      title: type == ExamArrangementType.retake ? '补考安排' : '考试安排',
      synced: true,
    );
  }

  Widget _rows(
    BuildContext context,
    List<ExamRecord> ordered,
    Map<String, ({int start, int end})> groups,
  ) {
    final compact = EcjtuMetrics.isCompact(MediaQuery.sizeOf(context));
    final style = DefaultTextStyle.of(
      context,
    ).style.merge(_examDateStyle(compact));
    final direction = Directionality.of(context);
    final scaler = MediaQuery.textScalerOf(context);
    final dates = <String, String>{};
    final standardDate = RegExp(r'^\d{1,2}月\d{1,2}日$');
    final termWidths = <String, double>{};
    String dateFor(ExamRecord record) =>
        dates.putIfAbsent(record.date, () => record.displayDate);

    double measure(String date, {int? maxLines}) {
      final painter = TextPainter(
        text: TextSpan(text: date, style: style),
        textDirection: direction,
        textScaler: scaler,
        maxLines: maxLines,
      )..layout();
      final width = painter.width + 4;
      painter.dispose();
      return width;
    }

    double termWidth(String term) {
      final group = groups[term]!;
      final datesInTerm = <String>{
        for (var i = group.start; i < group.end; i++) dateFor(ordered[i]),
      };
      var width = compact ? 72.0 : 92.0;
      // With unbounded width the widest hard line determines the paragraph
      // width. Keep arbitrary source labels on their original one-line path.
      final lines = <String>[];
      for (final date in datesInTerm) {
        if (standardDate.hasMatch(date)) {
          lines.add(date);
        } else if (date.isNotEmpty) {
          final measured = measure(date, maxLines: 1);
          if (measured > width) width = measured;
        }
      }
      if (lines.isNotEmpty) {
        final measured = measure(lines.join('\n'));
        if (measured > width) width = measured;
      }
      return width;
    }

    Widget row(BuildContext context, int index) {
      final record = ordered[index];
      final term = record.term;
      final group = groups[term]!;
      final child = _ExamRow(
        record: record,
        type: type,
        showSmallClass: showSmallClass,
        timingWidth: termWidths.putIfAbsent(term, () => termWidth(term)),
        displayDate: dateFor(record),
        endsTerm: index == group.end - 1,
      );
      if (index != group.start) return child;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (index > 0) const SizedBox(height: 22),
          ArrangementTermHeading(
            term: term,
            count: group.end - group.start,
            label: type == ExamArrangementType.retake ? '补考' : '考试',
          ),
          child,
        ],
      );
    }

    if (asSliver) {
      return SliverList.builder(
        itemCount: ordered.length,
        addAutomaticKeepAlives: false,
        itemBuilder: row,
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [for (var i = 0; i < ordered.length; i++) row(context, i)],
    );
  }
}

class ArrangementTermHeading extends StatelessWidget {
  const ArrangementTermHeading({
    super.key,
    required this.term,
    required this.count,
    required this.label,
    this.unit = '场',
  });

  final String term;
  final int count;
  final String label;
  final String unit;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final compact = EcjtuMetrics.isCompact(MediaQuery.sizeOf(context));
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: EcjtuColors.borderFrom(
              context,
              dark ? const Color(0xFF36577D) : const Color(0xFFBCD5E5),
            ),
            width: 2,
          ),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Expanded(
            child: Text(
              term,
              style: TextStyle(
                color: EcjtuColors.textFrom(
                  context,
                  dark ? const Color(0xFFDCEAFF) : const Color(0xFF123F5F),
                ),
                fontSize: compact ? 17 : 20,
                fontWeight: FontWeight.w700,
                height: 1.3,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Text(
            '$count $unit$label',
            style: TextStyle(
              color: EcjtuColors.mutedFrom(
                context,
                dark ? const Color(0xFF9EACC3) : const Color(0xFF748998),
              ),
              fontSize: compact ? 11 : 14,
            ),
          ),
        ],
      ),
    );
  }
}

class _ExamRow extends StatelessWidget {
  const _ExamRow({
    required this.showSmallClass,
    required this.record,
    required this.type,
    required this.timingWidth,
    required this.displayDate,
    required this.endsTerm,
  });

  final ExamRecord record;
  final bool showSmallClass;
  final ExamArrangementType type;
  final double timingWidth;
  final String displayDate;
  final bool endsTerm;

  @override
  Widget build(BuildContext context) {
    final compact = EcjtuMetrics.isCompact(MediaQuery.sizeOf(context));
    final time = [
      record.startTime,
      record.endTime,
    ].where((value) => value.isNotEmpty).join(' - ');
    final number = record.smallClassNumber;
    final details = [
      '考试时间：${time.isEmpty ? '待定' : time}',
      '考试地点：${record.classroom.isEmpty ? '待定' : record.classroom}',
      if (showSmallClass && record.seatNumber.isNotEmpty) '座位号：${record.seatNumber}',
      if (showSmallClass && number.isNotEmpty) '小班序号：$number',
    ];
    final meta = [
      record.courseType,
      if (record.examWeek.isNotEmpty) '第 ${record.examWeek} 周',
      if (record.batch.isNotEmpty) '考试人数：${record.batch}',
    ].where((value) => value.isNotEmpty).join(' · ');
    final detailTextStyle = arrangementStrongText(context, compact ? 12 : 15);
    Widget detailText(String text) => Text(text, style: detailTextStyle);
    final detailsView = compact
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var index = 0; index < details.length; index++) ...[
                if (index > 0) const SizedBox(height: 4),
                detailText(details[index]),
              ],
            ],
          )
        : Wrap(
            spacing: 16,
            runSpacing: 7,
            children: [
              for (final detail in details)
                detailText(detail),
            ],
          );
    return ArrangementRecordRow(
      timingWidth: timingWidth,
      endsTerm: endsTerm,
      timing: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            displayDate,
            textAlign: TextAlign.center,
            maxLines: 1,
            softWrap: false,
            style: _examDateStyle(compact),
          ),
          const SizedBox(height: 4),
          Text(
            record.weekday,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: const Color(0xFF7A8D9B),
              fontSize: compact ? 12 : 14,
            ),
          ),
        ],
      ),
      title: record.courseName,
      subtitle: record.teachingClass,
      details: detailsView,
      meta: meta,
    );
  }
}

class ArrangementRecordRow extends StatelessWidget {
  const ArrangementRecordRow({
    super.key,
    required this.timing,
    required this.title,
    this.subtitle = '',
    required this.details,
    this.meta = '',
    this.background,
    this.timingWidth,
    this.endsTerm = false,
  });
  final double? timingWidth;
  final Widget timing, details;
  final String title, subtitle, meta;
  final Color? background;
  final bool endsTerm;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final compact = EcjtuMetrics.isCompact(MediaQuery.sizeOf(context));
    final vertical = compact ? 14.0 : 18.0;
    final rule = endsTerm
        ? (dark ? const Color(0xFF2A3A46) : const Color(0xFFDCE7EF))
        : (dark ? const Color(0xFF2B3B47) : const Color(0xFFE4EDF3));
    return Container(
      padding: EdgeInsets.fromLTRB(4, vertical, 4, vertical + (endsTerm ? 1 : 0)),
      decoration: BoxDecoration(
        color: background,
        border: Border(
          bottom: BorderSide(color: EcjtuColors.borderFrom(context, rule)),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (timingWidth != null)
            SizedBox(width: timingWidth, child: timing)
          else
            ArrangementTimingColumn(child: timing),
          SizedBox(width: compact ? 10 : 18),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: EcjtuColors.textFrom(
                      context,
                      dark ? const Color(0xFFF4F7FF) : const Color(0xFF172B3A),
                    ),
                    fontSize: compact ? 16 : 18,
                    fontWeight: FontWeight.w700,
                    height: 1.3,
                  ),
                ),
                if (subtitle.isNotEmpty) ...[
                  const SizedBox(height: 5),
                  Text(subtitle, style: _examText(context, compact ? 13 : 15)),
                ],
                details,
                if (meta.isNotEmpty) ...[
                  Text(meta, style: _examMetaText(context, compact ? 12 : 14)),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class ArrangementEmptyState extends StatelessWidget {
  const ArrangementEmptyState({super.key, required this.title, required this.synced});

  final String title;
  final bool synced;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final compact = EcjtuMetrics.isCompact(MediaQuery.sizeOf(context));
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 58),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Text(
            '暂无$title',
            style: TextStyle(
              color: EcjtuColors.textFrom(
                context,
                dark ? const Color(0xFFE8F0FC) : const Color(0xFF17202F),
              ),
              fontSize: compact ? 13 : 15,
              fontWeight: FontWeight.w700,
              height: 1.3,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            synced ? '所选范围内没有相关安排' : '尚未同步',
            style: TextStyle(
              color: EcjtuColors.mutedFrom(
                context,
                dark ? const Color(0xFF9EACC3) : const Color(0xFF7B8492),
              ),
              fontSize: compact ? 11 : 13,
            ),
          ),
        ],
      ),
    );
  }
}

TextStyle _examDateStyle(bool compact) => TextStyle(
  color: const Color(0xFF155F91),
  fontSize: compact ? 16 : 18,
  fontWeight: FontWeight.w700,
  height: 1.3,
);

TextStyle _examText(BuildContext context, double size) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  return TextStyle(
    color: EcjtuColors.mutedFrom(
      context,
      dark ? const Color(0xFFA9B8D0) : const Color(0xFF617484),
    ),
    fontSize: size,
    height: 1.5,
  );
}

TextStyle arrangementStrongText(BuildContext context, double size) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  return TextStyle(
    color: EcjtuColors.textFrom(
      context,
      dark ? const Color(0xFFDCEAFF) : const Color(0xFF294B62),
    ),
    fontSize: size,
    fontWeight: FontWeight.w600,
  );
}

TextStyle _examMetaText(BuildContext context, double size) {
  return TextStyle(color: const Color(0xFF8494A1), fontSize: size);
}

class ArrangementTimingColumn extends StatelessWidget {
  const ArrangementTimingColumn({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => SizedBox(
    width: EcjtuMetrics.isCompact(MediaQuery.sizeOf(context)) ? 72 : 92,
    child: child,
  );
}

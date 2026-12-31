import 'package:flutter/material.dart';

import '../../theme/ecjtu_theme.dart';
import '../workbench/smart_work_widgets.dart';
import 'arrangement_controls.dart';
import 'exam_arrangement_view.dart';
import 'jwxt_experiment_client.dart';

class ExperimentArrangementView extends StatelessWidget {
  const ExperimentArrangementView({
    super.key,
    required this.records,
    required this.currentWeek,
    required this.loading,
    this.hasCachedResult = false,
    this.showLoadingIndicator = true,
    this.asSliver = false,
    required this.error,
    required this.onRetry,
  });

  final List<ExperimentRecord> records;
  final int? currentWeek;
  final bool loading;
  final bool hasCachedResult;
  final bool showLoadingIndicator;
  final bool asSliver;
  final String? error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    if (records.isEmpty) {
      final empty = _empty();
      return asSliver
          ? SliverToBoxAdapter(
              child: Align(
                alignment: AlignmentDirectional.topStart,
                child: empty,
              ),
            )
          : empty;
    }
    final counts = <String, int>{};
    final weeks = <String, int?>{};
    final ordered = <({ExperimentRecord record, int? week})>[];
    for (final record in records) {
      counts[record.term] = (counts[record.term] ?? 0) + 1;
      final week = weeks.putIfAbsent(record.time, () => record.week);
      ordered.add((record: record, week: week));
    }
    ordered.sort((a, b) {
      final term = b.record.term.compareTo(a.record.term);
      if (term != 0) return term;
      if (a.record.isCompleted != b.record.isCompleted) {
        return a.record.isCompleted ? 1 : -1;
      }
      final week = (a.week ?? 999).compareTo(b.week ?? 999);
      if (week != 0) return week;
      return a.record.time.compareTo(b.record.time);
    });
    final timings = <String, String>{};
    Widget row(BuildContext context, int index) {
      final entry = ordered[index];
      final record = entry.record;
      final term = record.term;
      final child = _ExperimentRow(
        record,
        entry.week,
        timings.putIfAbsent(record.time, () => record.timingDetail(compact: true)),
      );
      if (index > 0 && term == ordered[index - 1].record.term) return child;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (index > 0) const SizedBox(height: 22),
          ArrangementTermHeading(
            term: term,
            count: counts[term]!,
            label: '实验',
            unit: '项',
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

  Widget _empty() {
    const empty = ArrangementEmptyState(title: '实验安排', synced: true);
    if (loading && !hasCachedResult) {
      if (!showLoadingIndicator) return const SizedBox.shrink();
      return const SmartWorkLoading(message: '正在读取实验安排');
    }
    if (error == null || loading) return empty;
    return Column(
      children: [
        if (hasCachedResult) empty else const SizedBox(height: 48),
        const Text(
          '实验安排暂时无法读取',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 16),
        ArrangementActionButton(label: '重新读取', onPressed: onRetry),
        const SizedBox(height: 48),
      ],
    );
  }
}

class _ExperimentRow extends StatelessWidget {
  const _ExperimentRow(this.record, this.week, this.timing);

  final ExperimentRecord record;
  final int? week;
  final String timing;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final compact = EcjtuMetrics.isCompact(MediaQuery.sizeOf(context));
    final muted = EcjtuColors.mutedFrom(
      context,
      dark ? EcjtuColors.darkTextSecondary : const Color(0xFF667B8E),
    );
    return ArrangementRecordRow(
      timingWidth: compact ? 72 : 92,
      background: record.isCompleted
          ? (EcjtuColors.surfaceFrom(
              context,
              dark ? const Color(0xFF25303B) : const Color(0xFFF0F3F5),
            ))
          : null,
      timing: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            week == null ? '实验' : '第${week}周',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: record.isCompleted ? muted : const Color(0xFF155F91),
              fontSize: compact ? 16 : 18,
              fontWeight: FontWeight.w700,
              height: 1.3,
            ),
          ),
          if (timing.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              timing,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: const Color(0xFF7A8D9B),
                fontSize: compact ? 12 : 14,
              ),
            ),
          ],
          if (record.isCompleted)
            Text(
              '已做',
              style: TextStyle(color: muted, fontSize: compact ? 12 : 14),
            ),
        ],
      ),
      title: record.name,
      subtitle: [
        record.course,
        record.courseType,
      ].where((value) => value.trim().isNotEmpty).join(' · '),
      details: Text(
        record.location.replaceAll(';', ' · '),
        style: arrangementStrongText(context, compact ? 12 : 15),
      ),
      meta: [
        record.method,
        if (record.batch.isNotEmpty) '第${record.batch}批',
        record.teacher,
      ].where((value) => value.trim().isNotEmpty).join(' · '),
    );
  }
}

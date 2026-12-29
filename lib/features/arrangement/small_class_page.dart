import '../../widgets/mobile_glass_search.dart';
import 'package:huazhu/widgets/ecjtu_text_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import '../../theme/ecjtu_theme.dart';
import '../../widgets/ecjtu_page.dart';
import '../../widgets/ecjtu_select_box.dart';
import '../../widgets/ecjtu_text_context_menu.dart';
import '../workbench/smart_work_widgets.dart';
import 'arrangement_models.dart';
import 'small_class_models.dart';

class SmallClassPage extends StatefulWidget {
  const SmallClassPage({
    super.key,
    required this.snapshot,
    required this.onBack,
    this.currentTerm,
    this.loading = false,
    this.error,
    this.onRequest,
    this.ownsScroll = false,
  });
  final ArrangementSnapshot snapshot;
  final VoidCallback onBack;
  final String? currentTerm, error;
  final bool loading;
  final bool ownsScroll;
  final VoidCallback? onRequest;
  @override
  State<SmallClassPage> createState() => _SmallClassPageState();
}

class _SmallClassPageState extends State<SmallClassPage> {
  String _term = 'all';
  String _query = '';
  final _scroll = ScrollController();
  late List<SmallClassEntry> _entries;
  late List<String> _terms;

  void _indexCourses() {
    _entries = smallClassEntries(widget.snapshot);
    _terms = {
      ...widget.snapshot.registrationTerms,
      ...widget.snapshot.scheduleTerms,
      if (widget.currentTerm?.isNotEmpty == true) widget.currentTerm!,
    }.toList()..sort((a, b) => b.compareTo(a));
  }

  @override
  void didUpdateWidget(covariant SmallClassPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(widget.snapshot.schedules, oldWidget.snapshot.schedules) ||
        !identical(widget.snapshot.registrations, oldWidget.snapshot.registrations) ||
        widget.currentTerm != oldWidget.currentTerm) {
      _indexCourses();
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _term = widget.currentTerm ?? 'all';
    _indexCourses();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onRequest?.call();
    });
  }

  @override
  Widget build(BuildContext context) {
    final selected = _terms.contains(_term) ? _term : 'all';
    final query = _query.trim().toLowerCase();
    final rows = widget.loading ? const <SmallClassEntry>[] : _entries
        .where(
          (entry) =>
              (selected == 'all' || entry.term == selected) &&
              (query.isEmpty ||
                  ('${entry.course} ${entry.code}').toLowerCase().contains(query)),
        )
        .toList(growable: false);
    final header = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SmartWorkPageHeader(
          title: '小班序号查询',
          backTitle: '返回教务工具',
          onBack: widget.onBack,
        ),
        SizedBox(height: EcjtuMetrics.pageHeaderGapFor(context)),
        Row(
          children: [
            SizedBox(
              width: 140,
              child: EcjtuSelectBox<String>(
                compactMenu: true,
                value: selected,
                items: ['all', ..._terms],
                labelBuilder: (value) => value == 'all' ? '全部学期' : value,
                onChanged: (value) => setState(() => _term = value),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Visibility(
                visible: widget.loading,
                maintainSize: true,
                maintainState: true,
                maintainAnimation: true,
                child: const SmartWorkLoadingText(
                  message: '正在查询小班序号',
                  maxLines: 1,
                ),
              ),
            ),
          ],
        ),
        SizedBox(height: EcjtuMetrics.phoneLayout(context) ? 4 : 12),
        if (EcjtuMetrics.phoneLayout(context))
          MobileGlassSearch(
            key: const ValueKey('small-class-course-search'),
            placeholder: '搜索课程',
            onChanged: (value) => setState(() => _query = value),
          )
        else
          SizedBox(
            height: 36,
            child: EcjtuTextField(
              key: const ValueKey('small-class-course-search'),
              textAlignVertical: TextAlignVertical.center,
              contextMenuBuilder: buildEcjtuPlatformTextContextMenu,
              onChanged: (value) => setState(() => _query = value),
              style: Theme.of(context).textTheme.bodyMedium,
              decoration: const InputDecoration(
                hintText: '搜索课程',
                isDense: true,
                prefixIcon: Icon(Icons.search, size: 18),
                contentPadding: EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 0,
                ),
              ),
            ),
          ),
        SizedBox(
          height: EcjtuMetrics.phoneLayout(context)
              ? 4
              : EcjtuMetrics.pageHeaderGapFor(context),
        ),
        if (widget.error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: SmartWorkInlineMessage(message: widget.error!, error: true),
          ),
        if (rows.isEmpty && !widget.loading && widget.error == null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Text(
              _query.trim().isNotEmpty ? '未找到相关课程' : '暂无小班序号',
              textAlign: TextAlign.center,
            ),
          ),
      ],
    );
    if (!widget.ownsScroll) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [header, for (final item in rows) _course(context, item)],
      );
    }
    return EcjtuPageSlivers(
      controller: _scroll,
      contentFrameMaxWidth: 1580,
      scrollCacheExtent: const ScrollCacheExtent.viewport(.5),
      slivers: [
        SliverToBoxAdapter(child: header),
        SliverList.builder(
          itemCount: rows.length,
          itemBuilder: (context, index) => _course(context, rows[index]),
        ),
      ],
    );
  }

  Widget _course(BuildContext context, SmallClassEntry item) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: EcjtuCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    item.course,
                    style: Theme.of(context).textTheme.titleSmall
                        ?.copyWith(fontWeight: FontWeight.w600),
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  item.term,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            SelectableText(
              fullSmallClassLabel(
                full: item.full,
                small: item.small,
                number: item.number,
              ),
              contextMenuBuilder: buildEcjtuPlatformTextContextMenu,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

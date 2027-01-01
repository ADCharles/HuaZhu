import '../../theme/source_han_fonts.dart';
import '../../widgets/mobile_glass_search.dart';
import 'dart:async';
import '../workbench/smart_work_widgets.dart';
import '../../widgets/ecjtu_ios_search_navigation.dart';
import '../../widgets/ecjtu_search_reveal.dart';
import '../../platform/ios_platform.dart';
import 'package:huazhu/widgets/ecjtu_text_field.dart';
import 'package:huazhu/widgets/ecjtu_text_context_menu.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;

import '../../theme/ecjtu_theme.dart';
import '../../widgets/ecjtu_icon.dart';
import '../../widgets/ecjtu_mobile_insets.dart';
import '../../widgets/ecjtu_page.dart';
import '../../widgets/ecjtu_select_box.dart';
import 'score_models.dart';

const _scoreDetailsFontFamily = sourceHanFamily;

class ScoreDetailsPage extends StatefulWidget {
  const ScoreDetailsPage({
    super.key,
    required this.snapshot,
    required this.onBack,
    this.onRequestDetails,
    this.active = true,
  });

  final ScoreSnapshot snapshot;
  final bool active;
  final Future<void>? Function()? onRequestDetails;
  final VoidCallback onBack;

  @override
  State<ScoreDetailsPage> createState() => _ScoreDetailsPageState();
}

class _ScoreDetailsPageState extends State<ScoreDetailsPage> {
  final _resultsEndKey = GlobalKey();
  String _selectedFilter = 'all';
  final _searchNames = Expando<String>();
  String _query = '';
  final _searchOpen = ValueNotifier<bool>(false);
  final _searchFocus = FocusNode();
  bool _searchClosing = false;
  bool _loading = false;
  String? _error;
  final _scroll = ScrollController(keepScrollOffset: false);
  double? _searchOffset;
  ScoreSnapshot? _snapshot;
  late List<String> _terms;
  late List<String> _filters;
  (String, String)? _selection;
  _ScoreDetailRows? _rows;
  _ScoreDetailsHeader? _header;
  late final _title = RepaintBoundary(
    child: EcjtuSubpageTitle(
      title: '成绩详情',
      backTitle: '返回成绩',
      onBack: () {
        _anchorSearch(false);
        widget.onBack();
      },
    ),
  );

  @override
  void dispose() {
    _scroll.dispose();
    _searchOpen.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    if (widget.active) unawaited(_load());
  }

  @override
  void didUpdateWidget(ScoreDetailsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active) unawaited(_load());
  }

  Future<void> _load() async {
    final request = widget.onRequestDetails;
    if (_loading || request == null) return;
    try {
      final pending = request();
      if (pending == null) {
        if (_error != null) setState(() => _error = null);
        return;
      }
      setState(() {
        _loading = true;
        _error = null;
      });
      await pending;
    } catch (error) {
      if (mounted)
        setState(
          () => _error = error.toString().replaceFirst('Bad state: ', ''),
        );
    } finally {
      if (mounted && _loading) setState(() => _loading = false);
    }
  }

  void _anchorSearch(bool active) {
    if (_scroll.hasClients) {
      _searchOffset = active ? (_searchOffset ?? _scroll.offset) : null;
      return;
    }
    EcjtuPageScrollAnchor(
      active,
      contentEndKey: active ? _resultsEndKey : null,
    ).dispatch(context);
  }

  void _updateQuery(String value) {
    if (_query == value) return;
    final active = value.trim().isNotEmpty;
    if (active != _query.trim().isNotEmpty) _anchorSearch(active);
    setState(() => _query = value);
  }

  void _updateResults() {
    if (!identical(_snapshot, widget.snapshot)) {
      if (_snapshot?.studentId != widget.snapshot.studentId) {
        _rows = null;
        _selectedFilter = 'all';
      }
      _snapshot = widget.snapshot;
      _terms = widget.snapshot.detailTerms;
      final years =
          _terms.map(_yearOf).where((year) => year.isNotEmpty).toSet().toList()
            ..sort((left, right) => right.compareTo(left));
      _filters = ['all', ...years.map((year) => 'year:$year'), ..._terms];
      if (!_filters.contains(_selectedFilter)) _selectedFilter = 'all';
      _selection = null;
    }
    final selectedFilter = _selectedFilter;
    final query = _query.trim().toLowerCase();
    if (_selection == (selectedFilter, query)) return;
    _selection = (selectedFilter, query);
    final published = <ScoreDetailRecord>[];
    final unpublished = <ScoreDetailRecord>[];
    for (final term in _terms) {
      if (selectedFilter != 'all' &&
          selectedFilter != term &&
          selectedFilter != 'year:${_yearOf(term)}') {
        continue;
      }
      final details = widget.snapshot.details[term];
      if (details == null) continue;
      for (final record in details) {
        if (query.isNotEmpty &&
            !(_searchNames[record] ??= record.courseName.toLowerCase()).contains(query)) {
          continue;
        }
        (record.usualScore.isEmpty ? unpublished : published).add(record);
      }
    }
    final previous = _rows;
    if (published.isEmpty && unpublished.isEmpty) {
      _rows = null;
    } else if (previous == null ||
        !_sameCards(previous.published, published) ||
        !_sameCards(previous.unpublished, unpublished)) {
      _rows = _ScoreDetailRows(published, unpublished);
    }
  }

  // A refresh can parse identical scores into new records. Compare the
  // ordered card contents before replacing the live sliver delegate.
  bool _sameCards(List<ScoreDetailRecord> a, List<ScoreDetailRecord> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      final left = a[i];
      final right = b[i];
      if (identical(left, right)) continue;
      if (left.term != right.term ||
          left.courseCode != right.courseCode ||
          left.courseName != right.courseName ||
          left.usualScore != right.usualScore ||
          left.usualWeight != right.usualWeight ||
          left.finalExamScore != right.finalExamScore ||
          left.finalScore != right.finalScore) {
        return false;
      }
    }
    return true;
  }

  _ScoreDetailsHeader _buildHeader(bool open) {
    final previous = _header;
    if (previous != null &&
        previous.selectedFilter == _selection!.$1 &&
        previous.searchOpen == open &&
        previous.searchClosing == _searchClosing &&
        previous.query == _query &&
        listEquals(previous.filters, _filters)) {
      return previous;
    }
    return _header = _ScoreDetailsHeader(
      filters: _filters,
      selectedFilter: _selection!.$1,
      searchOpen: open,
      searchFocus: _searchFocus,
      searchClosing: _searchClosing,
      onSearchDismissed: () {
        _updateQuery('');
        setState(() => _searchClosing = false);
      },
      query: _query,
      title: _title,
      onFilterChanged: (value) {
        _anchorSearch(_query.trim().isNotEmpty);
        setState(() => _selectedFilter = value);
      },
      onSearchToggle: () {
        if (_searchClosing) return;
        final opening = !_searchOpen.value;
        if (!opening) {
          if (EcjtuIosSearchNavigation.supported) {
            _anchorSearch(false);
            _searchClosing = true;
          } else {
            _updateQuery('');
          }
        }
        _searchOpen.value = opening;
      },
      onQueryChanged: _updateQuery,
    );
  }

  @override
  Widget build(BuildContext context) {
    _updateResults();
    final rows = _rows;
    final header = RepaintBoundary(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ValueListenableBuilder<bool>(
            valueListenable: _searchOpen,
            builder: (_, open, _) => _buildHeader(open),
          ),
          if (rows != null || _loading)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Text(
                _loading ? '正在获取成绩详情…' : '',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  height: 1.4,
                ),
              ),
            )
          else
            SizedBox(height: EcjtuMetrics.pageHeaderGapFor(context)),
          if (_error != null) ...[
            SmartWorkLoadingText(message: _error!),
            EcjtuDialogAction(
              label: '重试',
              onPressed: _loading ? null : _load,
            ),
          ],
          if (!_loading && _error == null && rows == null)
            _ScoreDetailsEmpty(
              message: _terms.isEmpty ? '暂无成绩详情' : '该范围暂无成绩详情',
            ),
        ],
      ),
    );
    Widget? viewport;
    double? lastBottom;
    return LayoutBuilder(
      builder: (context, constraints) {
        if (!constraints.hasBoundedHeight) {
          return Column(
            key: _resultsEndKey,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [header, if (rows != null) rows.column],
          );
        }
        final size = constraints.biggest;
        final metrics = EcjtuMetrics.columnForContext(context, size);
        final bottom = metrics.bottomPadding + EcjtuMobileInsets.bottomOf(context);
        // Let the existing viewport absorb keyboard height changes.
        if (viewport != null && lastBottom == bottom) return viewport!;
        lastBottom = bottom;
        final anchor = _searchOffset;
        return viewport = EcjtuPageSlivers(
          controller: _scroll,
          contentFrameMaxWidth: 1580,
          scrollCacheExtent: const ScrollCacheExtent.viewport(.5),
          slivers: [
            SliverToBoxAdapter(child: header),
            if (rows != null) rows.sliver,
            if (anchor != null && anchor > 0)
              SliverLayoutBuilder(
                builder: (context, constraints) {
                  // Keep a short result set from pushing the search field down.
                  final gap = anchor + constraints.viewportMainAxisExtent -
                      constraints.precedingScrollExtent - bottom;
                  return SliverToBoxAdapter(
                    child: SizedBox(height: gap > 0 ? gap : 0),
                  );
                },
              ),
          ],
        );
      },
    );
  }

  static final _yearPattern = RegExp(r'^(20\d{2})\.[12]$');

  String _yearOf(String term) => _yearPattern.firstMatch(term)?.group(1) ?? '';
}

class _ScoreDetailsHeader extends StatelessWidget {
  const _ScoreDetailsHeader({
    required this.filters,
    required this.selectedFilter,
    required this.searchOpen,
    required this.searchFocus,
    required this.searchClosing,
    required this.onSearchDismissed,
    required this.query,
    required this.title,
    required this.onFilterChanged,
    required this.onSearchToggle,
    required this.onQueryChanged,
  });

  final List<String> filters;
  final String selectedFilter;
  final bool searchOpen, searchClosing;
  final FocusNode searchFocus;
  final VoidCallback onSearchDismissed;
  final String query;
  final Widget title;
  final ValueChanged<String> onFilterChanged;
  final VoidCallback onSearchToggle;
  final ValueChanged<String> onQueryChanged;

  @override
  Widget build(BuildContext context) {
    final size = Size.fromWidth(MediaQuery.widthOf(context));
    final filterFontSize = EcjtuMetrics.fontSmallFor(size);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        title,
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (context, constraints) {
            final inline =
                !EcjtuMetrics.phoneLayout(context) && constraints.maxWidth >= (filters.length > 1 ? 360 : 260);
            final field = _ScoreDetailsSearchField(
              focusNode: searchFocus,
              value: query,
              onChanged: onQueryChanged,
              active: searchOpen,
              onDismissed: onSearchDismissed,
              onClosed: () {
                if (searchOpen) onSearchToggle();
              },
            );
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    _ScoreDetailsSearchButton(
                      active: searchOpen,
                      retainWhenActive: inline,
                      locked: searchClosing,
                      onPressed: onSearchToggle,
                    ),
                    if (inline) ...[
                      const SizedBox(width: 8),
                      Expanded(
                        child: EcjtuSearchReveal(
                          visible: searchOpen,
                          focusNode: searchFocus,
                          deferAndroidKeyboard: true,
                          fadeOnClose: false,
                          inline: true,
                          child: field,
                        ),
                      ),
                    ] else
                      const Spacer(),
                    if (filters.length > 1) ...[
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 150,
                        child: EcjtuSelectBox<String>(
                          compactMenu: true,
                          value: selectedFilter,
                          items: filters,
                          labelBuilder: _filterLabel,
                          onChanged: onFilterChanged,
                          fontSize: filterFontSize,
                        ),
                      ),
                    ],
                  ],
                ),
                if (!inline)
                  EcjtuSearchReveal(
                    visible: searchOpen,
                    focusNode: searchFocus,
                    deferAndroidKeyboard: true,
                    fadeOnClose: false,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: field,
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }

  String _filterLabel(String value) {
    if (value == 'all') return '全部成绩';
    if (value.startsWith('year:')) return '${value.substring(5)} 学年';
    return value;
  }
}

class _ScoreDetailsSearchButton extends StatelessWidget {
  const _ScoreDetailsSearchButton({
    required this.active,
    required this.onPressed,
    this.locked = false,
    this.retainWhenActive = false,
  });

  final bool active, locked, retainWhenActive;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    if (EcjtuMetrics.phoneLayout(context) || EcjtuIosSearchNavigation.supported) {
      return TextFieldTapRegion(
        enabled: Theme.of(context).platform == TargetPlatform.android,
        child: EcjtuSearchAction(
          active: active,
          label: '搜索课程',
          locked: locked,
          retainWhenActive: retainWhenActive,
          onPressed: onPressed,
        ),
      );
    }
    final dark = Theme.of(context).brightness == Brightness.dark;
    final normalBackground = EcjtuColors.surfaceFrom(
      context,
      (dark ? const Color(0xFF16263D) : const Color(0xFFF2F8FC)),
    );
    final activeBackground = EcjtuColors.hoverFrom(
      context,
      (dark ? const Color(0xFF1B3553) : const Color(0xFFE4F1F8)),
    );
    final normalBorder = EcjtuColors.borderFrom(
      context,
      (dark ? const Color(0xFF3B5878) : const Color(0xFFA9C9DC)),
    );
    final activeBorder = dark
        ? const Color(0xFF5CA7E8)
        : const Color(0xFF287AA8);
    final foreground = EcjtuColors.textFrom(
      context,
      dark ? const Color(0xFFD9EBFF) : const Color(0xFF275B7A),
    );
    return SizedBox(
      width: 34,
      height: 34,
      child: IconButton(
        tooltip: '搜索课程',
        onPressed: onPressed,
        icon: EcjtuIcon('smart_work_search.svg', size: 16, color: foreground),
        padding: EdgeInsets.zero,
        style: ButtonStyle(
          fixedSize: const WidgetStatePropertyAll(Size(34, 34)),
          minimumSize: const WidgetStatePropertyAll(Size(34, 34)),
          padding: const WidgetStatePropertyAll(EdgeInsets.zero),
          foregroundColor: WidgetStatePropertyAll(foreground),
          backgroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.hovered) || active
                ? activeBackground
                : normalBackground,
          ),
          side: WidgetStateProperty.resolveWith(
            (states) => BorderSide(
              color: states.contains(WidgetState.hovered) || active
                  ? activeBorder
                  : normalBorder,
            ),
          ),
          shape: const WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.all(Radius.circular(7)),
            ),
          ),
          overlayColor: const WidgetStatePropertyAll(Colors.transparent),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
      ),
    );
  }
}

class _ScoreDetailsSearchField extends StatefulWidget {
  const _ScoreDetailsSearchField({
    required this.focusNode,
    required this.value,
    required this.onChanged,
    required this.active,
    this.onClosed,
    this.onDismissed,
  });

  final FocusNode focusNode;
  final String value;
  final bool active;
  final VoidCallback? onClosed, onDismissed;
  final ValueChanged<String> onChanged;

  @override
  State<_ScoreDetailsSearchField> createState() =>
      _ScoreDetailsSearchFieldState();
}

class _ScoreDetailsSearchFieldState extends State<_ScoreDetailsSearchField> {
  late final _mobileField = RepaintBoundary(
    child: MobileGlassSearch(
      placeholder: '搜索课程',
      controller: _controller,
      focusNode: _focus,
    ),
  );
  FocusNode get _focus => widget.focusNode;
  late final TextEditingController _controller = TextEditingController(
    text: widget.value,
  );

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onEditingChanged);
  }

  void _onEditingChanged() {
    if (!widget.active) return;
    final editing = _controller.value;
    if (editing.composing.isValid && !editing.composing.isCollapsed) {
      final composing = editing.composing.textInside(editing.text);
      if (RegExp(r'^[a-zA-Z\s]+$').hasMatch(composing)) return;
    }
    if (editing.text != widget.value) widget.onChanged(editing.text);
  }

  @override
  void didUpdateWidget(covariant _ScoreDetailsSearchField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if ((oldWidget.active != widget.active || oldWidget.value != widget.value) &&
        _controller.text != widget.value) {
      _controller.value = TextEditingValue(
        text: widget.value,
        selection: TextSelection.collapsed(offset: widget.value.length),
      );
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (EcjtuIosSearchNavigation.supported) {
      return EcjtuIosSearchNavigation(
        fadeOnClose: false,
        height: IosPlatform.info.isPad ? 34 : 44,
        title: '搜索',
        query: widget.value,
        expanded: true,
        active: widget.active,
        onDismissed: widget.onDismissed,
        onQueryChanged: widget.onChanged,
        onActiveChanged: (active) {
          if (!active) widget.onClosed?.call();
        },
      );
    }

    if (EcjtuMetrics.phoneLayout(context)) return _mobileField;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return SizedBox(
      height: EcjtuTextField.usesSystemSearch ? 44 : 34,
      child: EcjtuTextField(
        controller: _controller,
        focusNode: _focus,
        textAlignVertical: TextAlignVertical.center,
        scrollPadding: EdgeInsets.zero,
        style: TextStyle(
          color: EcjtuColors.textFrom(
            context,
            (EcjtuColors.textFrom(
              context,
              dark ? const Color(0xFFE1EDFF) : const Color(0xFF223549),
            )),
          ),
          fontSize: EcjtuMetrics.fontSmallFor(MediaQuery.sizeOf(context)),
          height: 1.2,
        ),
        decoration: InputDecoration(
          hintText: '搜索课程',
          constraints: const BoxConstraints.tightFor(height: 34),
          hintStyle: TextStyle(
            color: EcjtuColors.mutedFrom(
              context,
              (EcjtuColors.mutedFrom(
                context,
                dark ? const Color(0xFF9EACC3) : const Color(0xFF667B8E),
              )),
            ),
            fontSize: EcjtuMetrics.fontSmallFor(MediaQuery.sizeOf(context)),
          ),
          // Dense decoration shrinks the painted border even with a tight outer height.
          isDense: false,
          filled: true,
          fillColor: EcjtuColors.surfaceFrom(
            context,
            dark ? const Color(0xFF14263A) : Colors.white,
          ),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 11,
            vertical: 0,
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(7),
            borderSide: BorderSide(
              color: dark ? const Color(0xFF426B83) : const Color(0xFFB9CFDD),
            ),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(7),
            borderSide: BorderSide(
              color: dark ? const Color(0xFF426B83) : const Color(0xFFB9CFDD),
            ),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(7),
            borderSide: BorderSide(
              color: Theme.of(
                context,
              ).colorScheme.primary.withValues(alpha: .55),
              width: 2,
            ),
          ),
        ),

        contextMenuBuilder: buildEcjtuPlatformTextContextMenu,
      ),
    );
  }
}

class _ScoreDetailRows {
  _ScoreDetailRows(this.published, this.unpublished);

  final List<ScoreDetailRecord> published;
  final List<ScoreDetailRecord> unpublished;

  late final Widget column = LayoutBuilder(
    builder: (context, constraints) =>
        _buildRows(_columnsFor(constraints.maxWidth), lazy: false),
  );

  late final Widget sliver = _buildSliver();

  int _columnsFor(double width) => width <= 620 ? 1 : width <= 980 ? 2 : 3;

  Widget _buildSliver() {
    // Sliver constraints also change on scroll. Keep the delegate across offsets.
    int? columns;
    Widget? list;
    return SliverLayoutBuilder(
      builder: (context, constraints) {
        final count = _columnsFor(constraints.crossAxisExtent);
        if (columns == count) return list!;
        columns = count;
        return list = _buildRows(count, lazy: true);
      },
    );
  }

  Widget _buildRows(int columns, {required bool lazy}) {
    int rowCount(int length) => (length + columns - 1) ~/ columns;
    final split = rowCount(published.length);
    final count = split + rowCount(unpublished.length);

    Widget row(int index) {
      final records = index < split ? published : unpublished;
      final start = (index < split ? index : index - split) * columns;
      final child = columns == 1
          ? _ScoreDetailCard(record: records[start])
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 12,
              children: [
                for (var i = start; i < start + columns; i++)
                  Expanded(
                    child: i < records.length
                        ? _ScoreDetailCard(record: records[i])
                        : const SizedBox.shrink(),
                  ),
              ],
            );
      if (index == 0) return child;
      return Padding(
        padding: EdgeInsets.only(top: index == split ? 16 : 12),
        child: child,
      );
    }

    if (lazy) {
      return SliverList.builder(
        itemCount: count,
        addAutomaticKeepAlives: false,
        addRepaintBoundaries: true,
        itemBuilder: (context, index) => row(index),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < count; i++) RepaintBoundary(child: row(i)),
      ],
    );
  }
}

class _ScoreDetailCard extends StatelessWidget {
  const _ScoreDetailCard({required this.record});

  final ScoreDetailRecord record;

  @override
  Widget build(BuildContext context) {
    final size = Size.fromWidth(MediaQuery.widthOf(context));
    final titleFontSize = EcjtuMetrics.fontSmallFor(size);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final fields = _fields(record);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
      decoration: BoxDecoration(
        color: EcjtuColors.surfaceFor(context),
        border: Border.all(color: EcjtuColors.borderFor(context)),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            record.courseName,
            softWrap: true,
            style: TextStyle(
              color: EcjtuColors.textFrom(
                context,
                dark ? const Color(0xFFEDF4FF) : EcjtuColors.textPrimary,
              ),
              fontSize: titleFontSize,
              fontWeight: FontWeight.w700,
              fontFamily: _scoreDetailsFontFamily,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 9),
          _ScoreDetailFields(fields: fields),
        ],
      ),
    );
  }

  List<(String, String)> _fields(ScoreDetailRecord record) {
    final fields = <(String, String)>[];
    if (record.usualScore.isNotEmpty) {
      fields.add(('平时成绩', record.usualScore));
      if (record.usualWeight.isNotEmpty) {
        fields.add(('平时成绩占比', '${record.usualWeight}%'));
      }
      if (record.finalExamScore.isNotEmpty) {
        fields.add(('期末成绩', record.finalExamScore));
      }
    } else {
      fields.add(('说明', '教师未公开平时成绩'));
    }
    fields.add(('总评成绩', record.finalScore.isEmpty ? '未公布' : record.finalScore));
    return fields;
  }
}

class _ScoreDetailFields extends StatelessWidget {
  const _ScoreDetailFields({required this.fields});

  final List<(String, String)> fields;

  @override
  Widget build(BuildContext context) {
    final size = Size.fromWidth(MediaQuery.widthOf(context));
    final dark = Theme.of(context).brightness == Brightness.dark;
    final labelStyle = TextStyle(
      color: EcjtuColors.mutedFor(context),
      fontSize: EcjtuMetrics.fontCaptionFor(size),
      fontFamily: _scoreDetailsFontFamily,
    );
    final valueStyle = TextStyle(
      color: EcjtuColors.textFrom(
        context,
        dark ? const Color(0xFFEDF4FF) : EcjtuColors.textPrimary,
      ),
      fontSize: EcjtuMetrics.fontSmallFor(size),
      fontWeight: FontWeight.w700,
      fontFamily: _scoreDetailsFontFamily,
    );
    Widget field(int index) {
      if (index >= fields.length) return const SizedBox.shrink();
      final (label, value) = fields[index];
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, softWrap: true, style: labelStyle),
          const SizedBox(height: 3),
          Text(value, softWrap: true, style: valueStyle),
        ],
      );
    }

    return Column(
      spacing: 10,
      children: [
        for (var i = 0; i < fields.length; i += 2)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 16,
            children: [
              Expanded(child: field(i)),
              Expanded(child: field(i + 1)),
            ],
          ),
      ],
    );
  }
}

class _ScoreDetailsEmpty extends StatelessWidget {
  const _ScoreDetailsEmpty({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 76),
      child: Center(
        child: Text(
          message,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: EcjtuColors.mutedFrom(
              context,
              dark ? const Color(0xFFA9B8D0) : const Color(0xFF98A2B3),
            ),
            fontSize: EcjtuMetrics.fontLabelFor(MediaQuery.sizeOf(context)),
            height: 1,
          ),
        ),
      ),
    );
  }
}

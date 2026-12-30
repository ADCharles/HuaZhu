import 'arrangement_controls.dart';
import 'package:flutter/gestures.dart';
import 'dart:ui' show PointerDeviceKind;
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/foundation.dart' show listEquals;

import '../../theme/ecjtu_theme.dart';
import '../../theme/ecjtu_control_palette.dart';
import 'arrangement_models.dart';
import 'arrangement_visuals.dart';
import 'small_class_models.dart';

class ScheduleView extends StatelessWidget {
  const ScheduleView({
    super.key,
    required this.records,
    required this.term,
    required this.week,
    required this.day,
    required this.showHours,
    required this.showCredit,
    required this.showSmallClass,
    this.onRequestSync,
    this.compactOverride,
    this.onDayStep,
    this.onViewDetails,
  });

  final List<ScheduleRecord> records;
  final String? term;
  final int? week;
  final int day;
  final bool showHours;
  final bool showCredit;
  final bool showSmallClass;
  final VoidCallback? onRequestSync;
  final bool? compactOverride;
  final ValueChanged<int>? onDayStep;
  final ValueChanged<ScheduleRecord>? onViewDetails;

  @override
  Widget build(BuildContext context) {
    final filtered = records
        .where(
          (record) =>
              (term == null || record.term == term) &&
              !record.noScheduledTime &&
              record.occursInWeek(week),
        )
        .toList(growable: false);
    if (compactOverride ?? EcjtuMetrics.isCompact(MediaQuery.sizeOf(context))) {
      final schedule = _ScheduleDetailsScope(
        callback: onViewDetails,
        child: _CompactSchedule(
          records: filtered,
          day: day,
          showHours: showHours,
          showCredit: showCredit,
          showSmallClass: showSmallClass,
        ),
      );
      return onDayStep == null ? schedule : _DaySwipe(onStep: onDayStep!, child: schedule);
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final scale = EcjtuMetrics.phoneLayout(context) ? .82 : 1.0;
        final child = _ScheduleDetailsScope(
          callback: onViewDetails,
          child: _FullSchedule(
            records: filtered,
            showHours: showHours,
            showCredit: showCredit,
            showSmallClass: showSmallClass,
          ),
        );
        return Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: constraints.maxWidth,
            child: FittedBox(
              alignment: Alignment.topLeft,
              fit: BoxFit.scaleDown,
              child: SizedBox(
                width: constraints.maxWidth / scale,
                child: child,
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ScheduleDetailsScope extends InheritedWidget {
  const _ScheduleDetailsScope({required this.callback, required super.child});
  final ValueChanged<ScheduleRecord>? callback;
  static ValueChanged<ScheduleRecord>? of(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<_ScheduleDetailsScope>()
      ?.callback;
  @override
  bool updateShouldNotify(_ScheduleDetailsScope oldWidget) =>
      callback != oldWidget.callback;
}

class _CompactSchedule extends StatefulWidget {
  const _CompactSchedule({
    required this.records,
    required this.day,
    required this.showHours,
    required this.showCredit,
    required this.showSmallClass,
  });
  final List<ScheduleRecord> records;
  final int day;
  final bool showHours, showCredit, showSmallClass;

  @override
  State<_CompactSchedule> createState() => _CompactScheduleState();
}

class _CompactScheduleState extends State<_CompactSchedule> {
  late List<ScheduleRecord> _grouped = _groupRecords(widget.records);
  final _slots = <(int, int), List<_CompactCourse>>{};
  final _measurements = <(String, bool), double>{};
  Object? _geometry;
  (bool, bool, bool)? _fields;
  double _slotHeight = 66;
  int _last = 10;

  @override
  void initState() {
    super.initState();
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    super.dispose();
  }

  void _fontsChanged() => setState(() => _geometry = null);

  @override
  void didUpdateWidget(_CompactSchedule oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!listEquals(oldWidget.records, widget.records)) {
      _grouped = _groupRecords(widget.records);
      _geometry = null;
    }
  }

  // All days share the tallest slot. Only a change to the week or its text
  // geometry needs another measurement pass.
  void _layoutWeek(BuildContext context, double width, bool compact) {
    final hasDetails = _ScheduleDetailsScope.of(context) != null;
    final titleStyle = _courseTitle(context, compact ? 14 : 15);
    final detailStyle = _courseDetail(context, compact ? 11 : 14);
    final direction = Directionality.of(context);
    final scaler = MediaQuery.textScalerOf(context);
    final geometry = (
      width,
      hasDetails,
      titleStyle,
      detailStyle,
      direction,
      scaler,
    );
    final fields = (widget.showHours, widget.showCredit, widget.showSmallClass);
    if (geometry != _geometry) {
      _measurements.clear();
    } else if (fields == _fields) {
      return;
    }

    final painter = TextPainter(textDirection: direction, textScaler: scaler);
    double measure(String text, {bool title = false}) {
      final key = (text, title);
      final cached = _measurements[key];
      if (cached != null) return cached;
      final available = width - (title && hasDetails ? 106 : 0);
      painter.text = TextSpan(text: text, style: title ? titleStyle : detailStyle);
      painter.layout(maxWidth: math.max(1, available));
      return _measurements[key] = painter.height;
    }

    _slots.clear();
    _last = 10;
    final heights = <(int, int), double>{};
    for (final record in _grouped) {
      final title = measure(record.courseName, title: true);
      final details = _compactDetails(record);
      final supplement = _compactSupplement(
        record,
        widget.showHours,
        widget.showCredit,
        widget.showSmallClass,
      );
      final height =
          32 +
          math.max(title, hasDetails ? 32.0 : 0.0) +
          (details.isEmpty ? 0.0 : 5 + measure(details)) +
          (supplement.isEmpty ? 0.0 : 6 + measure(supplement));
      final slot = (record.weekday, (record.sectionStart - 1) ~/ 2);
      heights[slot] =
          (heights[slot] ?? 0) + math.max(58, height).ceilToDouble() + 7;
      if (record.sectionStart > 10) _last = 12;
      if (record.sectionStart < 1) continue;
      _slots
          .putIfAbsent(slot, () => [])
          .add(
            _CompactCourse(
              record: record,
              details: details,
              supplement: supplement,
              titleStyle: titleStyle,
              detailStyle: detailStyle,
            ),
          );
    }
    painter.dispose();
    _slotHeight = heights.values.fold<double>(
      66,
      (height, value) => math.max(height, value - 7),
    );
    _geometry = geometry;
    _fields = fields;
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final compact =
          EcjtuMetrics.phoneLayout(context) ||
          EcjtuMetrics.isCompact(MediaQuery.sizeOf(context));
      _layoutWeek(context, math.max(1.0, constraints.maxWidth - 46 - 32), compact);
      final periodStyle = TextStyle(
        color: const Color(0xFF98A2B3),
        fontSize: compact ? 12 : 14,
        height: 1.2,
        letterSpacing: 0,
      );
      final duration = MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 180);
      return Column(
        children: [
          for (var start = 1; start <= _last; start += 2) ...[
            _PeriodSlot(
              start: start,
              end: start + 1,
              height: _slotHeight,
              style: periodStyle,
              duration: duration,
              courses: _slots[(widget.day + 1, start ~/ 2)] ?? const [],
            ),
            if (start < _last - 1) const SizedBox(height: 7),
          ],
        ],
      );
    },
  );
}

String _compactDetails(ScheduleRecord record) => [
  if (record.needsSectionLabel) '${record.sectionLabel}节',
  record.classroom,
  record.teacher,
  record.compactWeekRange,
].where((value) => value.isNotEmpty).join(' · ');

String _compactSupplement(
  ScheduleRecord record,
  bool hours,
  bool credit,
  bool smallClass,
) => [
  if (hours && (record.hours ?? 0) > 0) '${_formatNumber(record.hours!)}学时',
  if (credit && (record.credit ?? 0) > 0) '${_formatNumber(record.credit!)}学分',
  if (smallClass)
    fullSmallClassLabel(
      full: record.smallClassFull,
      small: record.smallClass,
      number: record.smallClassNumber,
    ),
].where((value) => value.isNotEmpty).join(' · ');

class _PeriodSlot extends StatelessWidget {
  const _PeriodSlot({
    required this.start,
    required this.end,
    required this.height,
    required this.style,
    required this.duration,
    required this.courses,
  });

  final int start;
  final int end;
  final double height;
  final TextStyle style;
  final Duration duration;
  final List<_CompactCourse> courses;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: height, end: height),
      duration: duration,
      curve: const Cubic(.25, .1, .25, 1),
      builder: (context, value, child) => SizedBox(
        height: value,
        // Stack clips an overflowing row during a resize, but lets the
        // shadows paint into the gaps when the cards fit the slot.
        child: Stack(
          children: [Positioned(top: 0, left: 0, right: 0, child: child!)],
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 46,
            child: Padding(
              padding: const EdgeInsets.only(top: 17),
              child: Text(
                '$start–$end',
                textAlign: TextAlign.center,
                style: style,
              ),
            ),
          ),
          if (courses.isEmpty)
            const Expanded(child: SizedBox(height: 66))
          else
            Expanded(
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 66),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var index = 0; index < courses.length; index++) ...[
                      courses[index],
                      if (index < courses.length - 1) const SizedBox(height: 7),
                    ],
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _CompactCourse extends StatelessWidget {
  const _CompactCourse({
    required this.record,
    required this.details,
    required this.supplement,
    required this.titleStyle,
    required this.detailStyle,
  });

  final ScheduleRecord record;
  final String details;
  final String supplement;
  final TextStyle titleStyle;
  final TextStyle detailStyle;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      constraints: const BoxConstraints(minHeight: 58),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: EcjtuColors.surfaceFrom(
          context,
          dark ? EcjtuColors.darkControlSurface : Colors.white,
        ),
        border: Border.all(color: EcjtuColors.borderFor(context)),
        borderRadius: BorderRadius.circular(7),
        boxShadow: const [
          BoxShadow(
            color: Color.fromRGBO(16, 24, 40, 0.03),
            blurRadius: 2,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  record.courseName,
                  style: titleStyle,
                ),
              ),
              if (_ScheduleDetailsScope.of(context) != null) ...[
                const SizedBox(width: 10),
                SizedBox(
                  width: 96,
                  child: ArrangementActionButton(
                    onPressed: () => _ScheduleDetailsScope.of(context)!(record),
                    label: '查看详情',
                  ),
                ),
              ],
            ],
          ),
          if (details.isNotEmpty) ...[
            const SizedBox(height: 5),
            Text(details, style: detailStyle),
          ],
          _ScheduleSupplement(
            key: const ValueKey('day-schedule-supplement'),
            text: supplement,
            padding: 6,
            textAlign: TextAlign.left,
            style: detailStyle,
          ),
        ],
      ),
    );
  }
}

class _FullSchedule extends StatefulWidget {
  const _FullSchedule({
    required this.records,
    required this.showHours,
    required this.showCredit,
    required this.showSmallClass,
  });

  final List<ScheduleRecord> records;
  final bool showHours;
  final bool showCredit;
  final bool showSmallClass;

  @override
  State<_FullSchedule> createState() => _FullScheduleState();
}

class _FullScheduleState extends State<_FullSchedule> {
  final _horizontalController = ScrollController();
  List<ScheduleRecord>? _groupedSource;
  final _bySlot = <(int, int), List<ScheduleRecord>>{};

  @override
  void dispose() {
    _horizontalController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!listEquals(_groupedSource, widget.records)) {
      _groupedSource = widget.records;
      _bySlot.clear();
      for (final record in _groupRecords(widget.records)) {
        if (record.sectionStart < 1) continue;
        final slot = (record.weekday, (record.sectionStart - 1) ~/ 2);
        _bySlot.putIfAbsent(slot, () => []).add(record);
      }
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final mobile = EcjtuMetrics.phoneLayout(context);
        final compact = mobile || EcjtuMetrics.isCompact(MediaQuery.sizeOf(context));
        final dark = Theme.of(context).brightness == Brightness.dark;
        final palette = EcjtuControlPalette.maybeOf(context);
        final surface = dark
            ? palette?.surface ?? const Color(0xFF0D1525)
            : Colors.white;
        final frame = BorderSide(
          color: dark
              ? palette?.border ?? const Color(0xFF2A3952)
              : EcjtuColors.frameBorder,
        );
        final line = BorderSide(
          color: palette?.border ??
              (dark ? const Color(0xFF2A3952) : EcjtuColors.border),
        );
        final emptyCell = DecoratedBox(
          decoration: BoxDecoration(
            color: surface,
            border: Border(right: line, bottom: line),
          ),
        );
        final minimumWidth = compact ? 760.0 : 900.0;
        final tableWidth = constraints.maxWidth.isFinite
            ? constraints.maxWidth.clamp(minimumWidth, double.infinity)
            : minimumWidth;
        return ScrollConfiguration(
          behavior: ScrollConfiguration.of(context).copyWith(
            dragDevices: const {
              PointerDeviceKind.mouse,
              PointerDeviceKind.touch,
              PointerDeviceKind.stylus,
              PointerDeviceKind.trackpad,
            },
            scrollbars: false,
          ),
          child: SingleChildScrollView(
            controller: _horizontalController,
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.only(bottom: 8),
            child: RepaintBoundary(
              child: Container(
                width: tableWidth,
                decoration: BoxDecoration(
                  color: surface,
                  border: Border(top: frame, left: frame),
                  borderRadius: BorderRadius.circular(6),
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    _headerRow(compact),
                    for (var start = 1; start <= 12; start += 2)
                      _courseRow(start, compact, mobile, emptyCell),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _headerRow(bool compact) {
    return SizedBox(
      height: 50,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _TimetableCell(
            width: compact ? 58 : 76,
            corner: true,
            lightBackgroundColor: Color(0xFFE1EDF3),
            child: Text('节次'),
          ),
          for (
            var index = 0;
            index < ArrangementWeekdayPalette.names.length;
            index++
          )
            Expanded(
              child: _TimetableCell(
                lightTextColor: ArrangementWeekdayPalette.foreground[index],
                lightBackgroundColor:
                    ArrangementWeekdayPalette.background[index],
                child: Text(ArrangementWeekdayPalette.names[index]),
              ),
            ),
        ],
      ),
    );
  }

  Widget _courseRow(int start, bool compact, bool mobile, DecoratedBox emptyCell) {
    Widget cell(int day) {
      final records = _bySlot[(day, start ~/ 2)];
      if (records == null) return emptyCell;
      final column = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: _courseWidgets(records),
      );
      return _TimetableCell(
        header: false,
        horizontalPadding: compact ? 5 : 11,
        decoration: emptyCell.decoration,
        child: mobile ? column : _NaturalHeightCourseCell(child: column),
      );
    }

    final row = Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _TimetableCell(
          width: compact ? 58 : 76,
          period: true,
          child: Text('$start–${start + 1}'),
        ),
        for (var day = 1; day <= 7; day++) Expanded(child: cell(day)),
      ],
    );
    if (mobile)
      return ConstrainedBox(
        key: ValueKey('full-schedule-row-$start'),
        constraints: const BoxConstraints(minHeight: 80),
        child: IntrinsicHeight(child: row),
      );
    return _AnimatedTimetableRow(
      key: ValueKey('full-schedule-row-$start'),
      child: row,
    );
  }

  List<Widget> _courseWidgets(List<ScheduleRecord> records) {
    return [
      for (var index = 0; index < records.length; index++)
        _FullCourse(
          record: records[index],
          separated: index > 0,
          showHours: widget.showHours,
          showCredit: widget.showCredit,
          showSmallClass: widget.showSmallClass,
        ),
    ];
  }
}

class _NaturalHeightCourseCell extends SingleChildRenderObjectWidget {
  const _NaturalHeightCourseCell({required super.child});

  @override
  RenderConstrainedOverflowBox createRenderObject(BuildContext context) =>
      _RenderNaturalHeightCourseCell();
}

class _RenderNaturalHeightCourseCell extends RenderConstrainedOverflowBox {
  _RenderNaturalHeightCourseCell()
    : super(
        minHeight: 0,
        maxHeight: double.infinity,
        fit: OverflowBoxFit.deferToChild,
        alignment: Alignment.center,
      );

  @override
  Size computeDryLayout(BoxConstraints constraints) => constraints.constrain(
    child?.getDryLayout(
          BoxConstraints(
            minWidth: constraints.minWidth,
            maxWidth: constraints.maxWidth,
          ),
        ) ??
        constraints.smallest,
  );
}

class _AnimatedTimetableRow extends StatefulWidget {
  const _AnimatedTimetableRow({
    super.key,
    required this.child,
    this.animateHeight = true,
  });
  final Widget child;
  final bool animateHeight;

  @override
  State<_AnimatedTimetableRow> createState() => _AnimatedTimetableRowState();
}

class _AnimatedTimetableRowState extends State<_AnimatedTimetableRow>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 140),
    value: 1,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ClipRect(
    child: _TimetableRowLayout(
      controller: _controller,
      animate: widget.animateHeight && !MediaQuery.disableAnimationsOf(context),
      child: widget.child,
    ),
  );
}

class _TimetableRowLayout extends SingleChildRenderObjectWidget {
  const _TimetableRowLayout({
    required this.controller,
    required this.animate,
    required super.child,
  });
  final AnimationController controller;
  final bool animate;

  @override
  _RenderTimetableRow createRenderObject(BuildContext context) =>
      _RenderTimetableRow(controller, animate);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderTimetableRow renderObject,
  ) {
    renderObject.animate = animate;
    renderObject.markNeedsLayout();
  }
}

class _RenderTimetableRow extends RenderProxyBox {
  _RenderTimetableRow(this.controller, this.animate) {
    controller.addListener(_tick);
  }
  final AnimationController controller;
  bool animate;
  double? _target, _width;
  double _begin = 116;
  bool _layingOut = false;

  void _tick() {
    if (!_layingOut) markNeedsLayout();
  }

  double _contentHeight(double width) {
    final row = child! as RenderFlex;
    final period = row.firstChild!;
    final periodWidth = period.getMaxIntrinsicWidth(double.infinity);
    final dayWidth = math.max(0.0, (width - periodWidth) / 7);
    var height = 116.0;
    RenderBox? cell = period;
    while (cell != null) {
      final cellWidth = identical(cell, period) ? periodWidth : dayWidth;
      height = math.max(
        height,
        cell.getDryLayout(BoxConstraints.tightFor(width: cellWidth)).height,
      );
      cell = row.childAfter(cell);
    }
    return height;
  }

  @override
  void performLayout() {
    _layingOut = true;
    final width = constraints.maxWidth;
    final target = _contentHeight(width);
    if (_target != target || _width != width) {
      final snap = _target == null || _width != width || !animate;
      _begin = snap ? target : size.height;
      _target = target;
      _width = width;
      if (snap) {
        controller.value = 1;
      } else {
        controller.forward(from: 0);
      }
    }
    final height =
        _begin +
        (_target! - _begin) *
            const Cubic(
              .25,
              .1,
              .25,
              1,
            ).transform(animate ? controller.value : 1);
    size = constraints.constrain(Size(width, height));
    // Stretch the cell frames to the animated extent, not only the outer row.
    child!.layout(BoxConstraints.tight(size), parentUsesSize: true);
    _layingOut = false;
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) => constraints.constrain(
    Size(constraints.maxWidth, _contentHeight(constraints.maxWidth)),
  );

  @override
  void dispose() {
    controller.removeListener(_tick);
    super.dispose();
  }
}

class _FullCourse extends StatelessWidget {
  const _FullCourse({
    required this.record,
    required this.separated,
    required this.showHours,
    required this.showCredit,
    required this.showSmallClass,
  });

  final ScheduleRecord record;
  final bool separated;
  final bool showHours;
  final bool showCredit;
  final bool showSmallClass;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final desktop = !EcjtuMetrics.phoneLayout(context);
    final smallSize = desktop
        ? (size.width >= 1280 ? 16.0 : 14.0)
        : _pluginSmallFontSize(size);
    final captionSize = desktop
        ? (size.width >= 1280 ? 14.0 : 12.0)
        : _pluginCaptionFontSize(size);
    final details = [
      if (record.teacher.isNotEmpty) record.teacher,
      if (record.classroom.isNotEmpty) '@${record.classroom}',
    ].join(' ');
    final weekRange = record.compactWeekRange;
    final range = [
      if (record.needsSectionLabel) '${record.sectionLabel}节',
      if (weekRange.isNotEmpty) '第 $weekRange 周',
      if (record.singleDouble.isNotEmpty) '${record.singleDouble}周',
    ].join(' · ');
    final workload = [
      if (showHours && record.hours != null && record.hours! > 0)
        '${_formatNumber(record.hours!)}学时',
      if (showCredit && record.credit != null && record.credit! > 0)
        '${_formatNumber(record.credit!)}学分',
    ].join(' · ');
    final smallClass = !showSmallClass
        ? ''
        : [
            if (record.smallClassFull.isNotEmpty)
              record.smallClassFull
            else if (record.smallClass.isNotEmpty)
              record.smallClass,
            if (record.smallClassNumber.isNotEmpty)
              '${record.smallClassNumber}号',
          ].join(' · ');
    final detailStyle = _timetableDetail(context, captionSize);
    final children = <Widget>[
      Text(
        record.courseName,
        textAlign: TextAlign.center,
        style: _courseTitle(context, smallSize),
      ),
    ];
    if (details.isNotEmpty) {
      children.addAll([
        const SizedBox(height: 4),
        Text(
          details,
          textAlign: TextAlign.center,
          style: detailStyle,
        ),
      ]);
    }
    if (range.isNotEmpty) {
      children.addAll([
        SizedBox(height: details.isNotEmpty ? 2 : 4),
        Text(
          range,
          textAlign: TextAlign.center,
          style: detailStyle,
        ),
      ]);
    }
    if (desktop) {
      if (workload.isNotEmpty) {
        children.add(
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              workload,
              textAlign: TextAlign.center,
              style: _timetableWorkload(context, captionSize),
            ),
          ),
        );
      }
      if (showSmallClass && smallClass.isNotEmpty) {
        children.add(
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              smallClass,
              textAlign: TextAlign.center,
              style: _timetableExtra(context, captionSize),
            ),
          ),
        );
      }
    } else {
      children.addAll([
        _ScheduleSupplement(
          key: const ValueKey('schedule-workload'),
          text: workload,
          padding: 4,
          style: _timetableWorkload(context, captionSize),
        ),
        _ScheduleSupplement(
          key: const ValueKey('schedule-small-class'),
          text: showSmallClass ? smallClass : '',
          padding: 6,
          style: _timetableExtra(context, captionSize),
        ),
      ]);
    }
    if (_ScheduleDetailsScope.of(context) != null) {
      children.add(
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Semantics(
            button: true,
            child: InkWell(
              onTap: () => _ScheduleDetailsScope.of(context)!(record),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text(
                  '查看详情',
                  textAlign: TextAlign.center,
                  style: detailStyle,
                ),
              ),
            ),
          ),
        ),
      );
    }
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: children,
    );
    if (!separated) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: content,
      );
    }
    final line = EcjtuColors.borderFrom(
      context,
      Theme.of(context).brightness == Brightness.dark
          ? const Color(0xFF34445F)
          : EcjtuColors.border,
    );
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.fromLTRB(0, 12, 0, 5),
      decoration: BoxDecoration(border: Border(top: BorderSide(color: line))),
      child: content,
    );
  }
}

class _ScheduleSupplement extends StatefulWidget {
  const _ScheduleSupplement({
    super.key,
    required this.text,
    required this.padding,
    required this.style,
    this.textAlign = TextAlign.center,
  });
  final String text;
  final double padding;
  final TextStyle style;
  final TextAlign textAlign;
  @override
  State<_ScheduleSupplement> createState() => _ScheduleSupplementState();
}

class _ScheduleSupplementState extends State<_ScheduleSupplement>
    with SingleTickerProviderStateMixin {
  late String _text = widget.text;
  AnimationController? _controller;
  CurvedAnimation? _animation;

  @override
  void didUpdateWidget(_ScheduleSupplement oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.text.isNotEmpty) _text = widget.text;
    if (oldWidget.text.isEmpty != widget.text.isEmpty) {
      final controller = _controller ??= AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 180),
        value: oldWidget.text.isEmpty ? 0 : 1,
      );
      _animation ??= CurvedAnimation(
        parent: controller,
        curve: const Cubic(.25, .1, .25, 1),
        reverseCurve: const FlippedCurve(Cubic(.25, .1, .25, 1)),
      );
      if (!EcjtuMetrics.phoneLayout(context) ||
          MediaQuery.disableAnimationsOf(context)) {
        controller.value = widget.text.isEmpty ? 0 : 1;
      } else if (widget.text.isEmpty) {
        controller.reverse();
      } else {
        controller.forward();
      }
    }
  }

  @override
  void dispose() {
    _animation?.dispose();
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_text.isEmpty) return const SizedBox.shrink();
    return SizeTransition(
      sizeFactor: _animation ?? kAlwaysCompleteAnimation,
      axisAlignment: -1,
      child: SizedBox(
        width: double.infinity,
        child: Padding(
          padding: EdgeInsets.only(top: widget.padding),
          child: Text(_text, textAlign: widget.textAlign, style: widget.style),
        ),
      ),
    );
  }
}

class _TimetableCell extends StatelessWidget {
  const _TimetableCell({
    required this.child,
    this.width,
    this.header = true,
    this.period = false,
    this.corner = false,
    this.horizontalPadding = 6,
    this.decoration,
    this.lightTextColor,
    this.lightBackgroundColor,
  });

  final Widget child;
  final double? width;
  final bool header;
  final bool period;
  final bool corner;
  final double horizontalPadding;
  final Decoration? decoration;
  final Color? lightTextColor;
  final Color? lightBackgroundColor;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final palette = EcjtuControlPalette.maybeOf(context);
    final line = palette?.border ??
        (dark ? const Color(0xFF2A3952) : EcjtuColors.border);
    final surface = period
        ? (dark
              ? palette?.subtle ?? const Color(0xFF101A2B)
              : const Color(0xFFF5F8FA))
        : (dark
              ? palette?.subtle ?? const Color(0xFF15243B)
              : lightBackgroundColor ?? const Color(0xFFF2F4F7));
    final bodySize = EcjtuMetrics.phoneLayout(context)
        ? _pluginBodyFontSize(MediaQuery.sizeOf(context))
        : (MediaQuery.sizeOf(context).width >= 1280 ? 16.0 : 14.0);
    final textColor = period
        ? (EcjtuColors.mutedFrom(
            context,
            dark ? const Color(0xFF9EACC3) : const Color(0xFF667085),
          ))
        : header
        ? (dark
              ? const Color(0xFFC6DDFF)
              : lightTextColor ?? const Color(0xFF344054))
        : (EcjtuColors.textFrom(
            context,
            dark ? const Color(0xFFEDF4FF) : const Color(0xFF344054),
          ));
    return Container(
      width: width,
      alignment: Alignment.center,
      padding: EdgeInsets.symmetric(
        horizontal: horizontalPadding,
        vertical: 10,
      ),
      decoration: decoration ?? BoxDecoration(
        color: surface,
        border: Border(
          right: BorderSide(color: line),
          bottom: BorderSide(color: line),
        ),
      ),
      child: DefaultTextStyle.merge(
        style: TextStyle(
          color: corner && !dark ? const Color(0xFF577386) : textColor,
          fontSize: bodySize,
          height: period ? 1 : 1.2,
          fontWeight: period
              ? FontWeight.w700
              : header
              ? FontWeight.w600
              : FontWeight.w400,
        ),
        child: child,
      ),
    );
  }
}

List<ScheduleRecord> _groupRecords(Iterable<ScheduleRecord> records) {
  final grouped = <String, ScheduleRecord>{};
  for (final record in records) {
    final key = [
      record.courseName,
      record.weekday,
      record.sectionStart,
      record.sectionEnd,
      record.classroom,
    ].join('|');
    final previous = grouped[key];
    if (previous == null) {
      grouped[key] = record;
      continue;
    }
    final teachers = [
      previous.teacher,
      record.teacher,
    ].where((value) => value.isNotEmpty).toSet();
    final weeks = {...previous.weeks, ...record.weeks}.toList()..sort();
    grouped[key] = ScheduleRecord(
      term: record.term,
      weekday: record.weekday,
      sectionStart: record.sectionStart,
      sectionEnd: record.sectionEnd,
      courseName: record.courseName,
      courseCode: record.courseCode,
      courseType: record.courseType,
      examType: record.examType,
      teacher: teachers.length > 1
          ? '${teachers.length} 位教师'
          : teachers.firstOrNull ?? '',
      classroom: record.classroom,
      weekRange: weeks.isEmpty
          ? (record.weekRange.isNotEmpty
                ? record.weekRange
                : previous.weekRange)
          : _compactWeeks(weeks),
      singleDouble: record.singleDouble.isNotEmpty
          ? record.singleDouble
          : previous.singleDouble,
      weeks: weeks,
      hours: record.hours ?? previous.hours,
      credit: record.credit ?? previous.credit,
      smallClassFull: record.smallClassFull.isNotEmpty
          ? record.smallClassFull
          : previous.smallClassFull,
      smallClass: record.smallClass.isNotEmpty
          ? record.smallClass
          : previous.smallClass,
      smallClassNumber: record.smallClassNumber.isNotEmpty
          ? record.smallClassNumber
          : previous.smallClassNumber,
    );
  }
  return grouped.values.toList()
    ..sort((left, right) => left.sectionStart.compareTo(right.sectionStart));
}

TextStyle _timetableWorkload(BuildContext context, double size) {
  final theme = Theme.of(context);
  final dark = theme.brightness == Brightness.dark;
  final body = theme.textTheme.bodyMedium;
  return TextStyle(
    fontFamily: body?.fontFamily,
    fontFamilyFallback: body?.fontFamilyFallback,
    color: dark ? const Color(0xFFB0BFD6) : const Color(0xFF075FA5),
    fontSize: size,
    fontWeight: FontWeight.w700,
    height: 1.45,
  );
}

TextStyle _timetableDetail(BuildContext context, double size) {
  final theme = Theme.of(context);
  final dark = theme.brightness == Brightness.dark;
  final body = theme.textTheme.bodyMedium;
  return TextStyle(
    fontFamily: body?.fontFamily,
    fontFamilyFallback: body?.fontFamilyFallback,
    color:
        EcjtuControlPalette.maybeOf(context)?.muted ??
        (dark ? const Color(0xFFB0BFD6) : const Color(0xFF667085)),
    fontSize: size,
    fontWeight: FontWeight.w400,
    height: 1.45,
  );
}

TextStyle _timetableExtra(BuildContext context, double size) {
  final theme = Theme.of(context);
  final dark = theme.brightness == Brightness.dark;
  final body = theme.textTheme.bodyMedium;
  return TextStyle(
    fontFamily: body?.fontFamily,
    fontFamilyFallback: body?.fontFamilyFallback,
    color: dark ? const Color(0xFFB0BFD6) : const Color(0xFF287591),
    fontSize: size,
    fontWeight: FontWeight.w400,
    height: 1.45,
  );
}

double _pluginCaptionFontSize(Size size) => EcjtuMetrics.fontCaptionFor(size);

double _pluginSmallFontSize(Size size) => EcjtuMetrics.fontSmallFor(size);

double _pluginBodyFontSize(Size size) => EcjtuMetrics.fontBodyFor(size);

String _compactWeeks(List<int> sorted) {
  if (sorted.isEmpty) return '';
  final groups = <String>[];
  var start = sorted.first;
  var previous = start;
  for (final week in sorted.skip(1)) {
    if (week == previous + 1) {
      previous = week;
      continue;
    }
    groups.add(start == previous ? '$start' : '$start-$previous');
    start = previous = week;
  }
  groups.add(start == previous ? '$start' : '$start-$previous');
  return groups.join(',');
}

String _formatNumber(double value) =>
    value == value.truncateToDouble() ? value.toInt().toString() : '$value';

TextStyle _courseTitle(BuildContext context, double size) {
  final theme = Theme.of(context);
  final dark = theme.brightness == Brightness.dark;
  final body = theme.textTheme.bodyMedium;
  return TextStyle(
    fontFamily: body?.fontFamily,
    fontFamilyFallback: body?.fontFamilyFallback,
    color: EcjtuColors.textFrom(
      context,
      dark ? EcjtuColors.darkTextPrimary : const Color(0xFF1D2939),
    ),
    fontSize: size,
    fontWeight: FontWeight.w600,
    height: 1.45,
  );
}

TextStyle _courseDetail(
  BuildContext context,
  double size, {
  bool accent = false,
}) {
  final theme = Theme.of(context);
  final dark = theme.brightness == Brightness.dark;
  final body = theme.textTheme.bodyMedium;
  return TextStyle(
    fontFamily: body?.fontFamily,
    fontFamilyFallback: body?.fontFamilyFallback,
    color: accent
        ? (dark ? EcjtuColors.darkPrimary : EcjtuColors.primary)
        : (EcjtuColors.mutedFor(context)),
    fontSize: size,
    fontWeight: FontWeight.w400,
    height: 1.5,
  );
}

class _DaySwipe extends StatefulWidget {
  const _DaySwipe({required this.child, required this.onStep});
  final Widget child;
  final ValueChanged<int> onStep;

  @override
  State<_DaySwipe> createState() => _DaySwipeState();
}

class _DaySwipeState extends State<_DaySwipe> {
  double distance = 0;
  double wheel = 0;
  Duration? lastWheel;

  void scroll(PointerSignalEvent event) {
    if (event is! PointerScrollEvent ||
        event.scrollDelta.dx.abs() <= event.scrollDelta.dy.abs()) return;
    GestureBinding.instance.pointerSignalResolver.register(event, (_) {
      if (lastWheel == null || event.timeStamp - lastWheel! > const Duration(milliseconds: 180)) {
        wheel = 0;
      }
      lastWheel = event.timeStamp;
      if (wheel.abs() >= 42) return;
      wheel += event.scrollDelta.dx;
      if (wheel.abs() >= 42) widget.onStep(wheel > 0 ? 1 : -1);
    });
  }

  @override
  Widget build(BuildContext context) => Listener(onPointerSignal: scroll, child: GestureDetector(
    behavior: HitTestBehavior.opaque,
    onHorizontalDragStart: (_) => distance = 0,
    onHorizontalDragUpdate: (e) => distance += e.delta.dx,
    onHorizontalDragEnd: (details) {
      final velocity = details.primaryVelocity ?? 0;
      if (distance.abs() < 42 && velocity.abs() < 350) return;
      widget.onStep((velocity.abs() >= 350 ? velocity : distance) < 0 ? 1 : -1);
    },
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 230),
      child: widget.child,
    ),
  ));
}

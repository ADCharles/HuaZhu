import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../theme/ecjtu_theme.dart';
import '../../widgets/ecjtu_page.dart';
import '../workbench/smart_work_widgets.dart' show physicsCardShadow;

class PhysicsInputPage extends StatefulWidget {
  const PhysicsInputPage({
    super.key,
    required this.intro,
    required this.sections,
    required this.gap,
    required this.results,
  });

  final List<Widget> intro;
  final List<Widget> sections;
  final double gap;
  final Widget results;

  @override
  State<PhysicsInputPage> createState() => _PhysicsInputPageState();
}

class _PhysicsInputPageState extends State<PhysicsInputPage> {
  final _scroll = ScrollController();
  bool _resultsLaidOut = false;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final gap = SizedBox(height: widget.gap);
    if (!EcjtuMetrics.phoneLayout(context)) {
      return EcjtuPageColumn(
        contentFrameMaxWidth: 1580,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1580),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ...widget.intro,
              for (final section in widget.sections) ...[gap, section],
              gap,
              widget.results,
            ],
          ),
        ),
      );
    }
    final results = SliverToBoxAdapter(
      child: RepaintBoundary(child: widget.results),
    );
    return EcjtuPageSlivers(
      controller: _scroll,
      contentFrameMaxWidth: 1580,
      slivers: [
        SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: widget.intro,
          ),
        ),
        for (final section in widget.sections) ...[
          SliverToBoxAdapter(child: gap),
          section,
        ],
        SliverToBoxAdapter(child: gap),
        // Keep the measured extent of the charts after they leave the cache.
        SliverLayoutBuilder(
          builder: (context, constraints) {
            if (!_resultsLaidOut && constraints.remainingCacheExtent <= 0) {
              return const SliverToBoxAdapter();
            }
            _resultsLaidOut = true;
            return results;
          },
        ),
      ],
    );
  }
}

Widget physicsInputSection(
  BuildContext context, {
  required Widget title,
  required bool dark,
  required Widget table,
  Widget? parameters,
  Widget? footer,
}) {
  final decoration = BoxDecoration(
    color: EcjtuColors.platformSurface(
      dark,
      dark ? const Color(0xFF101D31) : const Color(0xFFF8FBFD),
    ),
    border: Border.all(
      color: EcjtuColors.platformBorder(
        dark,
        dark ? const Color(0xFF31546B) : const Color(0xFFD5E4EF),
      ),
    ),
    borderRadius: BorderRadius.circular(8),
    boxShadow: physicsCardShadow(dark),
  );
  final before = [
    title,
    const SizedBox(height: 12),
    if (parameters != null) ...[parameters, const SizedBox(height: 10)],
  ];
  final after = [if (footer != null) ...[const SizedBox(height: 10), footer]];
  Widget column(List<Widget> children) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: children,
  );
  const padding = EdgeInsets.all(16);
  if (!EcjtuMetrics.phoneLayout(context)) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: decoration,
      child: column([...before, table, ...after]),
    );
  }
  return DecoratedSliver(
    decoration: decoration,
    sliver: SliverPadding(
      padding: padding.add(decoration.padding),
      sliver: SliverMainAxisGroup(
        slivers: [
          SliverToBoxAdapter(child: column(before)),
          table,
          if (after.isNotEmpty) SliverToBoxAdapter(child: column(after)),
        ],
      ),
    ),
  );
}

class PhysicsInputTable extends StatefulWidget {
  const PhysicsInputTable({
    super.key,
    required this.dark,
    required this.width,
    required this.columnWidths,
    required this.headers,
    required this.rowCount,
    required this.rowBuilder,
    this.numbered = true,
  });

  final bool dark;
  final double width;
  final List<TableColumnWidth> columnWidths;
  final List<Widget> headers;
  final int rowCount;
  final List<Widget> Function(int row) rowBuilder;
  final bool numbered;

  @override
  State<PhysicsInputTable> createState() => _PhysicsInputTableState();
}

class _PhysicsInputTableState extends State<PhysicsInputTable> {
  final _horizontal = ScrollController();
  int? _focused;

  @override
  void dispose() {
    _horizontal.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!EcjtuMetrics.phoneLayout(context)) {
      return LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: _table(constraints.maxWidth, [
            for (var row = 0; row < widget.rowCount; row++)
              TableRow(children: widget.rowBuilder(row)),
          ]),
        ),
      );
    }

    final scaled = MediaQuery.textScalerOf(context).scale(12);
    final rows = <int, List<Widget>>{};
    final columns = widget.headers.length;
    final firstInput = widget.numbered ? 1 : 0;
    final inputs = columns - firstInput;
    List<Widget> buildRow(int row) {
      final cells = widget.rowBuilder(row);
      return [
        if (widget.numbered) cells.first,
        for (var col = firstInput; col < columns; col++)
          _trackFocus(row * inputs + col - firstInput, cells[col]),
      ];
    }

    const extent = 30.0 + 2 * 7;
    final tallLabels = widget.numbered && scaled * 1.25 >= 30;

    List<TableRow> bodyFor(int first, int last, int left, int right) {
      // Keep both the traversal entry point and the next editor mounted
      // even when the keyboard or a drag moves the focus out of view.
      final focus = _focused;
      final body = <TableRow>[];
      var skipped = 0;
      void flushGap() {
        if (skipped == 0) return;
        body.add(
          TableRow(
            children: List.filled(columns, SizedBox(height: skipped * extent)),
          ),
        );
        skipped = 0;
      }

      for (var row = 0; row < widget.rowCount; row++) {
        final visible = row >= first && row < last;
        final base = row * inputs;
        final retained = focus != null &&
            focus + 1 >= base && focus < base + inputs;
        if (row > 0 && !visible && !retained && !tallLabels) {
          skipped++;
          continue;
        }
        flushGap();
        final cells = rows.putIfAbsent(row, () => buildRow(row));
        bool show(int col) {
          final index = base + col - firstInput;
          return (visible && col >= left && col < right) ||
              index == 0 ||
              index == focus ||
              (focus != null && index == focus + 1);
        }

        body.add(
          TableRow(
            key: ValueKey(row),
            children: [
              if (widget.numbered) cells.first,
              for (var col = firstInput; col < columns; col++)
                if (show(col)) cells[col] else const SizedBox(height: extent),
            ],
          ),
        );
      }
      flushGap();
      return body;
    }

    // Sliver constraints change on every scroll tick, even within one row.
    Widget? sliver;
    (double, int, int)? window;
    return SliverLayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.crossAxisExtent;
        final start = constraints.scrollOffset + constraints.cacheOrigin;
        final end = start + constraints.remainingCacheExtent;
        // Include the wrapping header in the leading overscan. At large
        // scales the number cells determine their own intrinsic height.
        final leading = math.max(0, (start / extent).floor() - 3);
        final first = tallLabels ? 0 : math.min(widget.rowCount, leading);
        final last = math.min(widget.rowCount, (end / extent).ceil());
        final next = (width, first, last);
        if (window == next) return sliver!;
        window = next;

        Widget? table;
        (int, int)? range;
        return sliver = SliverToBoxAdapter(
          child: SingleChildScrollView(
            controller: _horizontal,
            scrollDirection: Axis.horizontal,
            child: widget.numbered
                ? _table(width, bodyFor(first, last, 0, columns))
                : ListenableBuilder(
                    listenable: _horizontal,
                    builder: (context, _) {
                      final (left, right) = _coilColumns(width);
                      if (range == (left, right)) return table!;
                      range = (left, right);
                      final body = bodyFor(first, last, left, right);
                      return table = _table(width, body);
                    },
                  ),
          ),
        );
      },
    );
  }

  (int, int) _coilColumns(double width) {
    final pixels = _horizontal.hasClients ? _horizontal.offset : 0.0;
    final offset = pixels.clamp(0.0, math.max(0.0, widget.width - width));
    final leading = widget.columnWidths.first as FixedColumnWidth;
    final step = (widget.columnWidths[1] as FixedColumnWidth).value;
    final x = offset - leading.value;
    return (
      math.max(0, (x / step).floor()),
      math.min(widget.headers.length, ((x + width) / step).ceil() + 2),
    );
  }

  Widget _trackFocus(int index, Widget child) => Focus(
    key: ValueKey(index),
    canRequestFocus: false,
    includeSemantics: false,
    onFocusChange: (focused) {
      if (focused != (_focused == index)) {
        setState(() => _focused = focused ? index : null);
      }
    },
    child: child,
  );

  Widget _table(double available, List<TableRow> rows) {
    final dark = widget.dark;
    final divider = BorderSide(
      color: dark ? const Color(0xFF28465C) : const Color(0xFFE5EDF2),
    );
    return Container(
      width: available.isFinite
          ? math.max(widget.width, available)
          : widget.width,
      decoration: BoxDecoration(
        color: EcjtuColors.platformSurface(
          dark,
          dark ? const Color(0xFF101D31) : Colors.white,
        ),
        border: Border.all(
          color: EcjtuColors.platformBorder(
            dark,
            dark ? const Color(0xFF31546B) : const Color(0xFFD5E4EF),
          ),
        ),
        borderRadius: BorderRadius.circular(7),
      ),
      clipBehavior: Clip.antiAlias,
      child: Table(
        defaultVerticalAlignment: TableCellVerticalAlignment.middle,
        columnWidths: {
          for (var i = 0; i < widget.columnWidths.length; i++)
            i: widget.columnWidths[i],
        },
        border: TableBorder(horizontalInside: divider, verticalInside: divider),
        children: [
          TableRow(
            decoration: BoxDecoration(
              color: dark ? const Color(0xFF14263A) : const Color(0xFFEEF6FA),
            ),
            children: widget.headers,
          ),
          ...rows,
        ],
      ),
    );
  }
}

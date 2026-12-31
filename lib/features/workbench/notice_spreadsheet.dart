import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:csv/csv.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:two_dimensional_scrollables/two_dimensional_scrollables.dart';
import 'package:xml/xml.dart';

import '../../theme/ecjtu_glass.dart';
import '../../widgets/ecjtu_navigation.dart';
import '../../widgets/ecjtu_text_field.dart';
import '../../widgets/mobile_glass_search.dart';
import '../../widgets/mobile_sheet_header.dart';
import '../ai/office_document_reader.dart';
import 'notice_preview_controls.dart';

typedef _Cell = (int, int);
typedef _Span = ({int row, int column, int height, int width});

class NoticeSheet {
  NoticeSheet(this.name);

  final String name;
  final cells = <_Cell, String>{};
  final spans = <_Cell, _Span>{};
  final widths = <int, double>{};
  final heights = <int, double>{};
  int rows = 0, columns = 0;
  double width = 0;
  bool pinHeader = false;

  void _include(int row, int col) {
    if (row < 0 || col < 0 || row >= 1048576 || col >= 16384) {
      throw const FormatException();
    }
    rows = math.max(row + 1, rows);
    columns = math.max(col + 1, columns);
  }

  void _add(int row, int col, String text) {
    if (text.isEmpty) return;
    _include(row, col);
    cells[(row, col)] = text;
  }

  void _merge(String range) {
    final bounds = range.split(':');
    final (r, c) = _position(bounds.first);
    final (endRow, endColumn) = _position(bounds.last);
    _include(endRow, endColumn);
    if (endRow < r ||
        endColumn < c ||
        bounds.length != 2 ||
        (endRow - r + 1) * (endColumn - c + 1) + spans.length > 100000) {
      throw const FormatException();
    }
    final value = (
      row: r,
      column: c,
      height: endRow - r + 1,
      width: endColumn - c + 1,
    );
    for (int i = r; i <= endRow; i++) {
      for (int j = c; j <= endColumn; j++) {
        if (spans.containsKey((i, j))) throw const FormatException();
        spans[(i, j)] = value;
      }
    }
  }
}

final _ref = RegExp(r'^([A-Z]{1,3})([1-9]\d{0,6})$');
_Cell _position(String address) {
  final match = _ref.firstMatch(address);
  if (match == null) throw const FormatException();
  var column = 0;
  for (final code in match[1]!.codeUnits) {
    column = 26 * column + code - 64;
  }
  return (int.parse(match[2]!) - 1, column - 1);
}

Iterable<XmlElement> _nodes(XmlNode n, String tag) =>
    n.descendants.whereType<XmlElement>().where((e) => e.name.local == tag);

String _format(String raw, int? id, Map<int, String> formats, bool epoch) {
  final n = double.tryParse(raw);
  if (n == null || !n.isFinite || id == null) return raw;
  final format = formats[id]?.toLowerCase() ?? '';
  if (id == 9 || id == 10 || format.endsWith('%')) {
    final decimals = id == 10
        ? 2
        : (RegExp(r'\.(0+)').firstMatch(format)?[1]?.length ?? 0);
    return '${(n * 100).toStringAsFixed(decimals.clamp(0, 12))}%';
  }
  final date =
      (id >= 14 && id <= 17) ||
      id == 22 ||
      (id >= 27 && id <= 36) ||
      format.contains('yy') && format.contains('d');
  final time = (id >= 18 && id <= 22) || format.contains('h:');
  if ((date || time) && n >= 0 && n < 2958466) {
    final base = epoch
        ? DateTime.utc(1904)
        : DateTime.utc(1899, 12, n < 60 ? 31 : 30);
    final t = base
        .add(Duration(seconds: (n * 86400).round()))
        .toIso8601String();
    return [
      if (date) t.substring(0, 10),
      if (time)
        t.substring(
          11,
          format.contains('ss') || id == 21 || id == 19 ? 19 : 16,
        ),
    ].join(' ');
  }
  return raw;
}

List<NoticeSheet> parseSizedNoticeSheets((Uint8List, String, double?) input) =>
    parseNoticeSheets((input.$1, input.$2), viewport: input.$3);

List<NoticeSheet> parseNoticeSheets(
  (Uint8List, String) input, {
  double? viewport,
}) {
  final (bytes, ext) = input;
  final result = <NoticeSheet>[];
  if (bytes.isEmpty || bytes.length > 20 * 1024 * 1024)
    throw const FormatException();
  int count = 0, characters = 0;
  void add(NoticeSheet sheet, int row, int col, String text) {
    characters += text.length;
    if (++count > 150000 || characters > 4000000) throw const FormatException();
    sheet._add(row, col, text);
  }

  if (ext == 'csv') {
    if (bytes.length > 800000) throw const FormatException();
    final csvText = utf8.decode(bytes);
    if (csvText.trim().isEmpty ||
        csvText.contains('\x00') ||
        RegExp(
          r'^\s*<(?:!doctype|html)',
          caseSensitive: false,
        ).hasMatch(csvText)) {
      throw const FormatException();
    }
    final sheet = NoticeSheet('');
    for (final (r, row) in Csv(skipEmptyLines: false).decode(csvText).indexed) {
      for (final (c, value) in row.indexed) {
        add(sheet, r, c, value.toString());
      }
    }
    result.add(sheet);
  } else if (ext == 'xlsx') {
    final formats = <int, String>{};
    final styleIds = <int?>[];
    readOfficeDocument(
      bytes,
      ext,
      onSheet: (name, doc, shared, styles, epoch) {
        if (result.length >= 128) throw const FormatException();
        if (styles != null && result.isEmpty) {
          for (final fmt in _nodes(styles, 'numFmt')) {
            final id = int.tryParse(fmt.getAttribute('numFmtId') ?? '');
            if (id != null) formats[id] = fmt.getAttribute('formatCode') ?? '';
          }
          for (final entries in _nodes(styles, 'cellXfs')) {
            for (final xf in _nodes(entries, 'xf')) {
              styleIds.add(int.tryParse(xf.getAttribute('numFmtId') ?? ''));
            }
          }
        }
        final sheet = NoticeSheet(
          name.isEmpty ? '工作表 ${result.length + 1}' : name,
        );
        result.add(sheet);
        for (final def in _nodes(doc, 'col')) {
          final from = int.tryParse(def.getAttribute('min') ?? '') ?? 0;
          final to = int.tryParse(def.getAttribute('max') ?? '') ?? 0;
          final width = double.tryParse(def.getAttribute('width') ?? '');
          if (from < 1 ||
              to < from ||
              to > 16384 ||
              to - from > 512 ||
              width == null ||
              !width.isFinite ||
              width <= 0)
            continue;
          for (int c = from - 1; c < to; c++) {
            sheet.widths[c] = (width * 7 + 12).clamp(60.0, 340.0);
          }
        }
        var nextRow = 0;
        for (final row in _nodes(doc, 'row')) {
          final r =
              (int.tryParse(row.getAttribute('r') ?? '') ?? nextRow + 1) - 1;
          nextRow = r + 1;
          int nextCol = 0;
          for (final e in row.childElements.where(
            (el) => el.name.local == 'c',
          )) {
            final reference = e.getAttribute('r');
            final (i, j) = reference == null
                ? (r, nextCol)
                : _position(reference);
            nextCol = j + 1;
            final value = _nodes(e, 'v').firstOrNull?.innerText ?? '';
            final type = e.getAttribute('t');
            final style = int.tryParse(e.getAttribute('s') ?? '') ?? 0;
            final formula = _nodes(e, 'f').firstOrNull?.innerText;
            final text = switch (type) {
              'inlineStr' => _nodes(e, 't').map((t) => t.innerText).join(),
              's' => shared[int.parse(value)],
              'b' => value == '1' ? 'TRUE' : 'FALSE',
              _ when value.isEmpty && formula != null && formula.isNotEmpty =>
                '=$formula',
              'n' || null => _format(
                value,
                style >= 0 && style < styleIds.length ? styleIds[style] : null,
                formats,
                epoch,
              ),
              _ => value,
            };
            add(sheet, i, j, text);
          }
        }
        for (final e in _nodes(doc, 'mergeCell')) {
          sheet._merge(e.getAttribute('ref') ?? '');
        }
      },
    );
  }
  if (result.isEmpty) throw const FormatException();
  for (final sheet in result) {
    // Merged titles must not widen the first data column.
    final specified = sheet.widths.keys.toSet();
    sheet.pinHeader =
        sheet.rows > 4 &&
        sheet.cells.containsKey((0, 0)) &&
        sheet.spans.values.every((s) => s.row != 0);
    for (final entry in sheet.cells.entries) {
      final (_, c) = entry.key;
      if (specified.contains(c) || (sheet.spans[entry.key]?.width ?? 1) > 1)
        continue;
      final line = entry.value.split('\n').map(_textWidth).reduce(math.max);
      sheet.widths[c] = math.max(
        sheet.widths[c] ?? 0,
        (line + 24).clamp(64, 290).toDouble(),
      );
    }
    for (int c = 0; c < sheet.columns; c++) {
      sheet.width += sheet.widths[c] ?? 100;
    }
    if (viewport != null && viewport > 0 && sheet.width > viewport) {
      final goal = viewport / .76;
      final compact = <int, double>{};
      double fixed = 0, flexible = 0;
      for (int c = 0; c < sheet.columns; c++) {
        final natural = sheet.widths[c] ?? 100;
        final min = (natural - 10).clamp(48.0, 71.0);
        compact[c] = min;
        fixed += min;
        flexible += natural - min;
      }
      final ratio = flexible > 0
          ? ((goal - fixed) / flexible).clamp(0.0, 1.0)
          : 1;
      if (fixed <= goal) {
        sheet.width = 0;
        for (final entry in compact.entries) {
          final natural = sheet.widths[entry.key] ?? 100;
          final adjusted = entry.value + (natural - entry.value) * ratio;
          sheet.widths[entry.key] = adjusted;
          sheet.width += adjusted;
        }
      }
    }
    for (final entry in sheet.cells.entries) {
      final (r, c) = entry.key;
      final span = sheet.spans[entry.key];
      double available = -12;
      for (var i = c; i < c + (span?.width ?? 1); i++) {
        available += sheet.widths[i] ?? 100;
      }
      final lines = entry.value
          .split('\n')
          .fold<int>(
            0,
            (n, line) => n + math.max(1, (_textWidth(line) / available).ceil()),
          );
      sheet.heights[r] = math.max(
        sheet.heights[r] ?? 40,
        16 + 22.0 * lines / (span?.height ?? 1),
      );
    }
  }
  return result;
}

double _textWidth(String line) => line.runes.fold<double>(
  0,
  (n, rune) =>
      n +
      (rune > 255
          ? 15
          : rune >= 48 && rune <= 57
          ? 9
          : 10),
);

typedef NoticeTableLayout =
    Widget Function(
      Widget table,
      Widget? tabs,
      Widget Function(Widget) toolbar,
    );

class NoticeSpreadsheet extends StatefulWidget {
  const NoticeSpreadsheet({
    super.key,
    required this.sheets,
    this.horizontal,
    this.vertical,
    this.zoom = 1,
    this.onSheetChanged,
    this.mobileLayout,
  });
  final NoticeTableLayout? mobileLayout;
  final ScrollController? horizontal;
  final ScrollController? vertical;
  final double zoom;
  final ValueChanged<int>? onSheetChanged;
  final List<NoticeSheet> sheets;
  @override
  State<NoticeSpreadsheet> createState() => NoticeSpreadsheetState();
}

class NoticeSpreadsheetState extends State<NoticeSpreadsheet> {
  int index = 0;
  bool _searching = false;
  double _viewportWidth = 0;
  double _fontScale = 1;
  double _columnScale = 1;
  double _pinnedHeight = 0;
  static const sideMargin = 12.0;

  double get fitZoom {
    final width = widget.sheets[index].width * _fontScale;
    return width <= 0 ? 1 : (_viewportWidth / width).clamp(.15, 1.0);
  }

  void _switchSheet(int next) {
    if (index == next) return;
    if (widget.horizontal?.hasClients ?? false) widget.horizontal!.jumpTo(0);
    if (widget.vertical?.hasClients ?? false) widget.vertical!.jumpTo(0);
    widget.onSheetChanged?.call(next);
    setState(() => index = next);
  }

  Timer? _timer;
  int _selected = 0;
  List<(int, _Cell)> _matches = [];
  (int, _Cell)? get _current => _matches.isEmpty ? null : _matches[_selected];

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void toggleSearch() {
    _timer?.cancel();
    setState(() {
      _searching = !_searching;
      _matches = [];
      _selected = 0;
    });
  }

  void _search(String input) {
    _timer?.cancel();
    final query = input.trim().toLowerCase();
    _timer = Timer(const Duration(milliseconds: 140), () {
      if (!mounted) return;
      _matches = [
        if (query.isNotEmpty)
          for (final (i, sheet) in widget.sheets.indexed)
            for (final item in sheet.cells.entries)
              if (item.value.toLowerCase().contains(query)) (i, item.key),
      ];
      _choose(0);
    });
  }

  void _choose(int position) {
    setState(() {
      _selected = _matches.isEmpty ? 0 : position % _matches.length;
    });
    if (_current != null) _switchSheet(_current!.$1);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _current == null) return;
      final sheet = widget.sheets[index];
      final scale =
          widget.zoom * MediaQuery.textScalerOf(context).scale(14) / 14;
      final (r, c) = _current!.$2;
      void reveal(
        ScrollController? controller,
        int n,
        Map<int, double> sizes,
        double base,
      ) {
        if (controller == null || !controller.hasClients) return;
        double offset = base * n;
        for (final item in sizes.entries) {
          if (item.key < n) offset += item.value - base;
        }
        final pos = controller.position;
        final unit = controller == widget.horizontal ? _columnScale : scale;
        final pinned = controller == widget.vertical ? _pinnedHeight : 0;
        final to = (offset * unit - pinned - 12).clamp(
          0.0,
          pos.maxScrollExtent,
        );
        controller.jumpTo(to);
      }

      reveal(widget.horizontal, c, sheet.widths, 100);
      reveal(widget.vertical, r, sheet.heights, 40);
    });
  }

  @override
  Widget build(BuildContext context) {
    final sheet = widget.sheets[index];
    final scheme = Theme.of(context).colorScheme;
    final glass = EcjtuGlass.of(context);
    final line = BorderSide(color: glass.contentOutline, width: 0);
    final stripe = Color.alphaBlend(
      glass.text.withValues(alpha: .027),
      glass.content,
    );
    final header = Color.alphaBlend(
      scheme.primary.withValues(alpha: glass.dark ? .16 : .095),
      glass.content,
    );
    _fontScale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final scale = widget.zoom * _fontScale;
    final layout = widget.mobileLayout;
    final tabs = widget.sheets.length > 1
        ? Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
            child: LayoutBuilder(
              builder: (_, box) => SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: SizedBox(
                  width: math.max(box.maxWidth, 100.0 * widget.sheets.length),
                  child: EcjtuSlidingSegments(
                    height: 36,
                    items: [for (final item in widget.sheets) item.name],
                    columns: widget.sheets.length,
                    selectedIndex: index,
                    onChanged: _switchSheet,
                  ),
                ),
              ),
            ),
          )
        : null;
    final insets = layout == null
        ? EdgeInsets.zero
        : EdgeInsets.only(
            top: MobileSheetViewport.inset + (tabs == null ? 0 : 46),
            bottom: MobileSheetViewport.inset,
          );
    final grid = sheet.rows == 0 || sheet.columns == 0
        ? const Center(child: Text('空白工作表'))
        : Padding(
            padding: EdgeInsets.symmetric(
              horizontal: glass.mobile ? sideMargin : 0,
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: LayoutBuilder(
                builder: (_, box) {
                  _viewportWidth = box.maxWidth;
                  _columnScale =
                      math.max(_fontScale, box.maxWidth / sheet.width) *
                      widget.zoom;
                  final heading = (sheet.heights[0] ?? 40) * scale;
                  final pinned =
                      sheet.pinHeader &&
                      heading < (box.maxHeight - insets.vertical) * .3;
                  _pinnedHeight = pinned ? heading : 0;
                  // Edge space scrolls with the cells. Sheet coordinates stay
                  // zero-based for merges, searches and original row sizes.
                  final start = insets.top == 0 ? 0 : 1;
                  final end = start + sheet.rows;
                  return TableView.builder(
                    pinnedRowCount: pinned ? start + 1 : 0,
                    key: ObjectKey(sheet),
                    horizontalDetails: ScrollableDetails.horizontal(
                      controller: widget.horizontal,
                    ),
                    verticalDetails: ScrollableDetails.vertical(
                      controller: widget.vertical,
                    ),
                    // A pan recognizer needs twice the movement of the sheet's
                    // vertical drag. Match its threshold to keep scroll ownership.
                    diagonalDragBehavior: layout == null
                        ? DiagonalDragBehavior.free
                        : DiagonalDragBehavior.none,
                    rowCount: end + (insets.bottom == 0 ? 0 : 1),
                    columnCount: sheet.columns,
                    columnBuilder: (c) => TableSpan(
                      extent: FixedTableSpanExtent(
                        (sheet.widths[c] ?? 100) * _columnScale,
                      ),
                    ),
                    rowBuilder: (r) => TableSpan(
                      extent: FixedTableSpanExtent(
                        r < start
                            ? insets.top
                            : r == end
                            ? insets.bottom
                            : (sheet.heights[r - start] ?? 40) * scale,
                      ),
                    ),
                    cellBuilder: (context, v) {
                      if (v.row < start || v.row == end) {
                        return const TableViewCell(child: SizedBox.shrink());
                      }
                      final pos = (v.row - start, v.column);
                      final span = sheet.spans[pos];
                      final (r, c) = span == null
                          ? pos
                          : (span.row, span.column);
                      final value = sheet.cells[(r, c)] ?? '';
                      return TableViewCell(
                        rowMergeStart: (span?.height ?? 0) > 1
                            ? start + r
                            : null,
                        rowMergeSpan: (span?.height ?? 0) > 1
                            ? span?.height
                            : null,
                        columnMergeStart: (span?.width ?? 0) > 1 ? c : null,
                        columnMergeSpan: (span?.width ?? 0) > 1
                            ? span?.width
                            : null,
                        child: Container(
                          alignment: r == 0 || value.length <= 5
                              ? Alignment.center
                              : Alignment.centerLeft,
                          padding: EdgeInsets.symmetric(horizontal: 5 * scale),
                          decoration: BoxDecoration(
                            color: _current == (index, (r, c))
                                ? scheme.tertiaryContainer
                                : r == 0
                                ? header
                                : r.isEven
                                ? stripe
                                : glass.content,
                            border: Border(
                              top: r == 0 ? line : BorderSide.none,
                              left: c == 0 ? line : BorderSide.none,
                              right: line,
                              bottom: line,
                            ),
                          ),
                          child: Tooltip(
                            message: value,
                            triggerMode: TooltipTriggerMode.tap,
                            child: Text(
                              value,
                              softWrap: true,
                              textAlign: r == 0
                                  ? TextAlign.center
                                  : TextAlign.start,
                              style: TextStyle(
                                fontSize: 14 * widget.zoom,
                                height: 1.38,
                                color: _current == (index, (r, c))
                                    ? scheme.onTertiaryContainer
                                    : glass.text,
                                fontWeight: r == 0
                                    ? FontWeight.w600
                                    : FontWeight.normal,
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          );
    if (layout != null) {
      return layout(
        grid,
        tabs,
        (zoom) => PreviewTableBar(
          active: _searching,
          onSearch: toggleSearch,
          field: MobileGlassSearch(
            height: 44,
            inScene: true,
            placeholder: '查找',
            autofocus: true,
            onChanged: _search,
            onSubmitted: (_) => _choose(_selected + 1),
          ),
          zoom: zoom,
          results: _resultActions(glass, true),
        ),
      );
    }
    final search = _searching ? _searchBar(glass) : null;
    final pannable =
        !glass.mobile && widget.horizontal != null && widget.vertical != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ?search,
        ?tabs,
        Expanded(
          child: pannable
              ? PreviewMousePan(
                  horizontal: widget.horizontal!,
                  vertical: widget.vertical!,
                  child: grid,
                )
              : grid,
        ),
      ],
    );
  }

  Widget _resultActions(EcjtuGlass glass, bool mobile) => Row(
    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
    children: [
      Expanded(
        child: Padding(
          padding: EdgeInsets.only(left: mobile ? 16 : 0, right: 3),
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                _matches.isEmpty
                    ? '0 / 0'
                    : '${_selected + 1} / ${_matches.length}',
                style: TextStyle(fontSize: 13, color: glass.muted),
              ),
            ),
          ),
        ),
      ),
      PreviewAction(
        '上一处',
        CupertinoIcons.chevron_up,
        _matches.isEmpty ? null : () => _choose(_selected - 1),
      ),
      PreviewAction(
        '下一处',
        CupertinoIcons.chevron_down,
        _matches.isEmpty ? null : () => _choose(_selected + 1),
      ),
      PreviewAction('结束查找', CupertinoIcons.xmark, toggleSearch),
    ],
  );

  Widget _searchBar(EcjtuGlass glass) {
    final actions = _resultActions(glass, false);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 6, 8),
      child: Row(
        children: [
          Expanded(
            child: EcjtuTextField(
              autofocus: true,
              textInputAction: TextInputAction.search,
              onChanged: _search,
              onSubmitted: (_) => _choose(_selected + 1),
              style: TextStyle(fontSize: 15, color: glass.text),
              decoration: InputDecoration(
                hintText: '查找单元格',
                isDense: true,
                filled: true,
                fillColor: glass.panel,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(20),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(width: 200, child: actions),
        ],
      ),
    );
  }
}

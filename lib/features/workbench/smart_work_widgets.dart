import '../../widgets/ecjtu_page.dart' show MobileDetailHeader;
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';

import '../../theme/ecjtu_theme.dart';
import '../../theme/ecjtu_glass.dart';
import '../../theme/ecjtu_desktop_tokens.dart';
import '../../theme/ecjtu_control_palette.dart';
import '../../widgets/ecjtu_widgets.dart';
import '../../widgets/ecjtu_retained_pages.dart';
import '../../widgets/ecjtu_back_gesture.dart';
import '../../widgets/ecjtu_desktop_navigation_scope.dart';
import 'smart_work_models.dart';

bool workbenchPhoneLayout(BuildContext context) =>
    Theme.of(context).platform == TargetPlatform.android ||
    Theme.of(context).platform == TargetPlatform.iOS;

class SmartWorkCategoryHeading extends StatelessWidget {
  const SmartWorkCategoryHeading(this.title, {super.key});
  final String title;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.zero,
    child: Text(
      title,
      style: TextStyle(
        color: EcjtuColors.textFrom(
          context,
          EcjtuColors.textFrom(
            context,
            Theme.of(context).brightness == Brightness.dark
                ? const Color(0xFFE1EDFF)
                : EcjtuColors.smartWorkStrongText,
          ),
        ),
        fontSize: workbenchPhoneLayout(context)
            ? EcjtuMetrics.fontBodyFor(MediaQuery.sizeOf(context))
            : EcjtuDesktopType.heading,
        fontWeight: FontWeight.w700,
        height: 1.25,
      ),
    ),
  );
}

double workbenchEntryMaxWidth(BuildContext context) =>
    workbenchPhoneLayout(context) ? double.infinity : 390;

double workbenchHeaderGap(BuildContext context) =>
    EcjtuMetrics.pageHeaderGapFor(context);

double workbenchEntryGap(BuildContext context) => 12;

List<BoxShadow> physicsCardShadow(bool dark) => [
  BoxShadow(
    color: dark ? const Color(0x26000000) : const Color(0x121A4160),
    blurRadius: 14,
    offset: const Offset(0, 4),
  ),
];

class WorkbenchContentFrame extends StatelessWidget {
  const WorkbenchContentFrame({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => Align(
        alignment: Alignment.topCenter,
        child: SizedBox(
          width: math.min(1580, constraints.maxWidth),
          child: child,
        ),
      ),
    );
  }
}

class WorkbenchSubpageColumn extends StatelessWidget {
  const WorkbenchSubpageColumn({
    super.key,
    required this.child,
    this.contentMaxWidth = double.infinity,
    this.controller,
  });

  final Widget child;
  final double contentMaxWidth;
  final ScrollController? controller;

  @override
  Widget build(BuildContext context) {
    return EcjtuPageColumn(
      controller: controller,
      child: WorkbenchContentFrame(
        child: LayoutBuilder(
          builder: (context, constraints) => Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: math.min(contentMaxWidth, constraints.maxWidth),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

class SmartWorkPageSwitcher extends StatelessWidget {
  const SmartWorkPageSwitcher({
    super.key,
    required this.pageKey,
    required this.child,
    this.navigationDepth,
    this.onBack,
  });

  final Key pageKey;
  final Widget child;
  final int? navigationDepth;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) =>
      (Theme.of(context).platform == TargetPlatform.iOS ||
              Theme.of(context).platform == TargetPlatform.android) &&
          navigationDepth != null
      ? EcjtuRetainedPages(
          activePage: pageKey.toString(),
          pageBuilder: (_) => child,
          navigationOrder: 0,
          navigationDepth: navigationDepth!,
          onBack: onBack,
          freezeBackground: true,
        )
      : KeyedSubtree(key: pageKey, child: child);
}

class SmartWorkTileGrid extends StatefulWidget {
  const SmartWorkTileGrid({
    super.key,
    required this.itemCount,
    this.heading,
    this.titleAt,
    required this.itemBuilder,
  });

  final int itemCount;
  final Widget? heading;
  final String Function(int index)? titleAt;
  final Widget Function(BuildContext context, int index, bool compact)
  itemBuilder;

  @override
  State<SmartWorkTileGrid> createState() => _SmartWorkTileGridState();

  // Keep the page's single viewport. A category can span many screens, but
  // all its rows need the same height, including those not yet mounted.
  static Widget sliverList(List<Widget> sections) => ListenableBuilder(
    listenable: PaintingBinding.instance.systemFonts,
    builder: (context, _) {
      final style = _tileStyle(context);
      double? width;
      Widget? list;
      return SliverLayoutBuilder(
        builder: (context, constraints) {
          if (width == constraints.crossAxisExtent) return list!;
          width = constraints.crossAxisExtent;
          final layout = _TileLayout(width!, style);
          return list = SliverList.list(
            children: [
              for (final section in sections)
                if (section is SmartWorkTileGrid && section.titleAt != null)
                  ...section._rows(layout)
                else
                  section,
            ],
          );
        },
      );
    },
  );

  Iterable<Widget> _rows(_TileLayout layout) sync* {
    if (heading != null) yield heading!;
    late final metrics = layout.measure(List.generate(itemCount, titleAt!));
    for (var start = 0; start < itemCount; start += layout.columns) {
      final end = math.min(start + layout.columns, itemCount);
      yield Builder(
        builder: (context) => Padding(
          padding: EdgeInsets.only(top: start == 0 ? 0 : _tileGap),
          child: Row(
            children: [
              for (var index = start; index < end; index++) ...[
                if (index > start) const SizedBox(width: _tileGap),
                layout.tile(
                  itemBuilder(context, index, layout.compact),
                  metrics,
                  inSliver: true,
                ),
              ],
            ],
          ),
        ),
      );
    }
  }
}

const _tileGap = 8.0;
double _tileInset(bool compact) => compact ? 4 : 8;
typedef _TileStyle = ({
  bool mobile,
  TextStyle text,
  TextDirection direction,
  TextScaler scaler,
});

TextStyle _tileLabelStyle(BuildContext context) {
  final mobile = workbenchPhoneLayout(context);
  return TextStyle(
    fontSize: EcjtuMetrics.fontBodyFor(MediaQuery.sizeOf(context)),
    fontWeight: mobile && MediaQuery.boldTextOf(context)
        ? FontWeight.bold
        : FontWeight.w600,
    height: mobile ? MediaQuery.maybeLineHeightScaleFactorOverrideOf(context) ?? 1.3 : 1.3,
    letterSpacing: mobile ? MediaQuery.maybeLetterSpacingOverrideOf(context) : null,
    wordSpacing: mobile ? MediaQuery.maybeWordSpacingOverrideOf(context) : null,
  );
}

_TileStyle _tileStyle(BuildContext context) => (
  mobile: workbenchPhoneLayout(context),
  text: DefaultTextStyle.of(context).style.merge(_tileLabelStyle(context)),
  direction: Directionality.of(context),
  scaler: MediaQuery.textScalerOf(context),
);

class _TileLayout {
  _TileLayout(this.width, this.style) {
    compact = style.mobile && width < 600;
    var minimumWidth = compact ? 100.0 : 150.0;
    if (style.mobile) {
      final em = style.scaler.scale(style.text.fontSize!);
      final advance = em + (style.text.letterSpacing ?? 0);
      minimumWidth = math.max(minimumWidth, 4 * advance + 2 * (_tileInset(compact) + 1));
    }
    columns = math.max(
      1,
      ((width + _tileGap) / (minimumWidth + _tileGap)).floor(),
    );
    tileWidth = style.mobile
        ? (width - (columns - 1) * _tileGap) / columns
        : math.min(158.0, width);
  }

  final double width;
  final _TileStyle style;
  late final bool compact;
  late final int columns;
  late final double tileWidth;

  Widget tile(
    Widget child,
    double height, {
    bool inSliver = false,
  }) {
    // SliverList already isolates each service row for repaint.
    if (style.mobile && !inSliver) child = RepaintBoundary(child: child);
    return SizedBox(width: tileWidth, height: height, child: child);
  }

  double measure(List<String> titles) {
    final maxWidth = math.max(1.0, tileWidth - 2 * (_tileInset(compact) + 1));
    final painter = TextPainter(
      textDirection: style.direction,
      textScaler: style.scaler,
      maxLines: 2,
    );
    final heights = <String, double>{};
    void measureTitle(String title) {
      painter.text = TextSpan(text: title, style: style.text);
      painter.layout(maxWidth: maxWidth);
      heights[title] = painter.height;
    }

    // Newlines mark title boundaries. Soft wraps contribute at most two
    // lines per title, just like the individual two-line paragraphs.
    final batch = <String>{};
    void flush() {
      if (batch.isEmpty) return;
      if (batch.length == 1) {
        measureTitle(batch.first);
      } else {
        painter.maxLines = null;
        painter.text = TextSpan(text: batch.join('\n'), style: style.text);
        painter.layout(maxWidth: maxWidth);
        var lines = 0;
        var height = 0.0;
        final measured = <double>[];
        for (final line in painter.computeLineMetrics()) {
          if (++lines <= 2) height += line.height;
          if (line.hardBreak) {
            measured.add(height);
            lines = 0;
            height = 0;
          }
        }
        painter.maxLines = 2;
        if (measured.length == batch.length && lines == 0) {
          var index = 0;
          for (final title in batch) {
            heights[title] = measured[index++];
          }
        } else {
          batch.forEach(measureTitle);
        }
      }
      batch.clear();
    }

    try {
      for (final title in titles) {
        if (heights.containsKey(title)) continue;
        if (title.isEmpty ||
            title.length > 64 ||
            title.contains('\n') ||
            title.contains('\r')) {
          measureTitle(title);
        } else {
          batch.add(title);
          if (batch.length == 32) flush();
        }
      }
      flush();
    } finally {
      painter.dispose();
    }
    final tallest = heights.values.fold(0.0, math.max);
    return math.max(
      compact ? 74.0 : 82.0,
      tallest.ceilToDouble() + 32 + (compact ? 18 : 22),
    );
  }
}

class _SmartWorkTileGridState extends State<SmartWorkTileGrid> {
  _TileLayout? _layout;
  List<String>? _titles;
  late double _metrics;

  @override
  void initState() {
    super.initState();
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
  }

  void _fontsChanged() => setState(() => _layout = null);

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final style = _tileStyle(context);
      final cached = _layout;
      final layout =
          cached != null && cached.width == constraints.maxWidth && cached.style == style
          ? cached
          : _TileLayout(constraints.maxWidth, style);
      final children = [
        for (var index = 0; index < widget.itemCount; index++)
          widget.itemBuilder(context, index, layout.compact),
      ];
      final titles = [
        for (final (index, child) in children.indexed)
          if (widget.titleAt != null)
            widget.titleAt!(index)
          else if (child is SmartWorkMenuTile)
            child.title
          else
            '',
      ];
      if (_layout != layout || !listEquals(_titles, titles)) {
        _metrics = layout.measure(titles);
        _layout = layout;
        _titles = titles;
      }
      final grid = Wrap(
        spacing: _tileGap,
        runSpacing: _tileGap,
        children: [
          for (final child in children) layout.tile(child, _metrics),
        ],
      );
      return widget.heading == null
          ? grid
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [widget.heading!, grid],
            );
    },
  );
}

class SmartWorkMenuTile extends StatefulWidget {
  const SmartWorkMenuTile({
    super.key,
    required this.title,
    required this.icon,
    required this.onPressed,
    this.compact = false,
    this.selected = false,
  });

  final String title;
  final String icon;
  final VoidCallback onPressed;
  final bool compact;
  final bool selected;

  @override
  State<SmartWorkMenuTile> createState() => _SmartWorkMenuTileState();
}

class _SmartWorkMenuTileState extends State<SmartWorkMenuTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final mobile = workbenchPhoneLayout(context);
    final colors = EcjtuGlass.of(context);
    final title = Text(
      widget.title,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      textAlign: TextAlign.center,
      style: _tileLabelStyle(context).copyWith(
        color: EcjtuColors.textFrom(
          context,
          dark ? const Color(0xFFD6E6F3) : EcjtuColors.smartWorkCardText,
        ),
      ),
    );
    return Material(
      type: MaterialType.transparency,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: InkWell(
          onTap: widget.onPressed,
          borderRadius: BorderRadius.circular(6),
          overlayColor: const WidgetStatePropertyAll(Colors.transparent),
          child: Container(
            constraints: BoxConstraints(minHeight: widget.compact ? 74 : 82),
            padding: mobile
                ? EdgeInsets.symmetric(
                    horizontal: _tileInset(widget.compact),
                    vertical: widget.compact ? 9 : 11,
                  )
                : const EdgeInsets.fromLTRB(8, 12, 8, 10),
            decoration: BoxDecoration(
              color: widget.selected && EcjtuDirectorySelection.of(context)
                  ? (mobile && dark ? const Color(0xFF303030) : colors.selected)
                  : mobile
                  ? (_hovered ? colors.hover : colors.card)
                  : _hovered
                  ? (EcjtuColors.hoverFrom(
                      context,
                      (dark
                          ? const Color(0xFF172B42)
                          : const Color(0xFFEEF7FC)),
                    ))
                  : EcjtuColors.surfaceFrom(
                      context,
                      (EcjtuColors.surfaceFrom(
                        context,
                        dark
                            ? const Color(0xFF101D31)
                            : EcjtuColors.smartWorkSurface,
                      )),
                    ),
              border: mobile
                ? Border.all(color: widget.selected && EcjtuDirectorySelection.of(context)
                    ? colors.accent : colors.contentBorder.withValues(alpha: .45))
                : Border.all(
                    color: EcjtuColors.borderFrom(
                        context,
                        (_hovered
                            ? (dark
                                  ? const Color(0xFF5085A3)
                                  : const Color(0xFF8DB7D0))
                            : (EcjtuColors.borderFrom(
                                context,
                                dark
                                    ? const Color(0xFF31546B)
                                    : EcjtuColors.smartWorkBorder,
                              ))),
                      ),
              ),
              borderRadius: BorderRadius.circular(mobile ? 16 : 6),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                EcjtuIcon(
                  widget.icon,
                  size: 28,
                  color:
                      mobile ? colors.accent : EcjtuControlPalette.maybeOf(context)?.focus ??
                      (dark
                          ? const Color(0xFF77BCEB)
                          : EcjtuColors.smartWorkIcon),
                ),
                const SizedBox(height: 1),
                if (mobile) _MobileTileLabel(title) else title,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MobileTileLabel extends StatelessWidget {
  const _MobileTileLabel(this.label);
  final Text label;

  static final _han = RegExp(r'^[\u3400-\u9fff]{4,64}$');

  int _breakAt(TextPainter painter, String title, int firstEnd) {
    final length = title.length;
    var best = firstEnd;
    var lowest = double.infinity;
    final last = math.min(firstEnd, length - 2);
    for (var i = math.max(2, length - firstEnd); i <= last; i++) {
      final word = painter.getWordBoundary(TextPosition(offset: i));
      final splitsWord = word.start < i && i < word.end;
      final dangling = '与和及或'.contains(title[i - 1]);
      final score = (length - 2 * i).abs().toDouble() +
          (splitsWord || dangling ? 3 : 0) +
          (i * 2 < length ? .25 : 0);
      if (score < lowest) {
        best = i;
        lowest = score;
      }
    }
    return best;
  }

  @override
  Widget build(BuildContext context) {
    final title = label.data!;
    if (!_han.hasMatch(title)) return label;
    final font = DefaultTextStyle.of(context).style.merge(label.style);
    final scaler = MediaQuery.textScalerOf(context);
    final advance = scaler.scale(font.fontSize!) + (font.letterSpacing ?? 0);
    return LayoutBuilder(builder: (context, bounds) {
      if (title.length * advance + 1 < bounds.maxWidth) return label;
      final painter = TextPainter(
        text: TextSpan(text: title, style: font),
        textScaler: scaler,
        textDirection: Directionality.of(context),
        maxLines: 2,
      );
      try {
        painter.layout(maxWidth: bounds.maxWidth);
        if (painter.didExceedMaxLines) return label;
        const start = TextPosition(offset: 0);
        final firstEnd = painter.getLineBoundary(start).end;
        if (firstEnd >= title.length) return label;
        final cut = _breakAt(painter, title, firstEnd);
        if (cut == firstEnd) return label;

        // Prefer a soft wrap so character offsets stay identical to the title.
        if (cut * 2 >= title.length) {
          final line = painter.computeLineMetrics().first;
          final width = line.width * (cut + .25) / firstEnd;
          painter.layout(maxWidth: width);
          if (!painter.didExceedMaxLines &&
              painter.getLineBoundary(start).end == cut) {
            return SizedBox(width: width, child: label);
          }
        }
        // A shorter first phrase cannot be produced by narrowing both lines.
        final split = '${title.substring(0, cut)}\n${title.substring(cut)}';
        painter.text = TextSpan(text: split, style: font);
        painter.layout(maxWidth: bounds.maxWidth);
        if (painter.didExceedMaxLines) return label;
        return Text.rich(
          TextSpan(text: split, semanticsLabel: title),
          style: label.style,
          textAlign: label.textAlign,
          maxLines: label.maxLines,
          overflow: label.overflow,
        );
      } finally {
        painter.dispose();
      }
    });
  }
}

class SmartWorkInlineMessage extends StatelessWidget {
  const SmartWorkInlineMessage({
    super.key,
    required this.message,
    this.error = false,
  });

  final String message;
  final bool error;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final size = MediaQuery.sizeOf(context);
    final border = error
        ? (dark ? const Color(0xFF73484C) : const Color(0xFFE8C8C8))
        : (EcjtuColors.borderFrom(
            context,
            dark ? const Color(0xFF31546B) : EcjtuColors.smartWorkBorder,
          ));
    final background = error
        ? (dark ? const Color(0xFF291C28) : const Color(0xFFFFF7F7))
        : (EcjtuColors.surfaceFrom(
            context,
            dark ? const Color(0xFF101D31) : EcjtuColors.smartWorkSurface,
          ));
    final foreground = error
        ? (dark ? const Color(0xFFFFB7B7) : const Color(0xFF9C3D3D))
        : (EcjtuColors.mutedFrom(
            context,
            dark ? EcjtuColors.darkTextSecondary : const Color(0xFF667B8E),
          ));
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: background,
        border: Border.all(color: border),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Text(
        message,
        style: TextStyle(
          color: foreground,
          fontSize: error
              ? EcjtuMetrics.fontCaptionFor(size)
              : EcjtuMetrics.fontSmallFor(size),
          height: 1.45,
        ),
      ),
    );
  }
}

Widget workbenchAccentCard({
  required Color background,
  required Color border,
  required Color accent,
  required EdgeInsets padding,
  required Widget child,
}) {
  const radius = BorderRadius.all(Radius.circular(7));
  const accentWidth = 3.0;
  final outline = BorderSide(color: border);
  return Container(
    width: double.infinity,
    // The foreground stripe takes no layout space of its own.
    padding: padding.copyWith(left: padding.left + accentWidth - outline.width),
    decoration: BoxDecoration(
      color: background,
      border: Border.fromBorderSide(outline),
      borderRadius: radius,
    ),
    foregroundDecoration: BoxDecoration(
      border: Border(left: BorderSide(color: accent, width: accentWidth)),
      borderRadius: radius,
    ),
    clipBehavior: Clip.antiAlias,
    child: child,
  );
}

class SmartWorkPersonalNote extends StatelessWidget {
  const SmartWorkPersonalNote({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final size = MediaQuery.sizeOf(context);
    return workbenchAccentCard(
      padding: const EdgeInsets.all(18),
      background: EcjtuColors.surfaceFrom(
        context,
        dark ? const Color(0xFF101D31) : const Color(0xFFF8FBFD),
      ),
      border: EcjtuColors.borderFrom(
        context,
        dark ? const Color(0xFF31546B) : const Color(0xFFD5E4EF),
      ),
      accent: dark ? const Color(0xFF61ADFF) : const Color(0xFF3F82A6),
      child: Text(
        message,
        style: TextStyle(
          color: EcjtuColors.mutedFrom(
            context,
            dark ? const Color(0xFF9EACC3) : const Color(0xFF667B8E),
          ),
          fontSize: EcjtuMetrics.fontBodyFor(size),
          fontWeight: FontWeight.w500,
          height: 1.6,
        ),
      ),
    );
  }
}

class SmartWorkGenericEmpty extends StatelessWidget {
  const SmartWorkGenericEmpty({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final size = MediaQuery.sizeOf(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
      child: Text(
        message,
        textAlign: TextAlign.center,
        style: TextStyle(
          color: EcjtuColors.mutedFrom(
            context,
            (EcjtuColors.mutedFrom(
              context,
              dark ? const Color(0xFF9EACC3) : const Color(0xFF667B8E),
            )),
          ),
          fontSize: EcjtuMetrics.isCompact(size) ? 13 : 15,
          height: 1.4,
        ),
      ),
    );
  }
}

class SmartWorkLoading extends StatelessWidget {
  const SmartWorkLoading({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 28),
      child: Center(
        child: SmartWorkLoadingText(
          message: message,
          textAlign: TextAlign.center,
        ),
      ),
    );
  }
}

class SmartWorkLoadingText extends StatelessWidget {
  const SmartWorkLoadingText({
    super.key,
    required this.message,
    this.textKey,
    this.textAlign,
    this.maxLines,
  });
  final String message;
  final Key? textKey;
  final TextAlign? textAlign;
  final int? maxLines;
  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Text(
      message,
      key: textKey,
      textAlign: textAlign,
      maxLines: maxLines,
      overflow: maxLines == null ? null : TextOverflow.ellipsis,
      style: TextStyle(
        color: EcjtuColors.mutedFrom(
          context,
          dark ? const Color(0xFF9EACC3) : const Color(0xFF7B8492),
        ),
        fontSize: EcjtuMetrics.fontBodyFor(MediaQuery.sizeOf(context)),
        height: 1.4,
      ),
    );
  }
}

class SmartWorkUpdatedLabel extends StatelessWidget {
  const SmartWorkUpdatedLabel({super.key, this.updatedAt});

  final DateTime? updatedAt;

  @override
  Widget build(BuildContext context) {
    if (updatedAt == null) return const SizedBox.shrink();
    final value = updatedAt!.toLocal();
    final text =
        '本地更新：${value.year}-${_twoDigits(value.month)}-${_twoDigits(value.day)} '
        '${_twoDigits(value.hour)}:${_twoDigits(value.minute)}';
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.only(top: 2),
      child: Text(
        text,
        style: TextStyle(
          color: EcjtuColors.mutedFrom(
            context,
            dark ? const Color(0xFF91A7BA) : const Color(0xFF7B91A2),
          ),
          fontSize: EcjtuMetrics.fontCaptionFor(MediaQuery.sizeOf(context)),
          height: 1.4,
        ),
      ),
    );
  }
}

class SmartWorkSessionStatus extends StatelessWidget {
  const SmartWorkSessionStatus({
    super.key,
    required this.authenticated,
    this.pending = false,
    this.title,
    this.detail,
    this.actionLabel,
    this.onAction,
  });

  final bool authenticated;
  final bool pending;
  final String? title;
  final String? detail;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final size = MediaQuery.sizeOf(context);
    final detailText =
        detail ?? (authenticated ? '' : '可先查看本地保存的学工信息，有网络后可重新登录');
    final titleColor = authenticated
        ? (dark ? const Color(0xFF71E0AA) : const Color(0xFF18794E))
        : (EcjtuColors.textFrom(
            context,
            dark ? const Color(0xFFE1EDFF) : const Color(0xFF29445D),
          ));
    final markColor = authenticated
        ? (dark ? const Color(0xFF55C894) : const Color(0xFF31966B))
        : (EcjtuColors.mutedFrom(
            context,
            dark ? const Color(0xFFAEBDD2) : const Color(0xFF8AA9BD),
          ));
    final borderColor = EcjtuColors.borderFrom(
      context,
      (EcjtuColors.borderFrom(
        context,
        dark ? const Color(0xFF31546B) : const Color(0xFFD5E4EF),
      )),
    );
    return Align(
      alignment: Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620),
        child: Padding(
          padding: EdgeInsets.only(
            top: authenticated ? 14 : 18,
            bottom: authenticated ? 10 : 14,
          ),
          child: workbenchAccentCard(
            padding: EdgeInsets.symmetric(
              horizontal: authenticated ? 12 : 14,
              vertical: authenticated ? 9 : 12,
            ),
            background: EcjtuColors.surfaceFrom(
              context,
              dark ? const Color(0xFF101D31) : const Color(0xFFF8FBFD),
            ),
            border: borderColor,
            accent: markColor,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                SizedBox(
                  width: authenticated ? 21 : 25,
                  height: authenticated ? 21 : 25,
                  child: Center(
                    child: authenticated
                        ? ClipRect(
                            child: SizedBox(
                              width: 19,
                              height: 19,
                              child: OverflowBox(
                                maxWidth: 28,
                                maxHeight: 28,
                                minWidth: 28,
                                minHeight: 28,
                                alignment: Alignment.center,
                                child: EcjtuIcon(
                                  'smart_work_status.svg',
                                  size: 28,
                                  color: markColor,
                                ),
                              ),
                            ),
                          )
                        : EcjtuIcon(
                            'smart_work_status.svg',
                            size: 23,
                            color: markColor,
                          ),
                  ),
                ),
                SizedBox(width: authenticated ? 10 : 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title ?? (authenticated ? '智慧学工会话可用' : '未确认登录状态'),
                        style: TextStyle(
                          color: titleColor,
                          fontSize: EcjtuMetrics.fontBodyFor(size),
                          fontWeight: FontWeight.w700,
                          height: 1.3,
                        ),
                      ),
                      if (detailText.isNotEmpty)
                        Text(
                          detailText,
                          style: TextStyle(
                            color: EcjtuColors.mutedFrom(
                              context,
                              (EcjtuColors.mutedFrom(
                                context,
                                dark
                                    ? const Color(0xFF9EACC3)
                                    : const Color(0xFF667B8E),
                              )),
                            ),
                            fontSize: EcjtuMetrics.fontCaptionFor(size),
                            height: 1.5,
                          ),
                        ),
                    ],
                  ),
                ),
                if (actionLabel != null && onAction != null)
                  TextButton(
                    onPressed: pending ? null : onAction,
                    style: TextButton.styleFrom(
                      minimumSize: const Size(0, 32),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      foregroundColor: EcjtuColors.textFrom(
                        context,
                        dark
                            ? const Color(0xFFB7D9ED)
                            : const Color(0xFF275B7A),
                      ),
                    ),
                    child: Text(pending ? '正在登录' : actionLabel!),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class SmartWorkDetailHeading extends StatelessWidget {
  const SmartWorkDetailHeading({
    super.key,
    required this.title,
    this.subtitle,
    this.action,
  });

  final String title;
  final String? subtitle;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      constraints: const BoxConstraints(minHeight: 44),
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: EcjtuColors.borderFrom(
              context,
              dark ? const Color(0xFF28465C) : const Color(0xFFDCEAF2),
            ),
          ),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Row(
              children: [
                Flexible(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: workbenchPhoneLayout(context) ? EcjtuGlass.of(context).text : dark
                          ? EcjtuColors.darkTextPrimary
                          : const Color(0xFF263E53),
                      fontSize: EcjtuMetrics.fontBodyFor(size),
                      fontWeight: FontWeight.w700,
                      height: 1.2,
                    ),
                  ),
                ),
                if (subtitle != null && subtitle!.isNotEmpty) ...[
                  const SizedBox(width: 10),
                  Flexible(
                    child: Text(
                      subtitle!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: workbenchPhoneLayout(context) ? EcjtuGlass.of(context).muted : dark
                            ? EcjtuColors.darkTextSecondary
                            : const Color(0xFF667B8E),
                        fontSize: EcjtuMetrics.isCompact(size) ? 13 : 15,
                        height: 1.3,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          ?action,
        ],
      ),
    );
  }
}

class SmartWorkPageHeader extends StatelessWidget {
  const SmartWorkPageHeader({
    super.key,
    required this.title,
    required this.backTitle,
    required this.onBack,
    this.trailing,
    this.inlineTrailing,
    this.fallbackTitle,
    this.backButtonLabel,
  });

  final String title;
  final String? fallbackTitle;
  final String? backButtonLabel;
  final String backTitle;
  final VoidCallback onBack;

  /// Optional extra control (e.g. a search button) shown before the back
  /// button in the header row.
  final Widget? trailing;
  final Widget? inlineTrailing;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final hideBack =
        EcjtuVisibleDirectoryScope.hidesReturn(context, backTitle) ||
        EcjtuDesktopNavigationScope.secondaryOf(context) &&
            const {
              '返回工作台',
              '返回智慧学工',
              '返回教务工具',
              '返回增强插件',
              '返回物理实验',
            }.contains(backTitle);
    if (EcjtuMetrics.phoneLayout(context) && inlineTrailing == null) {
      return MobileDetailHeader(
        title: title, backLabel: backButtonLabel ?? backTitle, onBack: onBack,
        hideBack: hideBack, trailing: trailing,
      );
    }
    final backButton = hideBack
        ? const SizedBox.shrink()
        : SmartWorkHeaderAction(label: backButtonLabel ?? backTitle, onPressed: onBack);

    return SizedBox(
      height: EcjtuMetrics.pageHeaderHeightFor(context),
      child: inlineTrailing != null && trailing != null
          ? Row(
              children: [
                Expanded(
                  child: EcjtuSectionTitle(
                    title,
                    lineHeight: 1.15,
                    fallbackTitle: fallbackTitle,
                  ),
                ),
                const SizedBox(width: 8),
                trailing!,
                const SizedBox(width: 8),
                SizedBox(
                  width: math.min(340, size.width * .32),
                  child: inlineTrailing!,
                ),
                const SizedBox(width: 8),
                backButton,
              ],
            )
          : EcjtuSectionTitle(
              title,
              fallbackTitle: fallbackTitle,
              lineHeight: 1.15,
              action: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (trailing != null) ...[
                    trailing!,
                    const SizedBox(width: 8),
                  ],
                  backButton,
                ],
              ),
            ),
    );
  }
}

class SmartWorkHeaderAction extends StatelessWidget {
  const SmartWorkHeaderAction({
    super.key,
    required this.label,
    required this.onPressed,
  });
  final String label;
  final VoidCallback? onPressed;

  static ButtonStyle styleFor(BuildContext context) =>
      EcjtuBackAction.styleFor(context);

  @override
  Widget build(BuildContext context) =>
      EcjtuBackAction(label: label, onPressed: onPressed);
}

class SmartWorkStudentSection extends StatelessWidget {
  const SmartWorkStudentSection({
    super.key,
    required this.title,
    required this.child,
    this.subtitle,
    this.action,
  });

  final String title;
  final String? subtitle;
  final Widget? action;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final size = MediaQuery.sizeOf(context);
    return Container(
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: EcjtuColors.surfaceFrom(
          context,
          (EcjtuColors.surfaceFrom(
            context,
            dark ? const Color(0xFF101D31) : const Color(0xFFF8FBFD),
          )),
        ),
        border: Border.all(
          color: EcjtuColors.borderFrom(
            context,
            (EcjtuColors.borderFrom(
              context,
              dark ? const Color(0xFF31546B) : const Color(0xFFD5E4EF),
            )),
          ),
        ),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Column(
        children: [
          Container(
            constraints: const BoxConstraints(minHeight: 44),
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: EcjtuColors.borderFrom(
                    context,
                    dark ? const Color(0xFF28465C) : const Color(0xFFDCEAF2),
                  ),
                ),
              ),
            ),
            child: Row(
              children: [
                Flexible(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: EcjtuColors.textFrom(
                        context,
                        dark
                            ? const Color(0xFFE1EDFF)
                            : const Color(0xFF263E53),
                      ),
                      fontSize: EcjtuMetrics.fontBodyFor(size),
                      fontWeight: FontWeight.w700,
                      height: 1.2,
                    ),
                  ),
                ),
                if (subtitle != null && subtitle!.isNotEmpty) ...[
                  const SizedBox(width: 12),
                  Flexible(
                    child: Text(
                      subtitle!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.right,
                      style: TextStyle(
                        color: EcjtuColors.mutedFrom(
                          context,
                          (EcjtuColors.mutedFrom(
                            context,
                            dark
                                ? const Color(0xFF9EACC3)
                                : const Color(0xFF667B8E),
                          )),
                        ),
                        fontSize: EcjtuMetrics.isCompact(size) ? 13 : 15,
                        height: 1.3,
                      ),
                    ),
                  ),
                ],
                if (action != null) ...[const SizedBox(width: 12), action!],
              ],
            ),
          ),
          child,
        ],
      ),
    );
  }
}

class SmartWorkVisibilityButton extends StatelessWidget {
  const SmartWorkVisibilityButton({
    super.key,
    required this.visible,
    required this.onPressed,
    required this.label,
  });

  final bool visible;
  final VoidCallback onPressed;
  final String label;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Semantics(
      button: true,
      label: visible ? '隐藏$label' : '显示$label',
      child: Tooltip(
        message: visible ? '隐藏$label' : '显示$label',
        child: SizedBox(
          width: 28,
          height: 28,
          child: IconButton(
            onPressed: onPressed,
            padding: EdgeInsets.zero,
            splashRadius: 16,
            icon: EcjtuVisibilityGlyph(
              visible: visible,
              size: 17,
              color: dark ? const Color(0xFFA7C4D8) : const Color(0xFF50728A),
            ),
            color: dark ? const Color(0xFFA7C4D8) : const Color(0xFF50728A),
            hoverColor: EcjtuColors.surfaceFrom(
              context,
              dark ? const Color(0xFF1A324C) : const Color(0xFFE5F2FA),
            ),
          ),
        ),
      ),
    );
  }
}

class SmartWorkProfileCard extends StatelessWidget {
  const SmartWorkProfileCard({
    super.key,
    required this.profile,
    required this.identityVisible,
    required this.onToggleIdentity,
    this.onAvatarPressed,
  });

  final SmartWorkStudentProfile profile;
  final bool identityVisible;
  final VoidCallback onToggleIdentity;
  final VoidCallback? onAvatarPressed;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final avatarSource = profile.avatar.trim().isNotEmpty
        ? profile.avatar.trim()
        : profile.avatarUrl.trim();
    final rows = <(String, String)>[
      ('学号', profile.studentId),
      ('姓名', profile.name),
      ('性别', profile.sex),
      ('民族', profile.nation),
      ('籍贯', profile.nativePlace),
      ('政治面貌', profile.politicalStatus),
      ('出生日期', profile.birthday),
      ('身份状态', profile.enrollmentStatus),
      ('入学类别', profile.admissionType),
      ('培养层次', profile.educationLevel),
      ('考生号', profile.candidateNumber),
      ('生源地', profile.sourcePlace),
      ('学习年限', profile.studyYears),
      ('学籍备注', profile.enrollmentNote),
      ('联系电话', profile.phone),
      ('电子邮箱', profile.email),
      ('QQ号码', profile.qq),
      ('紧急联系号码', profile.emergencyPhone),
      ('家庭联系号码', profile.familyPhone),
      ('邮政编码', profile.postcode),
      ('家庭住址', profile.address),
      ('户籍地址', profile.householdAddress),
      ('毕业中学', profile.graduationSchool),
      ('宗教信仰', profile.religiousBelief),
    ].where((row) => row.$2.trim().isNotEmpty).toList(growable: false);
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: EcjtuColors.surfaceFrom(
          context,
          dark ? const Color(0xFF101D31) : EcjtuColors.smartWorkSurface,
        ),
        border: Border.all(
          color: EcjtuColors.borderFrom(
            context,
            dark ? const Color(0xFF31546B) : EcjtuColors.smartWorkBorder,
          ),
        ),
        borderRadius: BorderRadius.circular(7),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          if (avatarSource.isNotEmpty)
            _ProfileIdentity(
              profile: profile,
              source: avatarSource,
              dark: dark,
              showBottomBorder:
                  rows.isNotEmpty || profile.identityNumber.isNotEmpty,
              onAvatarPressed: onAvatarPressed,
            ),
          for (final (index, row) in rows.indexed)
            SmartWorkProfileRow(
              label: row.$1,
              value: row.$2,
              showBottomBorder:
                  index + 1 < rows.length || profile.identityNumber.isNotEmpty,
            ),
          if (profile.identityNumber.isNotEmpty)
            SmartWorkProfileRow(
              label: '身份证号',
              showBottomBorder: false,
              value: identityVisible
                  ? profile.identityNumber
                  : _maskIdentity(profile.identityNumber),
              action: SmartWorkVisibilityButton(
                visible: identityVisible,
                onPressed: onToggleIdentity,
                label: '身份证号',
              ),
            ),
        ],
      ),
    );
  }
}

class SmartWorkProfileRow extends StatelessWidget {
  const SmartWorkProfileRow({
    super.key,
    required this.label,
    required this.value,
    this.action,
    this.showBottomBorder = true,
  });

  final String label;
  final String value;
  final Widget? action;
  final bool showBottomBorder;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final size = MediaQuery.sizeOf(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            style: showBottomBorder ? BorderStyle.solid : BorderStyle.none,
            color: EcjtuColors.borderFrom(
              context,
              dark ? const Color(0xFF28465C) : const Color(0xFFDCEAF2),
            ),
          ),
        ),
      ),
      child: Stack(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Flexible(
                flex: 42,
                fit: FlexFit.loose,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 84),
                  child: Text(
                    label,
                    style: TextStyle(
                      color: dark
                          ? EcjtuColors.darkTextSecondary
                          : const Color(0xFF667B8E),
                      fontSize: EcjtuMetrics.isCompact(size) ? 13 : 15,
                      height: 1.4,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 100,
                child: Padding(
                  padding: EdgeInsets.only(right: action == null ? 0 : 34),
                  child: Text(
                    value,
                    softWrap: true,
                    style: TextStyle(
                      color: workbenchPhoneLayout(context) ? EcjtuGlass.of(context).text : dark
                          ? EcjtuColors.darkTextPrimary
                          : const Color(0xFF263E53),
                      fontSize: EcjtuMetrics.isCompact(size) ? 13 : 15,
                      fontWeight: FontWeight.w600,
                      height: 1.4,
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (action != null) Positioned(top: 0, right: 0, child: action!),
        ],
      ),
    );
  }
}

class _ProfileIdentity extends StatelessWidget {
  const _ProfileIdentity({
    required this.profile,
    required this.source,
    required this.dark,
    required this.showBottomBorder,
    this.onAvatarPressed,
  });

  final SmartWorkStudentProfile profile;
  final String source;
  final bool dark;
  final bool showBottomBorder;
  final VoidCallback? onAvatarPressed;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            style: showBottomBorder ? BorderStyle.solid : BorderStyle.none,
            color: EcjtuColors.borderFrom(
              context,
              dark ? const Color(0xFF28465C) : const Color(0xFFDCEAF2),
            ),
          ),
        ),
      ),
      child: Row(
        children: [
          Tooltip(
            message: onAvatarPressed == null ? '' : '查看完整照片',
            child: Semantics(
              button: onAvatarPressed != null,
              label: onAvatarPressed == null ? '学籍照片' : '查看完整照片',
              child: GestureDetector(
                onTap: onAvatarPressed,
                child: _SmartWorkAvatar(source: source),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              profile.name.isEmpty ? profile.studentId : profile.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: dark
                    ? EcjtuColors.darkTextPrimary
                    : const Color(0xFF263E53),
                fontSize: EcjtuMetrics.fontBodyFor(size),
                fontWeight: FontWeight.w600,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SmartWorkAvatar extends StatelessWidget {
  const _SmartWorkAvatar({required this.source});

  final String source;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 58,
      height: 58,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: EcjtuGlass.of(context).note,
        border: Border.all(color: EcjtuGlass.of(context).contentBorder),
        shape: BoxShape.circle,
      ),
      child: SmartWorkAvatarImage(
        source: source,
        fit: BoxFit.cover,
        alignment: Alignment.topCenter,
      ),
    );
  }
}

class SmartWorkAvatarImage extends StatelessWidget {
  const SmartWorkAvatarImage({
    super.key,
    required this.source,
    this.fit = BoxFit.contain,
    this.alignment = Alignment.center,
  });

  final String source;
  final BoxFit fit;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) {
    if (source.startsWith('data:')) {
      final comma = source.indexOf(',');
      if (comma <= 0) return const SizedBox.shrink();
      try {
        return Image.memory(
          Uint8List.fromList(base64Decode(source.substring(comma + 1))),
          fit: fit,
          alignment: alignment,
          errorBuilder: (_, _, _) => const SizedBox.shrink(),
        );
      } catch (_) {
        return const SizedBox.shrink();
      }
    }
    return Image.network(
      source,
      fit: fit,
      alignment: alignment,
      errorBuilder: (_, _, _) => const SizedBox.shrink(),
    );
  }
}

class SmartWorkAvatarDialog extends StatelessWidget {
  const SmartWorkAvatarDialog({super.key, required this.source});

  final String source;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final size = MediaQuery.sizeOf(context);
    final maxWidth = math.min(size.width * .82, 390.0);
    final maxHeight = math.min(size.height * .78, 480.0);
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(16),
      child: Container(
        width: maxWidth,
        height: maxHeight,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: EcjtuColors.surfaceFrom(
            context,
            (EcjtuColors.surfaceFrom(
              context,
              dark ? const Color(0xFF101D31) : const Color(0xFFF8FBFD),
            )),
          ),
          border: Border.all(
            color: EcjtuColors.borderFrom(
              context,
              dark ? const Color(0xFF395D7C) : const Color(0xFF5D7F98),
            ),
          ),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Column(
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: IconButton(
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close_rounded),
                tooltip: '关闭',
              ),
            ),
            Expanded(
              child: Center(child: SmartWorkAvatarImage(source: source)),
            ),
          ],
        ),
      ),
    );
  }
}

class SmartWorkRecordTable extends StatelessWidget {
  const SmartWorkRecordTable({
    super.key,
    required this.columns,
    required this.rows,
    this.emptyLabel = '暂无记录',
    this.studentTable = false,
    this.embedded = false,
  });

  final List<String> columns;
  final List<List<String>> rows;
  final String emptyLabel;
  final bool studentTable;
  final bool embedded;

  @override
  Widget build(BuildContext context) {
    if (columns.isEmpty) return SmartWorkInlineMessage(message: emptyLabel);
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 620 && studentTable) {
          return _CompactStudentTable(
            columns: columns,
            rows: rows,
            embedded: embedded,
          );
        }
        return _WideRecordTable(
          columns: columns,
          rows: rows,
          embedded: embedded,
        );
      },
    );
  }
}

class _WideRecordTable extends StatelessWidget {
  const _WideRecordTable({
    required this.columns,
    required this.rows,
    required this.embedded,
  });

  final List<String> columns;
  final List<List<String>> rows;
  final bool embedded;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return LayoutBuilder(
      builder: (context, constraints) {
        final minimumWidth = columns.length * 130.0;
        final availableWidth = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : minimumWidth;
        final tableWidth = availableWidth > minimumWidth
            ? availableWidth
            : minimumWidth;
        final content = SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width: tableWidth,
            child: Table(
              defaultColumnWidth: const FlexColumnWidth(),
              defaultVerticalAlignment: TableCellVerticalAlignment.middle,
              border: TableBorder(
                horizontalInside: BorderSide(
                  color: EcjtuColors.borderFrom(
                    context,
                    EcjtuColors.borderFrom(
                      context,
                      dark ? const Color(0xFF28465C) : const Color(0xFFDCEAF2),
                    ),
                  ),
                ),
              ),
              children: [
                _recordTableRow(context, columns, header: true, dark: dark),
                if (rows.isEmpty)
                  _recordTableRow(
                    context,
                    List<String>.filled(columns.length, '无'),
                    header: false,
                    dark: dark,
                  )
                else
                  for (final row in rows)
                    _recordTableRow(context, row, header: false, dark: dark),
              ],
            ),
          ),
        );
        if (embedded) return content;
        return Container(
          width: double.infinity,
          decoration: BoxDecoration(
            color: EcjtuColors.surfaceFrom(
              context,
              EcjtuColors.surfaceFrom(
                context,
                dark ? const Color(0xFF101D31) : EcjtuColors.smartWorkSurface,
              ),
            ),
            border: Border.all(
              color: EcjtuColors.borderFrom(
                context,
                EcjtuColors.borderFrom(
                  context,
                  dark ? const Color(0xFF31546B) : EcjtuColors.smartWorkBorder,
                ),
              ),
            ),
            borderRadius: BorderRadius.circular(7),
          ),
          clipBehavior: Clip.antiAlias,
          child: content,
        );
      },
    );
  }
}

TableRow _recordTableRow(
  BuildContext context,
  List<String> values, {
  required bool header,
  required bool dark,
}) => TableRow(
  decoration: header
      ? BoxDecoration(
          color:
              EcjtuControlPalette.maybeOf(context)?.subtle ??
              (EcjtuColors.surfaceFrom(
                context,
                dark ? const Color(0xFF172B42) : const Color(0xFFEEF6FB),
              )),
        )
      : null,
  children: [
    for (final value in values)
      Builder(
        builder: (context) => Container(
          constraints: const BoxConstraints(minHeight: 42),
          alignment: Alignment.centerLeft,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          child: Text(
            value.isEmpty ? '无' : value,
            softWrap: true,
            style: TextStyle(
              color: EcjtuColors.textFrom(
                context,
                header
                    ? (dark ? const Color(0xFFA7C4D8) : const Color(0xFF4F6D82))
                    : (dark
                          ? EcjtuColors.darkTextPrimary
                          : const Color(0xFF263E53)),
              ),
              fontSize: EcjtuMetrics.fontSmallFor(MediaQuery.sizeOf(context)),
              fontWeight: header ? FontWeight.w600 : FontWeight.w400,
              height: 1.4,
            ),
          ),
        ),
      ),
  ],
);

class _CompactStudentTable extends StatelessWidget {
  const _CompactStudentTable({
    required this.columns,
    required this.rows,
    required this.embedded,
  });

  final List<String> columns;
  final List<List<String>> rows;
  final bool embedded;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final size = MediaQuery.sizeOf(context);
    final displayRows = rows.isEmpty
        ? <List<String>>[List<String>.filled(columns.length, '无')]
        : rows;
    final content = Column(
      children: [
        for (final (index, row) in displayRows.indexed)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(
                  style: index == 0 ? BorderStyle.none : BorderStyle.solid,
                  color: EcjtuColors.borderFrom(
                    context,
                    dark ? const Color(0xFF28465C) : const Color(0xFFDCEAF2),
                  ),
                ),
              ),
            ),
            child: GridView.builder(
              itemCount: columns.length,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisExtent: 54,
              ),
              itemBuilder: (context, index) {
                final value = index < row.length && row[index].isNotEmpty
                    ? row[index]
                    : '无';
                return Padding(
                  padding: const EdgeInsets.all(7),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        columns[index],
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: EcjtuColors.mutedFrom(
                            context,
                            (EcjtuColors.mutedFrom(
                              context,
                              dark
                                  ? const Color(0xFF9EACC3)
                                  : const Color(0xFF667B8E),
                            )),
                          ),
                          fontSize: EcjtuMetrics.fontCaptionFor(size),
                          height: 1.25,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        value,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: EcjtuColors.textFrom(
                            context,
                            dark
                                ? const Color(0xFFE1EDFF)
                                : const Color(0xFF263E53),
                          ),
                          fontSize: EcjtuMetrics.isCompact(size) ? 13 : 15,
                          fontWeight: FontWeight.w600,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
      ],
    );
    if (embedded) return content;
    return Container(
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: EcjtuColors.surfaceFrom(
          context,
          dark ? const Color(0xFF101D31) : EcjtuColors.smartWorkSurface,
        ),
        border: Border.all(
          color: EcjtuColors.borderFrom(
            context,
            dark ? const Color(0xFF31546B) : EcjtuColors.smartWorkBorder,
          ),
        ),
        borderRadius: BorderRadius.circular(7),
      ),
      child: content,
    );
  }
}

class SmartWorkDormitoryGrid extends StatelessWidget {
  const SmartWorkDormitoryGrid({super.key, required this.members});

  final List<SmartWorkDormitoryMember> members;

  @override
  Widget build(BuildContext context) {
    final gap = 10.0;
    const minimumCardWidth = 235.0;
    return LayoutBuilder(
      builder: (context, constraints) {
        var columns = ((constraints.maxWidth + gap) / (minimumCardWidth + gap))
            .floor();
        if (columns < 1) columns = 1;
        final cardWidth =
            (constraints.maxWidth - gap * (columns - 1)) / columns;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final member in members)
              SizedBox(
                width: cardWidth,
                child: SmartWorkDormitoryCard(member: member),
              ),
          ],
        );
      },
    );
  }
}

class SmartWorkDormitoryCard extends StatelessWidget {
  const SmartWorkDormitoryCard({super.key, required this.member});

  final SmartWorkDormitoryMember member;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final size = MediaQuery.sizeOf(context);
    return Container(
      decoration: BoxDecoration(
        color: EcjtuColors.surfaceFrom(
          context,
          dark ? const Color(0xFF101D31) : EcjtuColors.smartWorkSurface,
        ),
        border: Border.all(
          color: EcjtuColors.borderFrom(
            context,
            dark ? const Color(0xFF31546B) : EcjtuColors.smartWorkBorder,
          ),
        ),
        borderRadius: BorderRadius.circular(7),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            color: Color.alphaBlend(
              Theme.of(
                context,
              ).colorScheme.primary.withValues(alpha: dark ? .14 : .06),
              workbenchPhoneLayout(context) ? EcjtuGlass.of(context).card : dark ? const Color(0xFF242424) : Colors.white,
            ),
            child: Text(
              '${member.name.isEmpty ? '无' : member.name} · ${member.bed.isEmpty ? '无' : member.bed}',
              softWrap: true,
              style: TextStyle(
                color: EcjtuColors.textFor(context),
                fontSize: EcjtuMetrics.isCompact(size) ? 13 : 15,
                fontWeight: FontWeight.w700,
                height: 1.4,
              ),
            ),
          ),
          _DormitoryField(label: '学号', value: _display(member.studentId)),
          _DormitoryField(label: '学院', value: _display(member.college)),
          _DormitoryField(label: '班级', value: _display(member.className)),
        ],
      ),
    );
  }
}

class _DormitoryField extends StatelessWidget {
  const _DormitoryField({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final size = MediaQuery.sizeOf(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 66,
            child: Text(
              label,
              style: TextStyle(
                color: EcjtuColors.mutedFrom(
                  context,
                  (EcjtuColors.mutedFrom(
                    context,
                    dark ? const Color(0xFF9EACC3) : const Color(0xFF667B8E),
                  )),
                ),
                fontSize: EcjtuMetrics.fontCaptionFor(size),
                height: 1.4,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              value,
              softWrap: true,
              style: TextStyle(
                color: EcjtuColors.textFrom(
                  context,
                  dark ? const Color(0xFFE1EDFF) : const Color(0xFF263E53),
                ),
                fontSize: EcjtuMetrics.isCompact(size) ? 13 : 15,
                fontWeight: FontWeight.w600,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SmartWorkRecordCardHeading extends StatelessWidget {
  const _SmartWorkRecordCardHeading({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final fontSize = EcjtuMetrics.fontBodyFor(MediaQuery.sizeOf(context));
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: EcjtuColors.borderFrom(
              context,
              dark ? const Color(0xFF28465C) : const Color(0xFFDCEAF2),
            ),
          ),
        ),
      ),
      child: Text(
        title,
        softWrap: true,
        style: TextStyle(
          color: EcjtuColors.textFrom(
            context,
            dark ? const Color(0xFFE1EDFF) : const Color(0xFF263E53),
          ),
          fontSize: fontSize,
          fontWeight: FontWeight.w600,
          height: 1.35,
        ),
      ),
    );
  }
}

class SmartWorkSportCard extends StatelessWidget {
  const SmartWorkSportCard({super.key, required this.grade});

  final SmartWorkSportGrade grade;

  @override
  Widget build(BuildContext context) {
    final fields = <(String, String)>[
      ('总分', grade.totalScore),
      ('缓测分', grade.deferredScore),
      ('补测分', grade.retestScore),
      ('更正分', grade.correctionScore),
      ('奖励分', grade.rewardScore),
    ];
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: EcjtuColors.surfaceFrom(
          context,
          Theme.of(context).brightness == Brightness.dark
              ? const Color(0xFF101D31)
              : EcjtuColors.smartWorkSurface,
        ),
        border: Border.all(
          color: EcjtuColors.borderFrom(
            context,
            Theme.of(context).brightness == Brightness.dark
                ? const Color(0xFF31546B)
                : EcjtuColors.smartWorkBorder,
          ),
        ),
        borderRadius: BorderRadius.circular(7),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          _SmartWorkRecordCardHeading(
            title: grade.term.isEmpty ? '未知学年' : grade.term,
          ),
          for (final (index, field) in fields.indexed)
            SmartWorkProfileRow(
              label: field.$1,
              value: _display(field.$2),
              showBottomBorder: index + 1 < fields.length,
            ),
        ],
      ),
    );
  }
}

class SmartWorkEvaluationCard extends StatelessWidget {
  const SmartWorkEvaluationCard({super.key, required this.evaluation});

  final SmartWorkEvaluation evaluation;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: EcjtuColors.surfaceFrom(
          context,
          Theme.of(context).brightness == Brightness.dark
              ? const Color(0xFF101D31)
              : EcjtuColors.smartWorkSurface,
        ),
        border: Border.all(
          color: EcjtuColors.borderFrom(
            context,
            Theme.of(context).brightness == Brightness.dark
                ? const Color(0xFF31546B)
                : EcjtuColors.smartWorkBorder,
          ),
        ),
        borderRadius: BorderRadius.circular(7),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          _SmartWorkRecordCardHeading(
            title: evaluation.batchName.isEmpty ? '未知批次' : evaluation.batchName,
          ),
          SmartWorkProfileRow(label: 'F', value: _display(evaluation.score)),
          SmartWorkProfileRow(
            label: '奖学金',
            value: _display(evaluation.scholarship),
            showBottomBorder: false,
          ),
        ],
      ),
    );
  }
}

String _display(String value) => value.trim().isEmpty ? '无' : value;

String _maskIdentity(String value) {
  final text = value.trim();
  if (text.length <= 4) return '*' * text.length;
  return '${text.substring(0, 2)}${'*' * (text.length - 4)}${text.substring(text.length - 2)}';
}

String _twoDigits(int value) => value.toString().padLeft(2, '0');

class SmartWorkUnreadBadge extends StatelessWidget {
  const SmartWorkUnreadBadge({super.key, required this.count});
  final int count;
  @override
  Widget build(BuildContext context) => Semantics(
    label: '$count 条未读消息',
    child: IgnorePointer(
      child: Container(
        width: 8,
        height: 8,
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.primary,
          shape: BoxShape.circle,
        ),
      ),
    ),
  );
}

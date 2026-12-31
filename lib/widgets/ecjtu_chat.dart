import 'package:huazhu/widgets/ecjtu_text_field.dart';
import 'package:flutter/material.dart';
import 'package:huazhu/widgets/ecjtu_scrollbar.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/services.dart';

import '../features/workbench/message_scroll_boundary.dart';
import '../theme/ecjtu_theme.dart';
import 'ecjtu_page.dart';
import 'ecjtu_text_context_menu.dart';

class EcjtuChatSurface extends StatelessWidget {
  const EcjtuChatSurface({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
  });
  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final platform = Theme.of(context).platform;
    final mobile =
        platform == TargetPlatform.android || platform == TargetPlatform.iOS;
    return mobile ? child : EcjtuCard(padding: padding, child: child);
  }
}

class EcjtuChatHeader extends StatelessWidget {
  const EcjtuChatHeader({
    super.key,
    required this.title,
    this.actions = const [],
  });
  final Widget title;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final mobile = EcjtuMetrics.phoneLayout(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: mobile
            ? Color.alphaBlend(
                colors.primary.withValues(alpha: dark ? .16 : .06),
                dark ? const Color(0xFF252525) : Colors.white,
              )
            : Color.alphaBlend(
                colors.primary.withValues(alpha: dark ? .15 : .07),
                colors.surface,
              ),
        border: Border.all(color: colors.primary.withValues(alpha: .18)),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        children: [
          Expanded(
            child: DefaultTextStyle.merge(
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(color: colors.primary),
              child: title,
            ),
          ),
          ...actions,
        ],
      ),
    );
  }
}

class _MessageList extends ListView {
  const _MessageList({
    required this.preserveAnchor,
    super.scrollCacheExtent,
    super.key,
    super.controller,
    super.reverse,
    super.shrinkWrap,
    super.primary,
    super.padding,
    required super.childrenDelegate,
  }) : super.custom();
  final ValueGetter<bool>? preserveAnchor;
  @override
  Widget buildChildLayout(BuildContext context) => preserveAnchor == null
      ? super.buildChildLayout(context)
      : _MessageSliver(delegate: childrenDelegate, preserve: preserveAnchor!);
}

class _MessageSliver extends SliverList {
  const _MessageSliver({required super.delegate, required this.preserve});
  final ValueGetter<bool> preserve;
  @override
  RenderSliverList createRenderObject(BuildContext context) =>
      _AnchoredMessages(context as SliverMultiBoxAdaptorElement, preserve);
  @override
  void updateRenderObject(
    BuildContext context,
    covariant _AnchoredMessages renderObject,
  ) {
    renderObject.preserve = preserve;
  }
}

class _AnchoredMessages extends RenderSliverList {
  _AnchoredMessages(RenderSliverBoxChildManager manager, this.preserve)
    : super(childManager: manager);
  ValueGetter<bool> preserve;
  RenderBox? _anchor;
  double _edge = 0;

  @override
  void performLayout() {
    super.performLayout();
    if (geometry?.scrollOffsetCorrection != null) {
      _anchor = null;
      return;
    }
    final reverse = constraints.axisDirection == AxisDirection.up;
    final start = constraints.scrollOffset;
    final end = start + constraints.remainingPaintExtent;
    RenderBox? next;
    var edge = 0.0;
    var delta = 0.0;
    for (var child = firstChild; child != null; child = childAfter(child)) {
      final offset = childScrollOffset(child);
      if (offset == null) continue;
      final bottom = offset + paintExtentOf(child);
      // In a reversed list the visual top is the trailing layout edge.
      final top = reverse ? bottom : offset;
      if (identical(child, _anchor)) delta = top - _edge;
      if (bottom > start && offset < end && (next == null || reverse)) {
        next = child;
        edge = top;
      }
    }
    _anchor = next;
    _edge = edge;
    if (delta.abs() > 0.01 && preserve()) {
      final correction = delta.clamp(-start, double.infinity);
      if (correction != 0) {
        _anchor = null;
        geometry = SliverGeometry(scrollOffsetCorrection: correction);
      }
    }
  }
}

class EcjtuChatTimeline extends StatelessWidget {
  const EcjtuChatTimeline({
    this.scrollCacheExtent,
    super.key,
    required this.controller,
    required this.itemCount,
    required this.itemBuilder,
    this.listKey,
    this.plain = false,
    this.reverse = true,
    this.shrinkWrap = false,
    this.padding = const EdgeInsets.all(10),
    this.findChildIndexCallback,
    this.preserveAnchor,
  });
  final ScrollController controller;
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final Key? listKey;
  final ScrollCacheExtent? scrollCacheExtent;
  final bool plain;
  final bool reverse;
  final bool shrinkWrap;
  final EdgeInsetsGeometry padding;
  final ChildIndexGetter? findChildIndexCallback;
  final ValueGetter<bool>? preserveAnchor;

  @override
  Widget build(BuildContext context) {
    final timeline = MessageScrollBoundary(
      controller: controller,
      child: Builder(
        builder: (context) {
          final content = _MessageList(
            preserveAnchor: preserveAnchor,
            scrollCacheExtent: scrollCacheExtent,
            key: listKey,
            controller: controller,
            reverse: reverse,
            shrinkWrap: shrinkWrap,
            primary: false,
            padding: padding,
            childrenDelegate: SliverChildBuilderDelegate(
              itemBuilder,
              childCount: itemCount,
              findChildIndexCallback: findChildIndexCallback,
            ),
          );
          final platform = Theme.of(context).platform;
          if (platform == TargetPlatform.android ||
              platform == TargetPlatform.iOS) {
            return ScrollConfiguration(
              behavior: ScrollConfiguration.of(
                context,
              ).copyWith(scrollbars: false),
              child: content,
            );
          }
          return EcjtuScrollbar(
            controller: controller,
            thumbVisibility: true,
            thickness: 9,
            minThumbLength: 48,
            child: ScrollConfiguration(
              behavior: ScrollConfiguration.of(
                context,
              ).copyWith(scrollbars: false),
              child: content,
            ),
          );
        },
      ),
    );
    return plain
        ? timeline
        : DecoratedBox(
            decoration: BoxDecoration(
              color: Theme.of(context).brightness == Brightness.dark
                  ? const Color(0xFF191919)
                  : const Color(0xFFF2F4F6),
              borderRadius: BorderRadius.circular(6),
            ),
            child: timeline,
          );
  }
}

class EcjtuChatBubble extends StatelessWidget {
  const EcjtuChatBubble({
    super.key,
    required this.child,
    this.mine = false,
    this.media = false,
    this.avatar,
    this.footer,
  });
  final Widget child;
  final bool mine, media;
  final Widget? avatar;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final mobile = EcjtuMetrics.phoneLayout(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: mine ? MainAxisAlignment.end : MainAxisAlignment.start,
      children: [
        if (avatar != null) ...[avatar!, const SizedBox(width: 8)],
        Flexible(
          child: Column(
            crossAxisAlignment: mine
                ? CrossAxisAlignment.end
                : CrossAxisAlignment.start,
            children: [
              if (mobile && media)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: child,
                  ),
                )
              else
                Container(
                  constraints: const BoxConstraints(maxWidth: 480),
                  margin: const EdgeInsets.only(bottom: 4),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: mobile
                        ? (mine
                              ? Color.alphaBlend(
                                  colors.primary.withValues(
                                    alpha: dark ? .22 : .12,
                                  ),
                                  dark ? const Color(0xFF252525) : Colors.white,
                                )
                              : dark
                              ? const Color(0xFF2C2C2C)
                              : Colors.white)
                        : mine
                        ? Color.alphaBlend(
                            colors.primary.withValues(alpha: dark ? .24 : .12),
                            colors.surface,
                          )
                        : colors.surface,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: mobile
                          ? colors.onSurface.withValues(alpha: dark ? .16 : .12)
                          : colors.outlineVariant,
                    ),
                  ),
                  child: DefaultTextStyle.merge(
                    style: const TextStyle(fontSize: 16, height: 1.5),
                    child: SelectionArea(
                      contextMenuBuilder:
                          buildEcjtuPlatformSelectionContextMenu,
                      child: child,
                    ),
                  ),
                ),
              ?footer,
            ],
          ),
        ),
      ],
    );
  }
}

class EcjtuChatComposer extends StatelessWidget {
  const EcjtuChatComposer({
    super.key,
    required this.controller,
    required this.sendAction,
    this.onSubmit,
    this.fieldKey,
    this.hintText = '输入消息',
    this.maxLines = 3,
    this.accessory,
    this.leadingActions = const [],
    this.inputDecoration,
    this.footer,
    this.focusNode,
    this.textInputAction,
    this.onSubmitted,
    this.contentInsertionConfiguration,
    this.contextMenuBuilder,
    this.followCaret = false,
  });
  final TextEditingController controller;
  final Widget sendAction;
  final VoidCallback? onSubmit;
  final Key? fieldKey;
  final String hintText;
  final int maxLines;
  final Widget? accessory;
  final List<Widget> leadingActions;
  final InputDecoration? inputDecoration;
  final Widget? footer;
  final FocusNode? focusNode;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onSubmitted;
  final ContentInsertionConfiguration? contentInsertionConfiguration;
  final EditableTextContextMenuBuilder? contextMenuBuilder;
  final bool followCaret;

  @override
  Widget build(BuildContext context) => _ComposerCaretFollower(
    controller: controller,
    enabled: followCaret,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.enter, control: true): () {
              final composing = controller.value.composing;
              if (!composing.isValid || composing.isCollapsed) onSubmit?.call();
            },
            const SingleActivator(LogicalKeyboardKey.enter, meta: true): () {
              final composing = controller.value.composing;
              if (!composing.isValid || composing.isCollapsed) onSubmit?.call();
            },
            const SingleActivator(LogicalKeyboardKey.escape): () {
              FocusManager.instance.primaryFocus?.unfocus();
            },
          },
          child: EcjtuTextField(
            key: fieldKey,
            controller: controller,
            focusNode: focusNode,
            textInputAction: textInputAction,
            onSubmitted: onSubmitted,
            contentInsertionConfiguration: contentInsertionConfiguration,
            contextMenuBuilder:
                contextMenuBuilder ?? buildEcjtuPlatformTextContextMenu,
            style: const TextStyle(fontSize: 16, height: 1.5),
            minLines: 1,
            maxLines: maxLines,
            decoration: inputDecoration ?? InputDecoration(hintText: hintText),
          ),
        ),
        ?accessory,
        if (footer != null)
          footer!
        else ...[
          const SizedBox(height: 10),
          Row(children: [...leadingActions, const Spacer(), sendAction]),
        ],
      ],
    ),
  );
}

class _ComposerCaretFollower extends StatefulWidget {
  const _ComposerCaretFollower({
    required this.controller,
    required this.enabled,
    required this.child,
  });
  final TextEditingController controller;
  final bool enabled;
  final Widget child;
  @override
  State<_ComposerCaretFollower> createState() => _ComposerCaretFollowerState();
}

class _ComposerCaretFollowerState extends State<_ComposerCaretFollower> {
  bool _scheduled = false;
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_changed);
  }

  @override
  void didUpdateWidget(_ComposerCaretFollower oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_changed);
      widget.controller.addListener(_changed);
    }
  }

  void _changed() {
    if (!widget.enabled || _scheduled) return;
    final composing = widget.controller.value.composing;
    if (defaultTargetPlatform == TargetPlatform.iOS &&
        composing.isValid &&
        !composing.isCollapsed)
      return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (!mounted || !widget.enabled || !widget.controller.selection.isValid)
        return;
      EditableTextState? editor;
      void visit(Element element) {
        if (element is StatefulElement &&
            element.state is EditableTextState &&
            identical(
              (element.widget as EditableText).controller,
              widget.controller,
            )) {
          editor = element.state as EditableTextState;
        } else if (editor == null) {
          element.visitChildren(visit);
        }
      }

      context.visitChildElements(visit);
      if (editor?.widget.focusNode.hasFocus == true) {
        editor!.bringIntoView(widget.controller.selection.extent);
      }
    });
  }

  @override
  void dispose() {
    widget.controller.removeListener(_changed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';

import '../../widgets/ecjtu_chat.dart';

class AiChatTimeline extends StatefulWidget {
  const AiChatTimeline({
    super.key,
    required this.controller,
    required this.itemCount,
    required this.itemBuilder,
    this.listKey,
    this.latestFirst = false,
    this.padding = const EdgeInsets.all(12),
    this.findChildIndexCallback,
  });
  final ScrollController controller;
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final Key? listKey;
  final bool latestFirst;
  final EdgeInsetsGeometry padding;
  final ChildIndexGetter? findChildIndexCallback;

  @override
  State<AiChatTimeline> createState() => _AiChatTimelineState();
}

class _AiChatTimelineState extends State<AiChatTimeline> {
  bool _following = true;
  bool _scheduled = false;
  bool _scrolling = false;

  void _follow() {
    // A reversed viewport already pins its newest child at offset zero.
    if (widget.latestFirst || !_following || _scrolling || _scheduled) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (!mounted ||
          !_following ||
          _scrolling ||
          !widget.controller.hasClients) {
        return;
      }
      final position = widget.controller.position;
      if (!widget.latestFirst && position.pixels != position.maxScrollExtent) {
        widget.controller.jumpTo(position.maxScrollExtent);
      }
    });
  }

  @override
  void didUpdateWidget(AiChatTimeline oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.listKey != widget.listKey) {
      _following = true;
      _scrolling = false;
    }
    _follow();
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerSignal: (event) {
      // A small upward wheel step can still be within the follow threshold.
      // Suspend before Scrollable applies it, including pending frame callbacks.
      if (event is PointerScrollEvent && event.scrollDelta.dy < 0) {
        _following = false;
      }
    },
    onPointerPanZoomUpdate: (event) {
      if (event.panDelta.dy > 0) {
        _following = false;
      }
    },
    child: NotificationListener<ScrollNotification>(
      onNotification: (notice) {
        if (notice.depth != 0) return false;
        if (notice is ScrollStartNotification) {
          _scrolling = true;
        } else if (notice is ScrollEndNotification) {
          _scrolling = false;
          _following =
              (widget.latestFirst
                  ? notice.metrics.extentBefore
                  : notice.metrics.extentAfter) <=
              0.01;
        }
        if (notice is UserScrollNotification &&
            notice.direction ==
                (widget.latestFirst
                    ? ScrollDirection.reverse
                    : ScrollDirection.forward)) {
          _following = false;
        }
        return false;
      },
      child: NotificationListener<ScrollMetricsNotification>(
        onNotification: (notice) {
          if (notice.depth == 0) {
            if (widget.latestFirst && notice.metrics.pixels > 0) {
              _following = false;
            }
            _follow();
          }
          return false;
        },
        child: Align(
          alignment: Alignment.topCenter,
          child: EcjtuChatTimeline(
            controller: widget.controller,
            plain: true,
            preserveAnchor: widget.findChildIndexCallback == null
                ? null
                : () => !_following && !_scrolling,
            reverse: widget.latestFirst,
            shrinkWrap: widget.latestFirst,
            listKey: widget.listKey,
            itemCount: widget.itemCount,
            itemBuilder: (context, index) {
              final child = widget.itemBuilder(
                context,
                widget.latestFirst ? widget.itemCount - 1 - index : index,
              );
              return _MessageStorage(key: child.key, child: child);
            },
            padding: widget.padding,
            findChildIndexCallback: widget.findChildIndexCallback == null
                ? null
                : (key) {
                    final index = widget.findChildIndexCallback!(key);
                    return index == null
                        ? null
                        : widget.latestFirst
                        ? widget.itemCount - 1 - index
                        : index;
                  },
          ),
        ),
      ),
    ),
  );
}

// Nested scrollables must never restore or overwrite the timeline's offset.
class _MessageStorage extends StatefulWidget {
  const _MessageStorage({super.key, required this.child});
  final Widget child;

  @override
  StatefulElement createElement() => _MessageStorageElement(this);

  @override
  State<_MessageStorage> createState() => _MessageStorageState();
}

class _MessageStorageElement extends StatefulElement with NotifiableElementMixin {
  _MessageStorageElement(_MessageStorage super.widget);

  @override
  bool onNotification(Notification notification) =>
      notification is ScrollNotification ||
      notification is ScrollMetricsNotification;
}

class _MessageStorageState extends State<_MessageStorage> {
  final _bucket = PageStorageBucket();

  @override
  Widget build(BuildContext context) =>
      PageStorage(bucket: _bucket, child: widget.child);
}

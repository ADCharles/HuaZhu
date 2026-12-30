import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show SelectedContent;
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import '../../widgets/ecjtu_text_context_menu.dart';

class AiChatMarkdownBody extends StatefulWidget {
  const AiChatMarkdownBody({
    super.key,
    required this.data,
    this.styleSheet,
    this.onTapLink,
    this.imageBuilder,
    this.selectable = true,
    this.renderInterval = const Duration(milliseconds: 32),
    this.streaming = true,
    this.onSelectionChanged,
  });

  final String data;
  final MarkdownStyleSheet? styleSheet;
  final MarkdownTapLinkCallback? onTapLink;
  final MarkdownImageBuilder? imageBuilder;
  final bool selectable;
  final Duration renderInterval;
  final bool streaming;
  final ValueChanged<SelectedContent?>? onSelectionChanged;

  @override
  State<AiChatMarkdownBody> createState() => _AiChatMarkdownBodyState();
}

class _AiChatMarkdownBodyState extends State<AiChatMarkdownBody> {
  late String _displayedData = widget.data;
  Timer? _renderTimer;
  SelectionArea? _selectionArea;

  void _armRenderBudget() {
    _renderTimer = Timer(widget.renderInterval, () {
      _renderTimer = null;
      if (!mounted || _displayedData == widget.data) return;
      setState(() => _displayedData = widget.data);
      _armRenderBudget();
    });
  }

  @override
  void didUpdateWidget(AiChatMarkdownBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.selectable ||
        widget.onSelectionChanged != oldWidget.onSelectionChanged) {
      _selectionArea = null;
    }
    if (widget.data == _displayedData) return;
    if (!widget.streaming ||
        widget.data.length <= 4096 ||
        widget.renderInterval <= Duration.zero) {
      _renderTimer?.cancel();
      _renderTimer = null;
      _displayedData = widget.data;
    } else if (_renderTimer == null) {
      _displayedData = widget.data;
      _armRenderBudget();
    }
  }

  @override
  void dispose() {
    _renderTimer?.cancel();
    super.dispose();
  }

  // Parent builders can replace their closures without changing the document.
  void _onTapLink(String text, String? href, String title) =>
      widget.onTapLink?.call(text, href, title);

  Widget _buildImage(Uri uri, String? title, String? alt) =>
      widget.imageBuilder!(uri, title, alt);

  @override
  Widget build(BuildContext context) {
    final body = MarkdownBody(
      data: _displayedData,
      fitContent: false,
      selectable: false,
      styleSheet: widget.styleSheet,
      onTapLink: widget.onTapLink == null ? null : _onTapLink,
      imageBuilder: widget.imageBuilder == null ? null : _buildImage,
    );
    if (!widget.selectable) return body;
    // Only the builder below the selection controls depends on streamed text.
    return _MarkdownScope(
      body: body,
      child: _selectionArea ??= SelectionArea(
        contextMenuBuilder: buildEcjtuSelectionContextMenu,
        onSelectionChanged: widget.onSelectionChanged,
        child: const Builder(builder: _MarkdownScope.buildBody),
      ),
    );
  }
}

class _MarkdownScope extends InheritedWidget {
  const _MarkdownScope({required this.body, required super.child});

  final MarkdownBody body;

  static Widget buildBody(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_MarkdownScope>()!.body;

  @override
  bool updateShouldNotify(_MarkdownScope oldWidget) =>
      !identical(body.data, oldWidget.body.data) ||
      !identical(body.styleSheet, oldWidget.body.styleSheet) ||
      body.onTapLink != oldWidget.body.onTapLink ||
      body.imageBuilder != oldWidget.body.imageBuilder;
}

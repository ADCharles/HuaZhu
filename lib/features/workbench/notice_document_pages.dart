import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../widgets/ecjtu_dialog.dart';
import 'package:pdfrx_engine/pdfrx_engine.dart';

import '../../app/remote_features.dart';
import 'notices_calendar_models.dart';
import 'pdf_content_reader.dart';

class NoticeDocument {
  NoticeDocument._(this.count, this._pdf, this._source);
  final int count;
  final PdfDocument? _pdf;
  final NoticePreviewSource? _source;
  final _windows = <int, Future<NoticePageWindow>>{};
  final _ratios = <int, double>{};
  bool _closed = false;
  int _active = 0;

  static Future<NoticeDocument> local(Uint8List bytes) async {
    final pdf = await PdfContentReader().openDocument(bytes);
    if (pdf.pages.isEmpty) {
      await pdf.dispose();
      throw const FormatException();
    }
    return NoticeDocument._(pdf.pages.length, pdf, null);
  }

  static Future<NoticeDocument> remote(NoticePreviewSource source) async {
    final window = await source.pages(1);
    if (window.count < 1 || !window.pages.containsKey(1))
      throw const FormatException();
    return NoticeDocument._(window.count, null, source)
      .._windows[1] = Future.value(window);
  }

  double aspect(int index) {
    final page = _pdf?.pages[index];
    if (page == null) return _ratios[index] ?? _ratios[0] ?? 1 / math.sqrt2;
    return page.width / page.height;
  }

  Future<Uint8List> _read(int page) async {
    final start = (page - 1) ~/ 20 * 20 + 1;
    final source = _source!;
    final pending = _windows.putIfAbsent(start, () => source.pages(start));
    final Uri uri;
    try {
      final window = await pending;
      if (window.count != count || !window.pages.containsKey(page))
        throw const FormatException();
      uri = window.pages[page]!;
    } catch (_) {
      if (identical(_windows[start], pending)) _windows.remove(start);
      rethrow;
    }
    if (_closed || !RemoteFeatures.attachments) throw const FormatException();
    return source.image(uri);
  }

  Future<ui.Image> render(int index, int target) async {
    if (_closed || !RemoteFeatures.attachments) throw const FormatException();
    final pdf = _pdf;
    if (pdf == null) {
      final bytes = await _read(index + 1);
      if (_closed) throw const FormatException();
      final codec = await ui.instantiateImageCodec(
        bytes,
        targetWidth: target,
        allowUpscaling: false,
      );
      try {
        final image = (await codec.getNextFrame()).image;
        _ratios[index] = image.width / image.height;
        return image;
      } finally {
        codec.dispose();
      }
    }
    _active++;
    try {
      final page = pdf.pages[index];
      final scale = math.min(
        target / page.width,
        3600 / math.max(page.width, page.height),
      );
      final raster = await page.render(
        fullWidth: page.width * scale,
        fullHeight: page.height * scale,
      );
      if (raster == null) throw const FormatException();
      try {
        final result = Completer<ui.Image>();
        ui.decodeImageFromPixels(
          raster.pixels,
          raster.width,
          raster.height,
          ui.PixelFormat.bgra8888,
          result.complete,
        );
        return await result.future;
      } finally {
        raster.dispose();
      }
    } finally {
      if (--_active == 0 && _closed) unawaited(pdf.dispose());
    }
  }

  void close() {
    if (_closed) return;
    _closed = true;
    _windows.clear();
    if (_active == 0) unawaited(_pdf?.dispose());
  }
}

class NoticeDocumentPages extends StatefulWidget {
  const NoticeDocumentPages({
    super.key,
    required this.document,
    required this.horizontal,
    required this.vertical,
    required this.zoom,
    required this.current,
    this.insets = EdgeInsets.zero,
  });
  final NoticeDocument document;
  final ScrollController horizontal, vertical;
  final double zoom;
  final ValueNotifier<int> current;
  final EdgeInsets insets;
  @override
  State<NoticeDocumentPages> createState() => NoticeDocumentPagesState();
}

class NoticeDocumentPagesState extends State<NoticeDocumentPages> {
  double _pageWidth = 0;
  late List<double> _starts;
  static const _gap = 10.0;

  @override
  void initState() {
    super.initState();
    widget.vertical.addListener(_track);
  }

  @override
  void dispose() {
    widget.vertical.removeListener(_track);
    super.dispose();
  }

  void _track() {
    if (!mounted || !widget.vertical.hasClients || _pageWidth == 0) return;
    final y =
        widget.vertical.offset +
        (widget.vertical.position.viewportDimension - widget.insets.vertical)
                .clamp(0, double.infinity) *
            .4;
    int lo = 0, hi = widget.document.count;
    while (lo + 1 < hi) {
      final mid = (lo + hi) ~/ 2;
      if (_starts[mid] <= y) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
    widget.current.value = lo + 1;
  }

  void go(int page) {
    if (!widget.vertical.hasClients || page < 1 || page > widget.document.count)
      return;
    widget.vertical.jumpTo(
      _starts[page - 1].clamp(0.0, widget.vertical.position.maxScrollExtent),
    );
  }

  void _layout(double width) {
    _pageWidth = width;
    final offsets = <double>[0];
    for (int i = 0; i < widget.document.count; i++) {
      offsets.add(offsets.last + width / widget.document.aspect(i) + _gap);
    }
    _starts = offsets;
  }

  void _resize() {
    if (mounted) setState(() => _layout(_pageWidth));
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (ctx, box) {
      final width = math.min(box.maxWidth - 16, 1000.0) * widget.zoom;
      if (width != _pageWidth) _layout(width);
      final target =
          ((width * MediaQuery.devicePixelRatioOf(ctx) / 500).ceil() * 500)
              .clamp(1000, 3000);
      return SingleChildScrollView(
        controller: widget.horizontal,
        scrollDirection: Axis.horizontal,
        child: SizedBox(
          width: math.max(box.maxWidth, width + 16),
          child: ListView.builder(
            controller: widget.vertical,
            padding: widget.insets.copyWith(top: widget.insets.top + _gap),
            itemCount: widget.document.count,
            itemExtentBuilder: (i, _) =>
                i >= widget.document.count ? null : _starts[i + 1] - _starts[i],
            itemBuilder: (_, i) => Center(
              child: SizedBox(
                width: width,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: _gap),
                  child: _PageImage(
                    key: ValueKey(i),
                    doc: widget.document,
                    index: i,
                    target: target,
                    resized: _resize,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}

class _PageImage extends StatefulWidget {
  const _PageImage({
    super.key,
    required this.doc,
    required this.index,
    required this.target,
    required this.resized,
  });
  final NoticeDocument doc;
  final int index, target;
  final VoidCallback resized;
  @override
  State<_PageImage> createState() => _PageImageState();
}

class _PageImageState extends State<_PageImage> {
  ui.Image? image;
  bool failed = false;
  Timer? timer;
  int request = 0;
  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(_PageImage old) {
    super.didUpdateWidget(old);
    if (old.target != widget.target) {
      timer?.cancel();
      timer = Timer(const Duration(milliseconds: 130), _load);
    }
  }

  Future<void> _load() async {
    final ticket = ++request;
    if (failed) setState(() => failed = false);
    final before = widget.doc.aspect(widget.index);
    try {
      final result = await widget.doc.render(widget.index, widget.target);
      if (!mounted || ticket != request) {
        result.dispose();
        return;
      }
      if ((before - widget.doc.aspect(widget.index)).abs() > .0001)
        widget.resized();
      image?.dispose();
      setState(() => image = result);
    } catch (_) {
      if (mounted && ticket == request) setState(() => failed = true);
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    image?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: Colors.white,
    child: image != null
        ? RawImage(
            image: image,
            fit: BoxFit.contain,
            filterQuality: FilterQuality.medium,
          )
        : Center(
            child: failed
                ? EcjtuDialogAction(onPressed: _load, label: '重新加载此页')
                : Text(
                    '第 ${widget.index + 1} 页',
                    style: const TextStyle(color: Color(0xff707781)),
                  ),
          ),
  );
}

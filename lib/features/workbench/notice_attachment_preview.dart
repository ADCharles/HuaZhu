import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/cupertino.dart' show CupertinoIcons, CupertinoPageRoute;
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/remote_features.dart';
import '../../theme/ecjtu_glass.dart';
import '../../widgets/ecjtu_dialog.dart';
import '../../widgets/mobile_chrome_button.dart';
import 'notice_preview_controls.dart';
import 'notice_document_pages.dart';
import 'notice_spreadsheet.dart';
import 'notices_calendar_models.dart';

const _images = {'jpg', 'jpeg', 'png', 'gif', 'webp', 'bmp'};
const _documents = {
  'doc',
  'docx',
  'ppt',
  'pptx',
  'wps',
  'odt',
  'odp',
  'rtf',
  'xls',
  'xlsm',
  'et',
  'dps',
  'ods',
};
const _plain = {'txt', 'md', 'json', 'log'};
const _tables = {'xlsx', 'csv'};

String _typeOf(NoticeAttachment file) {
  for (final value in [file.name, file.url.pathSegments.lastOrNull ?? '']) {
    final ext = value.trim().toLowerCase().split('.').last;
    if (ext == 'pdf' ||
        _images.contains(ext) ||
        _documents.contains(ext) ||
        _plain.contains(ext) ||
        _tables.contains(ext))
      return ext;
  }
  return '';
}

bool canPreviewAttachment(NoticeAttachment file) => _typeOf(file).isNotEmpty;

String readNoticeAttachmentText((Uint8List, String) input) {
  final (bytes, ext) = input;
  if (!_plain.contains(ext) || bytes.isEmpty || bytes.length > 800000)
    throw const FormatException();
  final text = utf8.decode(bytes);
  if (text.length > 200000 ||
      text.trim().isEmpty ||
      text.contains('\x00') ||
      RegExp(
        r'^\s*(?:<!doctype\s+html|<html\b)',
        caseSensitive: false,
      ).hasMatch(text)) {
    throw const FormatException();
  }
  return text;
}

typedef _Download = ({Uint8List? bytes});
typedef _Preview = ({Uint8List? original, Object content});

Future<void> showNoticeAttachmentPreview(
  BuildContext context,
  NoticeAttachment file, {
  required Future<Uint8List> Function(Uri) load,
  required Future<void> Function(Uint8List) download,
  Future<void> Function()? downloadOriginal,
  NoticePreviewSource? source,
}) async {
  if (!canPreviewAttachment(file) || !RemoteFeatures.attachments) return;
  final mobile = EcjtuGlass.of(context).mobile;
  Widget viewer(BuildContext _) =>
      _AttachmentViewer(file: file, load: load, source: source, mobile: mobile);
  final result = mobile
      ? await Navigator.of(context, rootNavigator: true).push<_Download>(
          CupertinoPageRoute(builder: viewer, fullscreenDialog: true),
        )
      : await showDialog<_Download>(context: context, builder: viewer);
  if (result == null || !context.mounted || !RemoteFeatures.attachments) return;
  if (result.bytes != null) {
    await download(result.bytes!);
  } else if (downloadOriginal != null) {
    await downloadOriginal();
  } else {
    final data = await load(file.url);
    if (context.mounted && RemoteFeatures.attachments) await download(data);
  }
}

class _AttachmentViewer extends StatefulWidget {
  const _AttachmentViewer({
    required this.file,
    required this.load,
    required this.source,
    required this.mobile,
  });
  final bool mobile;
  final NoticeAttachment file;
  final NoticePreviewSource? source;
  final Future<Uint8List> Function(Uri) load;
  @override
  State<_AttachmentViewer> createState() => _AttachmentViewerState();
}

class _AttachmentViewerState extends State<_AttachmentViewer> {
  final horizontal = ScrollController();
  final vertical = ScrollController();
  final page = ValueNotifier(1);
  final pages = GlobalKey<NoticeDocumentPagesState>();
  final sheets = GlobalKey<NoticeSpreadsheetState>();
  final area = GlobalKey();
  final touches = <int, Offset>{};
  _Preview? preview;
  bool failed = false;
  double zoom = 1;
  double _initialSpan = 1, _initialZoom = 1;

  @override
  void initState() {
    super.initState();
    _open();
  }

  @override
  void dispose() {
    if (preview?.content case final NoticeDocument doc) doc.close();
    horizontal.dispose();
    vertical.dispose();
    page.dispose();
    super.dispose();
  }

  Future<_Preview> _read() async {
    final file = widget.file;
    final ext = _typeOf(file);
    final source = widget.source;
    Future<_Preview> paged() async {
      if (source == null || !mounted || !RemoteFeatures.attachments)
        throw const FormatException();
      return (original: null, content: await NoticeDocument.remote(source));
    }

    if (_documents.contains(ext)) return paged();
    Future<_Preview> parse(Uint8List bytes) async {
      if (!mounted ||
          !RemoteFeatures.attachments ||
          bytes.isEmpty ||
          bytes.length > 32 * 1024 * 1024)
        throw const FormatException();
      if (ext == 'pdf')
        return (original: bytes, content: await NoticeDocument.local(bytes));
      if (_tables.contains(ext)) {
        final input = (bytes, ext, widget.mobile ? _viewport : null);
        final data = ext == 'csv' && bytes.length < 65536
            ? parseSizedNoticeSheets(input)
            : await compute(parseSizedNoticeSheets, input);
        return (original: bytes, content: data);
      }
      if (_plain.contains(ext)) {
        final text = bytes.length < 65536
            ? readNoticeAttachmentText((bytes, ext))
            : await compute(readNoticeAttachmentText, (bytes, ext));
        return (original: bytes, content: text);
      }
      return (original: bytes, content: bytes);
    }

    Uint8List bytes;
    try {
      bytes = await widget.load(file.url);
    } catch (_) {
      if (source == null || !mounted || !RemoteFeatures.attachments) rethrow;
      bytes = await source.original();
    }
    try {
      return await parse(bytes);
    } catch (_) {
      if (source == null || !(ext == 'pdf' || ext == 'xlsx')) rethrow;
      final converted = await paged();
      return (original: bytes, content: converted.content);
    }
  }

  Future<void> _open() async {
    if (failed) setState(() => failed = false);
    try {
      final result = await _read();
      if (!mounted || !RemoteFeatures.attachments) {
        if (result.content case final NoticeDocument doc) doc.close();
        if (mounted) setState(() => failed = true);
        return;
      }
      setState(() {
        preview = result;
        if (result.content case final List<NoticeSheet> data) {
          zoom = _openingZoom(data.first);
        }
      });
    } catch (_) {
      if (mounted) setState(() => failed = true);
    }
  }

  double get _viewport =>
      MediaQuery.sizeOf(context).width -
      MediaQuery.paddingOf(context).horizontal -
      2 * NoticeSpreadsheetState.sideMargin;

  double _openingZoom(NoticeSheet sheet) {
    if (!widget.mobile || sheet.width == 0) return 1;
    return (_viewport / sheet.width).clamp(.74, 1.0);
  }

  void _zoom(double value, [Offset? at]) {
    final next = value.clamp(_minZoom, 4.0);
    if ((next - zoom).abs() < .001) return;
    final factor = next / zoom;
    final center =
        at ?? (area.currentContext?.size?.center(Offset.zero) ?? Offset.zero);
    void adjust(ScrollController c, double anchor) {
      if (!c.hasClients) return;
      final target = (c.offset + anchor) * factor - anchor;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !c.hasClients) return;
        c.jumpTo(target.clamp(0, c.position.maxScrollExtent).toDouble());
      });
    }

    adjust(horizontal, center.dx);
    adjust(vertical, center.dy);
    setState(() => zoom = next);
  }

  double get _span => (touches.values.first - touches.values.last).distance;
  Widget _pinch(Widget child) => Listener(
    key: area,
    onPointerSignal: (e) {
      if (e is PointerScrollEvent &&
          HardwareKeyboard.instance.isControlPressed) {
        _zoom(zoom + (e.scrollDelta.dy > 0 ? -.25 : .25), e.localPosition);
      }
    },
    onPointerDown: (e) {
      touches[e.pointer] = e.localPosition;
      if (touches.length == 2) {
        _initialSpan = math.max(1, _span);
        _initialZoom = zoom;
      }
    },
    onPointerUp: (e) => touches.remove(e.pointer),
    onPointerCancel: (e) => touches.remove(e.pointer),
    onPointerMove: (e) {
      if (!touches.containsKey(e.pointer)) return;
      touches[e.pointer] = e.localPosition;
      if (touches.length == 2)
        _zoom(
          _initialZoom * _span / _initialSpan,
          (touches.values.first + touches.values.last) / 2,
        );
    },
    child: child,
  );

  Widget _body() {
    if (failed || !RemoteFeatures.attachments) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('暂时无法预览此附件'),
            if (RemoteFeatures.attachments)
              EcjtuDialogAction(onPressed: _open, label: '重试'),
          ],
        ),
      );
    }
    final content = preview?.content;
    if (content == null) return const Center(child: Text('正在读取附件…'));
    if (content is Uint8List)
      return InteractiveViewer(
        maxScale: 8,
        child: Center(
          child: Image.memory(
            content,
            fit: BoxFit.contain,
            errorBuilder: (_, _, _) => const Text('图片暂时无法显示'),
          ),
        ),
      );
    if (content is NoticeDocument)
      return _pinch(
        NoticeDocumentPages(
          key: pages,
          document: content,
          zoom: zoom,
          horizontal: horizontal,
          vertical: vertical,
          current: page,
        ),
      );
    if (content is List<NoticeSheet>)
      return _pinch(
        NoticeSpreadsheet(
          key: sheets,
          sheets: content,
          onSheetChanged: (index) {
            if (mounted) setState(() => zoom = _openingZoom(content[index]));
          },
          horizontal: horizontal,
          vertical: vertical,
          zoom: zoom,
        ),
      );
    return _pinch(
      SingleChildScrollView(
        controller: vertical,
        padding: const EdgeInsets.all(18),
        child: SelectableText(
          content as String,
          style: TextStyle(height: 1.55, fontSize: 16 * zoom),
        ),
      ),
    );
  }

  double get _minZoom => preview?.content is List<NoticeSheet> ? .15 : .5;

  void _fit() {
    final view = sheets.currentState;
    final target = view != null && zoom > view.fitZoom + .001
        ? view.fitZoom
        : 1.0;
    _zoom(target, Offset.zero);
    if (horizontal.hasClients) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && horizontal.hasClients) horizontal.jumpTo(0);
      });
    }
  }

  Widget _controls(Object content) {
    final table = content is List<NoticeSheet>;
    final mobile = widget.mobile;
    final colors = EcjtuGlass.of(context);
    Widget group(double width, List<Widget> children) {
      final row = Row(children: children);
      return mobile
          ? MobileActionSurface(width: width, child: row)
          : Container(
              height: 42,
              width: width + 2,
              decoration: BoxDecoration(
                color: colors.panel,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Theme.of(context).dividerColor),
              ),
              child: row,
            );
    }

    Widget label(String text) => Expanded(
      child: Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            text,
            maxLines: 1,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: colors.text,
            ),
          ),
        ),
      ),
    );
    return Padding(
      padding: EdgeInsets.symmetric(vertical: mobile ? 12 : 0),
      child: Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 10,
        runSpacing: 6,
        children: [
          if (content is NoticeDocument && content.count > 1)
            ValueListenableBuilder<int>(
              valueListenable: page,
              builder: (_, value, _) => group(150, [
                PreviewAction(
                  '上一页',
                  CupertinoIcons.chevron_left,
                  value > 1 ? () => pages.currentState?.go(value - 1) : null,
                ),
                label('$value / ${content.count}'),
                PreviewAction(
                  '下一页',
                  CupertinoIcons.chevron_right,
                  value < content.count
                      ? () => pages.currentState?.go(value + 1)
                      : null,
                ),
              ]),
            ),
          if (table)
            group(44, [
              PreviewAction(
                '查找',
                CupertinoIcons.search,
                () => sheets.currentState?.toggleSearch(),
              ),
            ]),
          group(146, [
            PreviewAction(
              '缩小',
              CupertinoIcons.minus,
              zoom > _minZoom ? () => _zoom(zoom - .25) : null,
            ),
            Expanded(
              child: PreviewAction.text(
                table && zoom > _minZoom ? '切换表格缩放' : '还原缩放',
                '${(zoom * 100).round()}%',
                _fit,
              ),
            ),
            PreviewAction(
              '放大',
              CupertinoIcons.plus,
              zoom < 4 ? () => _zoom(zoom + .25) : null,
            ),
          ]),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = EcjtuGlass.of(context);
    final content = preview?.content;
    final canSave = RemoteFeatures.attachments && content != null;
    void save() =>
        Navigator.pop<_Download>(context, (bytes: preview?.original));
    final body = ColoredBox(
      color: content is NoticeDocument
          ? Theme.of(context).colorScheme.surfaceContainerHigh
          : colors.content,
      child: _body(),
    );
    final controls = content != null && content is! Uint8List
        ? _controls(content)
        : null;
    final title = Text(
      widget.file.name,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      textAlign: widget.mobile ? TextAlign.center : TextAlign.start,
      style: TextStyle(
        color: colors.text,
        fontSize: widget.mobile ? 15 : 17,
        height: 1.32,
        fontWeight: FontWeight.w600,
      ),
    );
    if (!widget.mobile) {
      return EcjtuDialog(
        title: title,
        maxWidth: 1200,
        scrollContent: false,
        content: body,
        actions: [
          if (controls != null) controls,
          if (canSave)
            EcjtuDialogAction(label: '下载', onPressed: save, selected: true),
        ],
      );
    }
    final ink = MobileChromeButton.ink(context);
    final height =
        MediaQuery.sizeOf(context).height -
        MediaQuery.viewInsetsOf(context).bottom;
    return Scaffold(
      backgroundColor: colors.content,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(16, height < 450 ? 4 : 12, 16, 12),
              child: Row(
                children: [
                  MobileChromeButton(
                    icon: Icon(
                      CupertinoIcons.xmark,
                      size: 21,
                      color: ink,
                      semanticLabel: '关闭',
                    ),
                    onTap: () => Navigator.pop(context),
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: title,
                    ),
                  ),
                  if (canSave)
                    MobileChromeButton(
                      icon: Icon(
                        CupertinoIcons.arrow_down_to_line,
                        size: 22,
                        color: ink,
                        semanticLabel: '下载',
                      ),
                      onTap: save,
                    )
                  else
                    const SizedBox.square(dimension: 44),
                ],
              ),
            ),
            Expanded(child: body),
            if (controls != null && height > 340) controls,
          ],
        ),
      ),
    );
  }
}

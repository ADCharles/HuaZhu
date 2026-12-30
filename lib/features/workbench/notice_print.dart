import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:image/image.dart' as img;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart' show Printing;

import '../../theme/source_han_fonts.dart';
import '../web/web_view_runtime.dart';
import 'notice_print_layout.dart';
import 'notice_print_fonts.dart';
import 'notices_calendar_models.dart';

pw.ImageProvider _sheetImage(Uint8List bytes) {
  final original = pw.MemoryImage(bytes);
  final w = original.width!, h = original.height!;
  if (w < 400 || h < 600 || w * h > 8000000 || bytes.first != 137) {
    return original;
  }
  final image = img.decodePng(bytes);
  if (image == null ||
      image.width != w ||
      image.height != h ||
      image.format != img.Format.uint8) {
    return original;
  }
  // Some screenshots start with a full-width, neutral grey shadow fading
  // into a white page. Leave rules, coloured stationery and text untouched.
  int? level(int y) {
    final first = image.getPixel(0, y).r.toInt();
    for (var x = 0; x < w; x++) {
      final p = image.getPixel(x, y);
      if (p.a != 255 || p.r != first || p.g != first || p.b != first) {
        return null;
      }
    }
    return first;
  }

  var start = 0;
  while (start < 6 && level(start) == 255) {
    start++;
  }
  var tone = level(start);
  if (start >= 6 || tone == null || tone < 160 || tone > 230) return original;
  var y = start + 1;
  for (; y < 16; y++) {
    final next = level(y);
    if (next == null || next < tone!) return original;
    if (next == 255) break;
    tone = next;
  }
  if (y - start < 4 ||
      y == 16 ||
      tone! < 250 ||
      !List.generate(8, (i) => level(y + i)).every((v) => v == 255)) {
    return original;
  }
  img.fillRect(
    image,
    x1: 0,
    y1: start,
    x2: w - 1,
    y2: y - 1,
    color: img.ColorRgb8(255, 255, 255),
  );
  return pw.ImageImage(image);
}

Future<Uint8List> _imagePages(List<Uint8List> sheets) async {
  final document = pw.Document();
  for (final bytes in sheets) {
    final image = _sheetImage(bytes);
    document.addPage(
      pw.Page(
        pageFormat: image.width! > image.height!
            ? PdfPageFormat.a4.landscape
            : PdfPageFormat.a4,
        margin: pw.EdgeInsets.zero,
        build: (_) => pw.Center(child: pw.Image(image, fit: pw.BoxFit.contain)),
      ),
    );
  }
  return document.save();
}

Future<List<String>> _titleWords(String title) async {
  if (!Platform.isAndroid || title.length < 16) return const [];
  try {
    return await const MethodChannel(
          'ecjtu/android_files',
        ).invokeListMethod<String>('noticeTitleWords', title) ??
        const [];
  } on MissingPluginException {
    return const [];
  } on PlatformException {
    return const [];
  }
}

Future<Uint8List> printNoticePdf(
  NoticeDetail detail,
  Future<Uint8List> Function(Uri) load,
) async {
  final nativeMargins = Platform.isIOS || Platform.isMacOS;
  final (:markup, :sheets) = await noticePrintLayout(
    detail,
    load,
    installed: await noticeFontFamilies(),
    titleWords: await _titleWords(detail.title),
    sourceHan: Platform.isWindows && bundleSourceHan,
    nativeMargins: nativeMargins,
  );
  if (sheets.isNotEmpty) return Isolate.run(() => _imagePages(sheets));
  const mm = PdfPageFormat.mm;
  final bytes = Platform.isWindows
      ? await _webViewPdf(markup)
      // The bundled mobile plugin still exposes the native web print adapter.
      // ignore: deprecated_member_use
      : await Printing.convertHtml(
          html: markup,
          format: nativeMargins
              ? const PdfPageFormat(
                  210 * mm,
                  297 * mm,
                  marginLeft: 28 * mm,
                  marginTop: 37 * mm,
                  marginRight: 26 * mm,
                  marginBottom: 35 * mm,
                )
              : const PdfPageFormat(210 * mm, 297 * mm),
        ).timeout(const Duration(seconds: 60));
  if (bytes.length < 5 ||
      ascii.decode(bytes.sublist(0, 5), allowInvalid: true) != '%PDF-') {
    throw StateError('生成 PDF 失败');
  }
  return bytes;
}

Future<Uint8List> _webViewPdf(String markup) async {
  await WebViewRuntime.ensureInitialized();
  // NavigateToString has a 2 MB limit. Keep the print document and the font
  // local and make them available only during this print job.
  final rng = Random.secure();
  final prefix =
      '/${base64Url.encode(List.generate(18, (_) => rng.nextInt(256)))}/';
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  final url = 'http://127.0.0.1:${server.port}${prefix}notice.html';
  final ready = Completer<InAppWebViewController?>();
  server.listen((request) async {
    final response = request.response;
    response.headers.set(HttpHeaders.cacheControlHeader, 'no-store');
    try {
      if (request.method != 'GET' || request.headers.host != '127.0.0.1') {
        response.statusCode = 403;
      } else if (request.uri.path == '${prefix}notice.html') {
        response.headers.contentType = ContentType(
          'text',
          'html',
          charset: 'utf-8',
        );
        response.add(utf8.encode(markup));
      } else if (bundleSourceHan &&
          request.uri.path == '${prefix}sourcehan.otf') {
        final data = await rootBundle.load(
          'assets/fonts/SourceHanSansCN-Regular.otf',
        );
        response.headers.contentType = ContentType('font', 'otf');
        response.add(Uint8List.sublistView(data));
      } else {
        response.statusCode = 404;
      }
      await response.close();
    } catch (_) {
      if (!ready.isCompleted) ready.complete(null);
    }
  });
  final view = HeadlessInAppWebView(
    webViewEnvironment: WebViewRuntime.environment,
    initialUrlRequest: URLRequest(url: WebUri(url)),
    onLoadStop: (controller, location) {
      if (!ready.isCompleted && location?.toString() == url) {
        ready.complete(controller);
      }
    },
    onReceivedError: (_, request, error) {
      if (request.isForMainFrame == true && !ready.isCompleted) {
        ready.complete(null);
      }
    },
  );
  const limit = Duration(seconds: 45);
  try {
    await view.run().timeout(limit);
    final controller = await ready.future.timeout(limit);
    if (controller == null) throw StateError('无法打开打印页面');
    final state = await controller
        .callDevToolsProtocolMethod(
          methodName: 'Runtime.evaluate',
          parameters: {
            'expression': r'''
document.fonts.ready.then(() => {
  const title = document.querySelector('h1');
  if (title && Intl.Segmenter) {
    const words = new Intl.Segmenter('zh-CN', {granularity: 'word'});
    for (const node of Array.from(title.childNodes)) {
      if (node.nodeType !== Node.TEXT_NODE) continue;
      const fragment = document.createDocumentFragment();
      for (const {segment, isWordLike} of words.segment(node.data)) {
        if (isWordLike && segment.length > 1 && segment.length <= 12) {
          const span = document.createElement('span');
          span.textContent = segment;
          fragment.append(span);
        } else {
          fragment.append(segment);
        }
      }
      node.replaceWith(fragment);
    }
  }
  return document.body != null && Array.from(document.images).every(i => i.naturalWidth > 0);
})''',
            'awaitPromise': true,
            'returnByValue': true,
          },
        )
        .timeout(limit);
    if (state?['result']?['value'] != true) throw StateError('通知图片未能完整加载');
    final result = await controller
        .callDevToolsProtocolMethod(
          methodName: 'Page.printToPDF',
          parameters: {
            'printBackground': true,
            'displayHeaderFooter': false,
            'preferCSSPageSize': true,
            'paperWidth': 210 / 25.4,
            'paperHeight': 297 / 25.4,
            'marginLeft': 0,
            'marginRight': 0,
            'marginTop': 0,
            'marginBottom': 0,
          },
        )
        .timeout(limit);
    final data = result?['data'];
    if (data is! String) throw StateError('生成 PDF 失败');
    return base64Decode(data);
  } finally {
    await server.close(force: true);
    await view.dispose();
  }
}

import 'package:flutter/services.dart';
import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'notices_calendar_models.dart';

Future<Uint8List> printNoticePdf(NoticeDetail detail) async {
  final font = pw.Font.ttf(
    await rootBundle.load('assets/fonts/NotoSansSC-Regular.ttf'),
  );
  final document = pw.Document(
    title: detail.title,
    theme: pw.ThemeData.withFont(base: font, bold: font),
  );
  final fragment = html.parseFragment(detail.content);
  final blocks = <pw.Widget>[];
  void paragraph(String text) {
    if (text.trim().isEmpty) return;
    blocks.add(
      pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: 12),
        child: pw.Text(
          text.trim(),
          style: const pw.TextStyle(fontSize: 14, lineSpacing: 5),
        ),
      ),
    );
  }

  void addBlock(dom.Node node) {
    if (node is dom.Text) {
      paragraph(node.data);
    } else if (node is dom.Element) {
      if (node.localName == 'table') {
        final rows = [
          for (final row in node.querySelectorAll('tr'))
            [for (final cell in row.children) cell.text.trim()],
        ]..removeWhere((row) => row.isEmpty);
        if (rows.isEmpty) return;
        final count = rows.fold<int>(
          0,
          (width, row) => width > row.length ? width : row.length,
        );
        blocks.add(
          pw.TableHelper.fromTextArray(
            data: [
              for (final row in rows)
                [...row, ...List.filled(count - row.length, '')],
            ],
            headerCount: node.querySelector('th') == null ? 0 : 1,
            cellPadding: const pw.EdgeInsets.all(6),
          ),
        );
        blocks.add(pw.SizedBox(height: 12));
      } else if (const {
        'div',
        'section',
        'article',
        'ul',
        'ol',
      }.contains(node.localName)) {
        node.nodes.forEach(addBlock);
      } else if (!const {
        'script',
        'style',
        'link',
        'img',
      }.contains(node.localName)) {
        paragraph(node.text);
      }
    }
  }

  fragment.nodes.forEach(addBlock);
  document.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.symmetric(horizontal: 72, vertical: 74),
      build: (_) => [
        pw.Center(
          child: pw.Text(
            detail.title,
            textAlign: pw.TextAlign.center,
            style: const pw.TextStyle(fontSize: 22),
          ),
        ),
        pw.SizedBox(height: 14),
        pw.Center(
          child: pw.Text(
            [detail.issuer, detail.time].where((s) => s.isNotEmpty).join(' · '),
          ),
        ),
        pw.SizedBox(height: 22),
        ...blocks,
      ],
    ),
  );
  return document.save();
}

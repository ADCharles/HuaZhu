import 'dart:convert';
import 'dart:typed_data';

import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html;

import 'notices_calendar_models.dart';

String _compact(String text) =>
    text.replaceAll(RegExp(r'[\s\u3000\u00a0]+'), '');
String _escape(String s) => const HtmlEscape().convert(s);

class _Block {
  _Block(this.markup, this.text, this.align);
  final String markup, text, align;
  String get key => _compact(text);
  bool get table => markup.startsWith('<table');
  bool get photo => !table && key.isEmpty && markup.contains('<img');
}

class _NoticeDocument {
  _NoticeDocument(this.detail, this.load);
  final NoticeDetail detail;
  final Future<Uint8List> Function(Uri) load;
  final blocks = <_Block>[];
  final _images = <String, int>{};
  final images = <({Uint8List bytes, String mime})>[];
  final sheets = <Uint8List>[];

  Future<String> image(dom.Element e) async {
    final raw = [
      for (final k in ['data-original', 'data-src', 'src'])
        e.attributes[k]?.trim() ?? '',
    ].firstWhere((s) => s.isNotEmpty, orElse: () => '');
    if (raw.isEmpty ||
        e.attributes['width'] == '1' && e.attributes['height'] == '1') {
      return '';
    }
    if (_images[raw] case final index?) return '<img data-index="$index">';
    final url = (detail.contentBaseUrl ?? Uri()).resolve(raw);
    final bytes = url.scheme == 'data'
        ? url.data!.contentAsBytes()
        : await load(url);
    final mime = switch (bytes) {
      [137, 80, 78, 71, ...] => 'png',
      [255, 216, ...] => 'jpeg',
      [71, 73, 70, ...] => 'gif',
      [82, 73, 70, 70, _, _, _, _, 87, 69, 66, 80, ...] => 'webp',
      [66, 77, ...] => 'bmp',
      _ => throw const FormatException('通知图片格式无法识别'),
    };
    final index = images.length;
    images.add((bytes: bytes, mime: mime));
    _images[raw] = index;
    return '<img data-index="$index">';
  }

  static const _skip = {
    'head',
    'script',
    'style',
    'noscript',
    'iframe',
    'object',
    'embed',
    'template',
    'svg',
    'form',
    'button',
    'video',
    'audio',
  };
  static const _paragraphs = {
    'p',
    'section',
    'article',
    'div',
    'center',
    'h1',
    'h2',
    'h3',
    'h4',
    'h5',
    'h6',
    'li',
    'ol',
    'ul',
    'blockquote',
    'figure',
    'figcaption',
    'pre',
    'header',
    'footer',
    'address',
  };
  static const _tags = {
    'table',
    'thead',
    'tbody',
    'tfoot',
    'tr',
    'td',
    'th',
    'caption',
    'b',
    'strong',
    'i',
    'em',
    'u',
    'sub',
    'sup',
    's',
  };
  bool hidden(dom.Element n) =>
      _skip.contains(n.localName) ||
      n.attributes.containsKey('hidden') ||
      RegExp(
        r'display\s*:\s*none',
        caseSensitive: false,
      ).hasMatch(n.attributes['style'] ?? '');

  Future<String> inline(dom.Node n) async {
    if (n is dom.Text) return _escape(n.data);
    if (n is! dom.Element || hidden(n)) return '';
    final tag = n.localName!;
    if (tag == 'img') return image(n);
    if (tag == 'br') return '<br>';
    if (tag == 'table') return table(n);
    final out = StringBuffer();
    for (final child in n.nodes) {
      out.write(await inline(child));
    }
    if (_tags.contains(tag)) {
      var attrs = '';
      if (tag == 'td' || tag == 'th') {
        if (n.querySelector('img, table') == null) {
          final digits = RegExp(
            r'^[0-9.+%％,/:—–-]+$',
          ).hasMatch(_compact(n.text));
          attrs += digits ? ' class="numeric"' : ' class="words"';
        }
        for (final k in ['rowspan', 'colspan']) {
          final count = int.tryParse(n.attributes[k] ?? '') ?? 1;
          if (count > 1 && count <= 100) attrs += ' $k="$count"';
        }
      }
      return '<$tag$attrs>$out</$tag>';
    }
    if (tag == 'a') {
      final url = Uri.tryParse(n.attributes['href'] ?? '');
      if (url != null &&
          {'https', 'http'}.contains(url.scheme) &&
          url.userInfo.isEmpty &&
          !url.hasQuery) {
        return '<a href="${_escape(url.toString())}">$out</a>';
      }
    }
    if (tag == 'p' || tag == 'div') {
      return '<div>${out.toString().trim()}</div>';
    }
    return out.toString();
  }

  Future<String> table(dom.Element node) async {
    final rows = node
        .querySelectorAll('tr')
        .where((r) => r.parent == node || r.parent?.parent == node)
        .toList();
    if (rows.isEmpty) return '';
    List<dom.Element> cells(dom.Element row) => row.children
        .where((e) => e.localName == 'td' || e.localName == 'th')
        .toList();
    int span(dom.Element cell) =>
        (int.tryParse(cell.attributes['colspan'] ?? '') ?? 1).clamp(1, 100);
    final columns = rows
        .map((r) => cells(r).fold<int>(0, (n, e) => n + span(e)))
        .reduce((a, b) => a > b ? a : b);
    final out = StringBuffer(
      '<table class="${columns >= 8 ? 'wide' : ''} ${rows.length >= 10 ? 'long' : ''}">',
    );
    final caption = node.children
        .where((e) => e.localName == 'caption')
        .firstOrNull;
    if (caption != null) out.write(await inline(caption));
    // Word emits dimensions in pt, px or percentages. Only their ratios
    // should survive when fitting a table to the printed text width.
    for (final row in rows.take(6)) {
      final values = cells(row);
      if (columns == 0 || values.length != columns) continue;
      final widths = <double>[];
      for (final cell in values) {
        final style = cell.attributes['style'] ?? '';
        final width =
            cell.attributes['width'] ??
            RegExp(
              r'(?:^|;)\s*width\s*:\s*([\d.]+)',
              caseSensitive: false,
            ).firstMatch(style)?[1];
        final w =
            double.tryParse(
              (width ?? '').replaceAll(RegExp(r'(?:px|pt|%)$'), ''),
            ) ??
            0;
        if (!w.isFinite || w <= 0) break;
        widths.add(w);
      }
      if (widths.length != columns) continue;
      final total = widths.reduce((a, b) => a + b);
      if (widths.any((w) => w / total < .045)) continue;
      out.write('<colgroup>');
      for (final w in widths) {
        out.write(
          '<col style="width:${(w * 100 / total).toStringAsFixed(3)}%">',
        );
      }
      out.write('</colgroup>');
      break;
    }
    final headers = rows
        .takeWhile(
          (row) =>
              row.parent?.localName == 'thead' ||
              (row == rows.first &&
                  (cells(row).every((e) => e.localName == 'th') ||
                      (rows.length > 2 &&
                          cells(row).length == columns &&
                          cells(row).every(
                            (e) =>
                                !e.attributes.containsKey('rowspan') &&
                                e.text.trim().isNotEmpty &&
                                e.text.trim().length <= 12,
                          ) &&
                          cells(row).any(
                            (e) =>
                                _compact(e.text) == '序号' ||
                                e.querySelector('strong,b') != null,
                          )))),
        )
        .length;
    if (headers > 0) out.write('<thead>');
    for (var i = 0; i < rows.length; i++) {
      if (i == headers) out.write(i == 0 ? '<tbody>' : '</thead><tbody>');
      out.write(await inline(rows[i]));
    }
    out.write(headers == rows.length ? '</thead></table>' : '</tbody></table>');
    return out.toString();
  }

  Future<void> parse(dom.Node root, [String align = '']) async {
    final line = StringBuffer();
    void flush() {
      final content = line.toString().trim();
      line.clear();
      if (content.isEmpty) return;
      for (final part in content.split('<br>')) {
        final piece = html.parseFragment(part);
        final text = (piece.text ?? '').trim();
        if (text.isEmpty && !part.contains('<img')) continue;
        if (!part.contains('<img')) {
          final edge = piece.querySelector('b,strong,em,i,u');
          if (edge != null &&
              edge.text.trim() == text &&
              edge.nodes.length == 1 &&
              edge.firstChild is dom.Text) {
            edge.text = text;
          }
        }
        blocks.add(_Block(piece.outerHtml.trim(), text, align));
      }
    }

    for (final n in root.nodes) {
      if (n is dom.Element) {
        if (hidden(n)) continue;
        final tag = n.localName;
        if (_paragraphs.contains(tag)) {
          flush();
          final style = n.attributes['style']?.toLowerCase() ?? '';
          final explicit =
              RegExp(r'text-align\s*:\s*(\w+)').firstMatch(style)?.group(1) ??
              n.attributes['align']?.toLowerCase() ??
              (tag == 'center' ? 'center' : align);
          final start = blocks.length;
          await parse(n, explicit);
          if (tag == 'li' && start < blocks.length) {
            final prefix = n.parent?.localName == 'ol'
                ? '${n.parent!.children.indexOf(n) + 1}. '
                : '• ';
            final first = blocks[start];
            blocks[start] = _Block(
              prefix + first.markup,
              prefix + first.text,
              first.align,
            );
          }
          continue;
        }
        if (tag == 'br') {
          flush();
          continue;
        }
        if (tag == 'table') {
          flush();
          blocks.add(_Block(await inline(n), n.text, ''));
          continue;
        }
      }
      if (n is dom.Text &&
          root is dom.DocumentFragment &&
          n.data.contains('\n')) {
        final rows = n.data.split('\n');
        for (var i = 0; i < rows.length; i++) {
          if (i > 0) flush();
          line.write(_escape(rows[i]));
        }
      } else {
        line.write(await inline(n));
      }
    }
    flush();
  }

  String paragraph(_Block b, int index) {
    if (b.table) return b.markup;
    final text = b.text;
    final cls = switch (text) {
      _ when b.photo => 'photo',
      _ when RegExp(r'^附件\s*\d*\s*[:：]').hasMatch(text) => 'attachment',
      _ when RegExp(r'^[一二三四五六七八九十百]+、').hasMatch(text) => 'level1',
      _ when RegExp(r'^[（(][一二三四五六七八九十百]+[）)]').hasMatch(text) => 'level2',
      _ when index == 0 && RegExp(r'^.{1,55}[:：]$').hasMatch(text) =>
        'recipient',
      _ when b.align == 'center' => 'center',
      _ when b.align == 'right' => 'right',
      _ => '',
    };
    var body = b.markup.replaceFirst(RegExp(r'^(\s|&nbsp;|　)+'), '');
    // Justification can distribute the unused width of an unbreakable URL
    // across a short run-in heading, including its list number.
    if (cls.isEmpty && !body.contains('<img')) {
      final lead = RegExp(
        r'^(?:\d+[.．、]\s*)?[\u3400-\u9fff][\u3400-\u9fff\d（）]{0,9}[：:]',
      ).firstMatch(text);
      if (lead != null) {
        final fragment = html.parseFragment(body);
        var remaining = lead.end;
        final label = dom.Element.tag('span')..className = 'lead';
        for (final node in fragment.nodes.toList()) {
          final value = node.text ?? '';
          if (value.length <= remaining) {
            label.append(node);
            remaining -= value.length;
          } else if (node is dom.Text) {
            label.append(dom.Text(value.substring(0, remaining)));
            node.data = value.substring(remaining);
            remaining = 0;
          } else {
            break;
          }
          if (remaining == 0) break;
        }
        if (remaining == 0) body = label.outerHtml + fragment.outerHtml;
      }
    }
    return '<p class="$cls">$body</p>';
  }

  static final _unitEnd = RegExp(
    r'(处|部|院|系|室|局|所|办|会|组|校|馆|团|中心|公司|大学|工作站|基地)(?:[（(][^（）()]+[）)])?$',
  );

  List<String> _signers(String text) {
    final parts = <String>[];
    var start = 0;
    for (final gap in RegExp(r'[\s\u00a0\u3000、，,；;]+').allMatches(text)) {
      final left = text.substring(start, gap.start);
      if (left.length >= 2 && _unitEnd.hasMatch(left)) {
        parts.add(left);
        start = gap.end;
      }
    }
    final last = text.substring(start);
    if (last.length < 2 || !_unitEnd.hasMatch(last)) return [text];
    return [...parts, last];
  }

  String signature() {
    if (blocks.isEmpty) return '';
    final units = <String>[];
    var date = '';
    final last = blocks.last;
    if (!last.table &&
        RegExp(
          r'^(?:19|20)\d\d[年./-]\d{1,2}[月./-]\d{1,2}日?$',
        ).hasMatch(last.key)) {
      date = blocks.removeLast().key;
    }
    while (blocks.isNotEmpty) {
      final b = blocks.last;
      if (b.key.isEmpty ||
          b.table ||
          b.markup.contains('<img') ||
          b.key.length > 46 ||
          RegExp(r'[。：:！？!?]').hasMatch(b.key)) {
        break;
      }
      final signers = _signers(b.text);
      if (signers.length == 1 && RegExp(r'[，；,;]').hasMatch(b.text)) break;
      final match =
          b.key == _compact(detail.issuer) || _unitEnd.hasMatch(b.key);
      if (date.isEmpty &&
          b.key != _compact(detail.issuer) &&
          !['center', 'right'].contains(b.align) &&
          b.key.length > 16) {
        break;
      }
      if (!match &&
          !(units.isEmpty &&
              date.isNotEmpty &&
              ['center', 'right'].contains(b.align) &&
              b.key.length <= 24)) {
        break;
      }
      blocks.removeLast();
      units.insertAll(0, signers);
    }
    if (units.isEmpty && date.isEmpty) return '';
    final lastUnit = units.isEmpty ? '' : units.removeLast();
    final kind = units.isNotEmpty
        ? 'joint'
        : lastUnit.isNotEmpty
        ? 'single'
        : 'date-only';
    return '<section class="signature $kind">'
        '${units.map((u) => "<div>${_escape(u)}</div>").join()}'
        '<div>${_escape(lastUnit)}'
        '${date.isEmpty ? "" : '<div class="date">${_escape(date)}</div>'}'
        '</div></section>';
  }

  String _title(String title, List<String> words) {
    // Keep bracketed spans, numbers, and coordinated phrases together when
    // the browser balances the lines of a long title.
    final protected = RegExp(
      r'《[^《》]{1,15}》|（[^（）]{1,14}）|(?:\d{4}年)?\d{1,2}月\d{1,2}日(?:[-—至](?:\d{4}年)?(?:\d{1,2}月)?\d{1,2}日)?|[0-9]+(?:[-—.][0-9]+)*(?:学年|学期|年度|年|月|日)?|第[一二三四五六七八九十百\d]+(?:学期|学年|周|届|次|批)|(?:共青团|本科生|研究生|博士生|硕士生|的通知|的公告|的决定|的通报|的意见|的公示|关于)',
    );
    // Keep the first item of a coordination intact at a phrase boundary.
    final item = RegExp(r'^[\u3400-\u9fff]{1,7}、');
    final phrases =
        words.where((w) => w.length > 1 && w.length <= 12).toSet().toList()
          ..sort((a, b) => b.length.compareTo(a.length));
    final terms = phrases.isEmpty
        ? null
        : RegExp(phrases.map(RegExp.escape).join('|'));
    String plain(String text) => terms == null
        ? _escape(text)
        : text.splitMapJoin(
            terms,
            onMatch: (m) => '<span>${_escape(m[0]!)}</span>',
            onNonMatch: _escape,
          );
    final content = title.splitMapJoin(
      protected,
      onMatch: (m) =>
          m[0]!.length > 24 ? _escape(m[0]!) : '<span>${_escape(m[0]!)}</span>',
      onNonMatch: (part) {
        final first = item.firstMatch(part);
        if (first == null) return plain(part);
        return '<span>${_escape(first[0]!)}</span>${plain(part.substring(first.end))}';
      },
    );
    // A row of 20 full-width glyphs at 22 pt leaves only 2.2 pt
    // for the browser's automatic spaces around Latin runs.
    final halfCells = title.runes.fold<int>(0, (n, r) => n + (r < 128 ? 1 : 2));
    final compact = halfCells == 40 && RegExp(r'[A-Za-z0-9]').hasMatch(title);
    return compact ? '<h1 class="compact">$content</h1>' : '<h1>$content</h1>';
  }

  Future<String> build(List<String> titleWords) async {
    await parse(html.parseFragment(detail.content));
    if (blocks.length > 1 &&
        !blocks.first.table &&
        !blocks[1].table &&
        !blocks.take(2).any((b) => b.markup.contains('<img')) &&
        blocks[0].key + blocks[1].key == _compact(detail.title)) {
      blocks.removeRange(0, 2);
    }
    if (blocks.isNotEmpty &&
        !blocks.first.table &&
        !blocks.first.markup.contains('<img') &&
        blocks.first.key == _compact(detail.title)) {
      blocks.removeAt(0);
    }
    final photo = RegExp(r'<img data-index="(\d+)">');
    if (blocks.isNotEmpty && blocks.every((b) => b.photo)) {
      for (final block in blocks) {
        for (final match in photo.allMatches(block.markup)) {
          sheets.add(images[int.parse(match[1]!)].bytes);
        }
      }
      if (sheets.isNotEmpty) return '';
    }
    final tail = signature();
    final out = StringBuffer(_title(detail.title.trim(), titleWords));
    for (var i = 0; i < blocks.length; i++) {
      final block = blocks[i];
      final next = i + 1 < blocks.length ? blocks[i + 1] : null;
      if (next != null &&
          next.table &&
          !block.table &&
          !block.photo &&
          block.key.length <= 28 &&
          block.align == 'center') {
        out.write('<div class="table-title">${paragraph(block, i)}</div>');
      } else {
        out.write(paragraph(block, i));
      }
    }
    final listed = blocks.where(
      (b) => !b.table && RegExp(r'^附件\d*[:：]').hasMatch(b.key),
    );
    if (listed.isEmpty) {
      final names = detail.attachments
          .map(
            (a) =>
                a.name.trim().replaceFirst(RegExp(r'^附件\s*\d*\s*[:：]\s*'), ''),
          )
          .where(
            (n) =>
                n.isNotEmpty && !blocks.any((b) => b.key.contains(_compact(n))),
          )
          .toSet()
          .toList();
      for (var i = 0; i < names.length; i++) {
        final number = names.length > 1 ? '${i + 1}. ' : '';
        out.write(
          '<p class="attachment listed">'
          '<span>${i == 0 ? '附件：' : ''}</span>'
          '<span>$number</span><span>${_escape(names[i])}</span></p>',
        );
      }
    }
    out.write(tail);
    return out.toString().replaceAllMapped(photo, (match) {
      final image = images[int.parse(match[1]!)];
      return '<img src="data:image/${image.mime};base64,${base64Encode(image.bytes)}">';
    });
  }
}

Future<({String markup, List<Uint8List> sheets})> noticePrintLayout(
  NoticeDetail detail,
  Future<Uint8List> Function(Uri) load, {
  bool sourceHan = false,
  bool nativeMargins = false,
  List<String> installed = const [],
  List<String> titleWords = const [],
}) async {
  final document = _NoticeDocument(detail, load);
  final body = await document.build(titleWords);
  if (document.sheets.isNotEmpty) return (markup: '', sheets: document.sheets);
  final fallback = sourceHan ? '"Notice Han",sans-serif' : 'sans-serif';
  String variants(String pattern) {
    final match = RegExp(pattern, caseSensitive: false);
    final names = installed
        .where(
          (name) =>
              RegExp(r'^[a-zA-Z0-9\u3400-\u9fff _().（）-]+$').hasMatch(name) &&
              match.hasMatch(name.replaceAll(RegExp(r'[\s_.-]'), '')),
        )
        .toList();
    int rank(String s) => s.contains('2312')
        ? 0
        : s.contains('2313')
        ? 1
        : s.toUpperCase().contains('GBK')
        ? 2
        : s.contains('繁')
        ? 4
        : 3;
    names.sort((a, b) => rank(a).compareTo(rank(b)));
    return names.map((v) => '"$v",').join();
  }

  final titleExtra = variants('小[标標]宋|xiaobiaosong');
  final songGb = variants(r'(仿宋|fangsong)(体|體)?(gb)?231[23]');
  final songExtra = variants('仿宋|fangsong');
  final kaiExtra = variants('楷[体體]|kaiti');
  const title =
      '"方正小标宋简体","方正小标宋_GBK","方正小标宋GBK","方正小标宋","方正小标宋繁体","方正公文小标宋","FZXiaoBiaoSong-B05","FZXiaoBiaoSong-B05S","FZXiaoBiaoSong-B05T","FZXiaoBiaoSong-B05_GBK","FZXiaoBiaoSong-GBK","FZXBSK--GBK1-0","FZXBSJW--GB1-0","FZDocXiaoBiaoSong","FZDXBS--GBK1-0"';
  const song =
      '"仿宋_GB2312","FangSong_GB2312","仿宋_GB2313","FangSong_GB2313","仿宋","FangSong","方正仿宋_GBK","FZFangSong-Z02","FZFSK--GBK1-0","华文仿宋","STFangsong"';
  final markup =
      '''<!doctype html><html lang="zh-CN"><head>
<meta charset="utf-8"><meta http-equiv="Content-Security-Policy" content="default-src 'none';style-src 'unsafe-inline';font-src 'self';img-src data:">
<title>${_escape(detail.title)}</title><style>
${sourceHan ? '@font-face{font-family:"Notice Han";src:url("sourcehan.otf") format("opentype");}' : ''}
@font-face{font-family:"Notice Latin";src:local("Times New Roman"),local("TimesNewRomanPSMT");unicode-range:U+0020-007E,U+00C0-024F,U+1E00-1EFF}
@page{size:A4 portrait;margin:${nativeMargins ? '0' : '37mm 26mm 35mm 28mm'}}
@page:right{@bottom-right{content:"— " counter(page) " —";font:14pt SimSun,"宋体",$fallback;vertical-align:top;padding:7mm 14pt 0 0}}
@page:left{@bottom-left{content:"— " counter(page) " —";font:14pt SimSun,"宋体",$fallback;vertical-align:top;padding:7mm 0 0 14pt}}
*{box-sizing:border-box}
html,body{margin:0;padding:0;color:#000;background:white;-webkit-text-size-adjust:100%}
body{--cell:calc(156mm / 28);--line:28.95pt;font:16pt/var(--line) "Notice Latin",$songGb$song,$songExtra$fallback;letter-spacing:calc(var(--cell) - 16pt - .02px);text-autospace:normal;line-break:strict;overflow-wrap:anywhere;orphans:2;widows:2}
h1{margin:0 0 var(--line);font:normal 22pt/var(--line) $title,$titleExtra$fallback;text-align:center;letter-spacing:normal;text-autospace:normal;text-wrap:balance;break-after:avoid;break-inside:avoid}
h1.compact{letter-spacing:-.01em}
h1 span{white-space:nowrap}
.lead{display:inline-block;text-indent:0;text-align:left;max-width:100%}
p{margin:0;text-align:justify;text-indent:calc(2 * var(--cell));white-space:pre-wrap}
.recipient,.photo,.center,.right{ text-indent:0 }
.level1{font-family:"Notice Latin","黑体","SimHei",$fallback}
.level2{font-family:"Notice Latin","楷体_GB2312","KaiTi_GB2312","楷体",KaiTi,$kaiExtra$fallback}
.level1,.level2,.recipient{break-after:avoid}
.attachment{padding-left:calc(5 * var(--cell));text-indent:calc(-3 * var(--cell))}
:not(.attachment)+.attachment{margin-top:var(--line);break-before:avoid}
.center,.photo{text-align:center}.right{text-align:right}
.listed{display:grid;grid-template-columns:calc(3 * var(--cell)) auto minmax(0,1fr);padding-left:calc(2 * var(--cell));text-indent:0;break-inside:avoid}
.listed>span:nth-child(-n+2){white-space:pre;text-align:left}
/* Give each stamp its own footprint, even for short department names.
   Keep the clearance with each signer when a joint signature wraps. */
.signature{break-before:avoid;break-inside:avoid;display:flex;flex-wrap:wrap;justify-content:flex-end;align-items:flex-start;padding-right:calc(3 * var(--cell))}
.signature.joint{padding-right:0;justify-content:space-around;column-gap:calc(2 * var(--cell))}
.signature>div{flex:none;min-width:42mm;max-width:100%;padding-top:calc(3 * var(--line));min-height:calc(5 * var(--line));text-align:center;white-space:normal;break-inside:avoid}
.signature.date-only>div{min-height:0;padding-top:var(--line)}
.date{white-space:nowrap}
a{color:inherit}img{max-width:100%;max-height:215mm;object-fit:contain;vertical-align:middle;break-inside:avoid}
.photo{line-height:0;break-inside:avoid;margin:2mm 0}
table{border-collapse:collapse;table-layout:fixed;width:100%;font-size:14pt;line-height:1.5;letter-spacing:normal}
table{--pad:3pt;text-autospace:normal}
td,th{--shift:0pt;border:.5pt solid;padding:calc(var(--pad) + var(--shift)) 3pt calc(var(--pad) - var(--shift));overflow-wrap:anywhere;text-align:center;vertical-align:middle}
td.words,th.words{--shift:.04em}
td.numeric,th.numeric{--shift:.02em}
td div,th div{margin:0;text-indent:0}
thead{display:table-header-group;break-inside:avoid}thead tr{break-after:avoid}caption{font-weight:bold;text-align:center;break-after:avoid}
table.long{--pad:1pt;line-height:1.4}
table.wide{font-size:12pt;--pad:2pt}
tr{break-inside:avoid}td img,th img{height:auto}
.table-title{break-after:avoid}
table+p,p+table,table+table{margin-top:6pt}
</style></head><body>$body</body></html>''';
  return (markup: markup, sheets: <Uint8List>[]);
}

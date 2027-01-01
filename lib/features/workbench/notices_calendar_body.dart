import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:huazhu/widgets/ecjtu_scrollbar.dart';
import 'smart_work_widgets.dart';
import 'package:flutter_widget_from_html_core/flutter_widget_from_html_core.dart';
import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;
import '../../theme/ecjtu_theme.dart';
import '../../widgets/ecjtu_text_context_menu.dart';
import '../../widgets/ecjtu_image_gallery.dart';

typedef NoticeBodyAssetLoader = Future<Uint8List> Function(Uri url);

Uri? noticeWebLink(String href, {Uri? base}) {
  final value = href.trim();
  if (value.isEmpty || value.startsWith('#')) return null;
  final ref = Uri.tryParse(value);
  if (ref == null) return null;
  final url = base?.resolveUri(ref) ?? ref;
  if (!const {'https', 'http'}.contains(url.scheme) ||
      url.host.isEmpty || url.userInfo.isNotEmpty) return null;
  return url;
}

class NoticeBody extends StatefulWidget {
  const NoticeBody({
    super.key,
    required this.content,
    required this.baseUrl,
    required this.loadAsset,
    this.onTapUrl,
  });
  final String content;
  final Uri? baseUrl;
  final NoticeBodyAssetLoader loadAsset;
  final Future<bool> Function(String)? onTapUrl;

  @override
  State<NoticeBody> createState() => _NoticeBodyState();
}

class _NoticeBodyState extends State<NoticeBody> {
  String get content => widget.content;
  Uri? get baseUrl => widget.baseUrl;
  NoticeBodyAssetLoader get loadAsset => widget.loadAsset;
  Future<bool> Function(String)? get onTapUrl => widget.onTapUrl;
  (String, bool, TargetPlatform, Color, Color, Color)? _cacheKey;
  dom.DocumentFragment? _fragment;
  final _images = <_NoticeImageState>{};
  String _html = '';
  Object? _bodyKey;
  Widget? _body;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final compact = constraints.maxWidth < 760;
      final theme = Theme.of(context);
      final platform = theme.platform;
      final cacheKey = (
        content,
        compact,
        platform,
        EcjtuColors.textFor(context),
        EcjtuColors.surfaceFor(context),
        EcjtuColors.borderFor(context),
      );
      if (_cacheKey != cacheKey) {
        final parsed = _styledFragment();
        _adaptDiagonalHeaders(parsed);
        _adaptRightAlignedFooters(parsed);
        _normalize(parsed, _NoticeFonts(platform));
        _adaptStyles(parsed, context, compact: compact);
        _fragment = parsed;
        _html = parsed.outerHtml;
        _cacheKey = cacheKey;
      }
      final size = EcjtuMetrics.fontSmallFor(MediaQuery.sizeOf(context));
      final bodyKey = (
        cacheKey,
        baseUrl,
        onTapUrl,
        theme.textTheme.bodyMedium,
        size,
      );
      if (_bodyKey == bodyKey && _body != null) return _body!;
      _bodyKey = bodyKey;
      final fragment = _fragment!;
      Widget? imageBuilder(dom.Element element) => _buildImage(
        element,
        onOpen: (bytes, tag) => _openImages(context, fragment, element, bytes, tag),
      );
      final html = _html;
      if (html.trim().isEmpty) return _body = const Text('暂无正文');
      final windows = platform == TargetPlatform.windows;
      final textStyle = theme.textTheme.bodyMedium!.copyWith(
        fontFamily: windows ? 'Times New Roman' : null,
        fontFamilyFallback: windows ? const ['SimSun'] : null,
        color: EcjtuColors.textFor(context),
        fontSize: compact ? (size * .85).clamp(14.0, 22.0) : size,
        height: 1.75,
      );
      return _body = SelectionArea(
        contextMenuBuilder: buildEcjtuPlatformSelectionContextMenu,
        child: HtmlWidget(
          html,
          // Reuse the built document across input/viewport updates. Large HTML
          // keeps the package's isolate parser rather than blocking the UI.
          enableCaching: true,
          onLoadingBuilder: (_, _, _) =>
              const SmartWorkLoading(message: '正在读取通知详情'),
          baseUrl: baseUrl,
          textStyle: textStyle,
          customWidgetBuilder: (element) {
            if (element.localName == 'table') {
              return _NoticeTable(
                onTapUrl: onTapUrl,
                html: element.outerHtml,
                imageBuilder: imageBuilder,
                baseUrl: baseUrl,
                textStyle: textStyle.copyWith(height: 1.5),
              );
            }
            return imageBuilder(element);
          },
          onTapUrl: onTapUrl ?? (_) => true,
        ),
      );
    },
  );

  void _adaptRightAlignedFooters(dom.DocumentFragment fragment) {
    final blocks = fragment.querySelectorAll('p,div,section').where((element) {
      for (
        var parent = element.parent;
        parent != null;
        parent = parent.parent
      ) {
        if (const {
          'table',
          'td',
          'th',
          'pre',
          'code',
          'li',
        }.contains(parent.localName))
          return false;
      }
      if (element.children.isNotEmpty &&
          element.querySelector('p,div,section,table,img,pre,code') != null) {
        return false;
      }
      return element.text.trim().isNotEmpty;
    }).toList();
    for (var index = 0; index < blocks.length; index++) {
      final element = blocks[index];
      final style = element.attributes['style'] ?? '';
      final explicit = RegExp(
        r'text-align\s*:\s*(right|end)\b',
        caseSensitive: false,
      ).hasMatch(style);
      if (!explicit && index < blocks.length - 4) continue;
      final text = element.text;
      final plain = text.replaceAll(RegExp(r'[\s\u00a0\u3000]+'), '');
      final padded = RegExp(
        r'^(?:[ \t\u00a0]{4,}|[\u3000]{2,})',
      ).hasMatch(text);
      final shifted =
          !explicit &&
          !padded &&
          RegExp(
                r'(?:text-indent|padding-left|margin-left)\s*:\s*([\d.]+)(px|pt|em|rem)',
              )
              .allMatches(
                [
                  style,
                  ...element
                      .querySelectorAll('[style]')
                      .map((child) => child.attributes['style']!),
                ].join(';'),
              )
              .any((match) {
                final amount = double.tryParse(match[1]!) ?? 0;
                return amount >=
                    (match[2] == 'px' || match[2] == 'pt' ? 80 : 4);
              });
      final date = RegExp(
        r'^20\d{2}\s*年\s*\d{1,2}\s*月\s*\d{1,2}\s*日$',
      ).hasMatch(plain);
      final organization =
          plain.length <= 32 &&
          !RegExp(r'[，。；：:！？,.!?]').hasMatch(plain) &&
          RegExp(r'(中心|办公室|委员会|学院|大学|教务处|研究院|集团)$').hasMatch(plain);
      if (!explicit && !((padded || shifted) && (date || organization))) {
        continue;
      }
      final texts = <dom.Text>[];
      void collect(dom.Node node) {
        for (final child in node.nodes) {
          if (child is dom.Text)
            texts.add(child);
          else
            collect(child);
        }
      }

      collect(element);
      for (final node in texts) {
        node.data = node.data.replaceFirst(RegExp(r'^[\s\u00a0\u3000]+'), '');
        if (node.data.isNotEmpty) break;
      }
      for (final node in texts.reversed) {
        node.data = node.data.replaceFirst(RegExp(r'[\s\u00a0\u3000]+$'), '');
        if (node.data.isNotEmpty) break;
      }
      if (date) {
        for (final node in texts) {
          node.data = node.data.replaceAll(RegExp(r'[\s\u00a0\u3000]+'), '');
        }
        for (final br in element.querySelectorAll('br')) {
          br.remove();
        }
      }
      element.attributes['style'] =
          '$style;text-align:right;width:100%;text-indent:0;margin-left:0;margin-right:0;padding-left:0;padding-right:0';
      for (final child in element.querySelectorAll('*')) {
        final inherited = child.attributes['style'] ?? '';
        child.attributes['style'] =
            '$inherited;text-indent:0;margin-left:0;margin-right:0;padding-left:0;padding-right:0';
      }
    }
  }

  void _adaptStyles(
    dom.DocumentFragment fragment,
    BuildContext context, {
    required bool compact,
  }) {
    String css(Color color) =>
        '#${(color.toARGB32() & 0xffffff).toRadixString(16).padLeft(6, '0')}';
    bool neutral(String raw) {
      var value = raw.toLowerCase().replaceAll('!important', '').trim();
      if (const {
        'black',
        'white',
        'gray',
        'grey',
        'silver',
        'windowtext',
        'window',
        '#101a2c',
        '#111c2e',
      }.contains(value))
        return true;
      int? r, g, b;
      if (value.startsWith('#')) {
        value = value.substring(1);
        if (value.length == 3)
          value = value.split('').map((v) => '$v$v').join();
        if (value.length != 6) return false;
        r = int.tryParse(value.substring(0, 2), radix: 16);
        g = int.tryParse(value.substring(2, 4), radix: 16);
        b = int.tryParse(value.substring(4, 6), radix: 16);
      } else {
        final m = RegExp(
          r'^rgba?\(\s*(\d+)\s*,\s*(\d+)\s*,\s*(\d+)',
        ).firstMatch(value);
        if (m != null) {
          r = int.parse(m[1]!);
          g = int.parse(m[2]!);
          b = int.parse(m[3]!);
        }
      }
      if (r == null || g == null || b == null) return false;
      final channels = [r, g, b]..sort();
      return channels.last - channels.first <= 18;
    }

    final textColor = css(EcjtuColors.textFor(context));
    final borderColor = css(EcjtuColors.borderFor(context));
    final colors = RegExp(
      r'(^|;)\s*(color|background(?:-color)?|border(?:-(?:top|right|bottom|left))?-color)\s*:\s*([^;]+)',
      caseSensitive: false,
    );
    final dimensions = RegExp(
      r'(font-size|line-height|width|min-width|padding(?:-left|-right)?)\s*:\s*([\d.]+)\s*(px|pt)',
      caseSensitive: false,
    );
    for (final element in fragment.querySelectorAll('*')) {
      final color = element.attributes['color'];
      if (color != null && neutral(color)) {
        element.attributes['color'] = textColor;
      }
      if (compact && const {'td', 'th', 'col'}.contains(element.localName)) {
        final width = double.tryParse(element.attributes['width'] ?? '');
        if (width != null) element.attributes['width'] = '${width * .85}';
      }
      var style = element.attributes['style'];
      if (style == null) continue;
      style = style.replaceAllMapped(colors, (m) {
        if (!neutral(m[3]!)) return m[0]!;
        final property = m[2]!.toLowerCase();
        final value = property.startsWith('background')
            ? 'transparent'
            : property == 'color'
            ? textColor
            : borderColor;
        return '${m[1]}${m[2]}:$value';
      });
      if (compact) {
        style = style.replaceAllMapped(dimensions, (match) {
          final pixels =
              double.parse(match[2]!) *
              (match[3]!.toLowerCase() == 'pt' ? 4 / 3 : 1);
          final property = match[1]!.toLowerCase();
          final scaled = property == 'font-size'
              ? (pixels * .85).clamp(14.0, 22.0)
              : pixels * .85;
          return '$property:${scaled}px';
        });
      }
      element.attributes['style'] = style;
    }
  }

  Widget? _buildImage(
    dom.Element element, {
    required Future<void> Function(Uint8List, Object) onOpen,
  }) {
    if (element.localName != 'img') return null;
    final raw =
        element.attributes['src'] ??
        element.attributes['data-src'] ??
        element.attributes['data-original'] ??
        '';
    if (raw.startsWith('data:image/')) {
      try {
        return _NoticeImage(
          images: _images,
          source: raw,
          bytes: UriData.parse(raw).contentAsBytes(),
          loadAsset: loadAsset,
          onOpen: onOpen,
        );
      } catch (_) {
        return const SizedBox.shrink();
      }
    }
    final uri = Uri.tryParse(raw);
    final resolved = uri == null
        ? null
        : uri.hasScheme
        ? uri
        : baseUrl?.resolveUri(uri);
    if (resolved == null ||
        !{'http', 'https'}.contains(resolved.scheme) ||
        resolved.userInfo.isNotEmpty)
      return const SizedBox.shrink();
    return _NoticeImage(
      images: _images,
      source: raw,
      url: resolved,
      loadAsset: loadAsset,
      onOpen: onOpen,
    );
  }

  Future<void> _openImages(
    BuildContext context,
    dom.DocumentFragment fragment,
    dom.Element selected,
    Uint8List bytes,
    Object tag,
  ) async {
    String source(dom.Element element) =>
        element.attributes['src'] ??
        element.attributes['data-src'] ??
        element.attributes['data-original'] ??
        '';
    final selectedSource = source(selected);
    final images = <GalleryImage>[];
    final visible = {
      for (final image in _images)
        if (image.visible) image.widget.source: image.tag,
    };
    var initialIndex = 0;
    final seen = <String>{};
    for (final element in fragment.querySelectorAll('img')) {
      final raw = source(element);
      if (raw.isEmpty || !seen.add(raw)) continue;
      if (raw == selectedSource) {
        initialIndex = images.length;
        images.add(GalleryImage(bytes: bytes, heroTag: tag));
      } else if (raw.startsWith('data:image/')) {
        images.add(
          GalleryImage(
            heroTag: visible[raw],
            loadBytes: () async => UriData.parse(raw).contentAsBytes(),
          ),
        );
      } else {
        final uri = Uri.tryParse(raw);
        final url = uri == null
            ? null
            : uri.hasScheme
            ? uri
            : baseUrl?.resolveUri(uri);
        if (url == null ||
            !{'http', 'https'}.contains(url.scheme) ||
            url.userInfo.isNotEmpty)
          continue;
        images.add(
          GalleryImage(heroTag: visible[raw], loadBytes: () => loadAsset(url)),
        );
      }
    }
    if (!context.mounted) return;
    await openImageGallery(
      context,
      images,
      initialIndex: initialIndex,
      onPageChanged: (index) {
        for (final image in _images) {
          if (image.tag == tag || visible[image.widget.source] == image.tag) {
            image.setPreviewed(
              index == null ? null : images[index].heroTag == image.tag,
            );
          }
        }
      },
    );
  }

  dom.DocumentFragment _styledFragment() {
    // parseFragment drops html/body before selectors and inherited fonts apply.
    if (!_NoticeFonts.documentStyle.hasMatch(content) ||
        !_NoticeFonts.hasFonts.hasMatch(content)) {
      final fragment = html_parser.parseFragment(content);
      _applyAuthorStyles(fragment);
      return fragment;
    }
    final document = html_parser.parse(content);
    final root = document.documentElement!;
    final body = document.body;
    final fragment = dom.DocumentFragment()..nodes.add(root);
    _applyAuthorStyles(fragment);
    if (body == null) return fragment;
    fragment.nodes
      ..clear()
      ..addAll(body.nodes);
    for (final element in [body, root]) {
      final fonts = (element.attributes['style'] ?? '')
          .split(';')
          .where(_NoticeFonts.fontDeclaration.hasMatch)
          .join(';');
      if (fonts.isEmpty) continue;
      final wrapper = dom.Element.tag('div')
        ..attributes['style'] = fonts
        ..nodes.addAll(fragment.nodes);
      fragment.nodes.add(wrapper);
    }
    return fragment;
  }

  void _applyAuthorStyles(dom.DocumentFragment fragment) {
    final rules =
        <
          ({String selector, String declarations, int specificity, int order})
        >[];
    var order = 0;
    for (final sheet in fragment.querySelectorAll('style')) {
      final css = sheet.text.replaceAll(RegExp(r'/\*[\s\S]*?\*/|<!--|-->'), '');
      for (final rule in RegExp(r'([^{}]+)\{([^{}]*)\}').allMatches(css)) {
        for (final selector in rule.group(1)!.split(',')) {
          final value = selector.trim().replaceFirst(
            RegExp(r'^:root\b'),
            'html',
          );
          if (value.isEmpty || value.startsWith('@')) continue;
          rules.add((
            selector: value,
            declarations: rule.group(2)!,
            specificity:
                RegExp(r'#[\w-]+').allMatches(value).length * 100 +
                RegExp(
                      r'\.[\w-]+|\[[^\]]+\]|:[\w-]+',
                    ).allMatches(value).length *
                    10 +
                RegExp(r'(^|\s|[>+~])\w+').allMatches(value).length,
            order: order++,
          ));
        }
      }
    }
    rules.sort(
      (a, b) => a.specificity == b.specificity
          ? a.order.compareTo(b.order)
          : a.specificity.compareTo(b.specificity),
    );
    final authored = <dom.Element, List<String>>{};
    for (final rule in rules) {
      try {
        for (final element in fragment.querySelectorAll(rule.selector)) {
          authored.putIfAbsent(element, () => []).add(rule.declarations);
        }
      } on FormatException {
        continue;
      }
    }
    for (final entry in authored.entries) {
      entry.key.attributes['style'] = [
        ...entry.value,
        entry.key.attributes['style'] ?? '',
      ].join(';');
    }
  }

  // Word exports a diagonal header as a floating line with a bitmap fallback.
  // Keep the cell in the HTML table so spans and the final row height still apply.
  void _adaptDiagonalHeaders(dom.DocumentFragment fragment) {
    for (final table in fragment.querySelectorAll('table')) {
      final row = table.querySelector('tr');
      final cell = row?.children.firstOrNull;
      if (row == null || cell == null ||
          !const {'td', 'th'}.contains(cell.localName) ||
          cell.querySelector('table,a') != null) continue;
      final officeLine = RegExp(
        r'<(?:v:)?line\b|mso-diagonal-down|mso-border-diagonal-down',
        caseSensitive: false,
      ).hasMatch(cell.outerHtml);
      final image = cell.querySelectorAll('img').singleOrNull;
      if (!officeLine && image == null) continue;
      final right = RegExp(r'''(?:text-align\s*:|align\s*=\s*["']?)\s*right''', caseSensitive: false)
          .hasMatch(cell.innerHtml);
      final floating = image != null && RegExp(
        r'position\s*:\s*absolute|float\s*:|v:shapes|_x0000_[is]\d+',
        caseSensitive: false,
      ).hasMatch(image.outerHtml);
      if (!officeLine && !floating) {
        final w = double.tryParse(image?.attributes['width'] ?? '');
        final h = double.tryParse(image?.attributes['height'] ?? '');
        if (!right || w == null || h == null || w <= h) continue;
      }
      // Word often puts the drawing in its own, differently styled run.
      // Preserve the inline tree and the paragraphs carrying inherited styles.
      final blocks = cell.querySelectorAll('p,div').where((p) =>
          p.text.trim().isNotEmpty && p.querySelector('p,div') == null).toList();
      if (blocks.length < 2) {
        final container = blocks.singleOrNull ?? cell;
        final br = container.querySelectorAll('br').singleOrNull;
        if (br == null) continue;
        final lines = [dom.Element.tag('div'), dom.Element.tag('div')];
        var index = 0;
        void split(dom.Node node, List<dom.Element> parents) {
          if (node == br) {
            index = 1;
          } else if (node is dom.Element && node.contains(br)) {
            final copies = [node.clone(false), node.clone(false)];
            for (var i = 0; i < 2; i++) {
              parents[i].append(copies[i]);
            }
            for (final child in node.nodes) {
              split(child, copies);
            }
          } else if (node != image) {
            parents[index].append(node.clone(true));
          }
        }
        for (final child in container.nodes) {
          split(child, lines);
        }
        if (lines.any((p) => p.text.trim().isEmpty || p.text.trim().runes.length > 12)) continue;
        // A block inside a p implicitly closes it when the HTML is reparsed.
        final parent = container.localName == 'p'
            ? (dom.Element.tag('div')..attributes.addAll(container.attributes))
            : container;
        if (parent != container) container.replaceWith(parent);
        parent.nodes..clear()..addAll(lines);
        blocks..clear()..addAll(lines);
      }
      if (blocks.length != 2 || blocks.any((p) => p.text.trim().runes.length > 12)) continue;
      for (final drawing in cell.querySelectorAll('*').where((e) =>
          const {'v:line', 'line', 'img'}.contains(e.localName))) {
        drawing.remove();
      }
      for (final (i, block) in blocks.indexed) {
        block.attributes['style'] = '${block.attributes['style'] ?? ''};margin:0;text-align:${i == 0 ? 'right' : 'left'}';
      }
      cell.attributes['data-diagonal-header'] = 'down';
      for (final header in row.children) {
        if (!header.attributes.containsKey('valign') &&
            !(header.attributes['style'] ?? '').contains('vertical-align')) {
          header.attributes['valign'] = 'middle';
        }
      }
    }
  }

  // Office/editor dimensions apply to the source page rather than to the
  // displayed bitmap. Block images must use their decoded aspect ratio.
  ({bool image, bool tableOrRule, bool text}) _normalize(
    dom.Node node,
    _NoticeFonts fonts, {
    bool inTable = false,
    Map<String, String> inheritedFonts = const {},
  }) {
    // Fold descendant flags into the existing post-order pass. Each DOM
    // querySelector call would parse a selector and scan the subtree again.
    var image = false;
    var tableOrRule = false;
    var text = false;
    for (final child in node.nodes.toList()) {
      if (child is dom.Text) {
        text = text || child.data.trim().isNotEmpty;
        continue;
      }
      if (child is! dom.Element) continue;
      final tag = child.localName;
      if (const {
        'script',
        'style',
        'iframe',
        'object',
        'embed',
        'form',
        'input',
        'button',
        'video',
        'audio',
        'meta',
        'link',
      }.contains(tag)) {
        child.remove();
        continue;
      }
      final styles = fonts.stylesFor(child);
      // The outer table starts a separate HtmlWidget without its DOM ancestors.
      if (tag == 'table' && !inTable) {
        for (final entry in inheritedFonts.entries) {
          styles.putIfAbsent(entry.key, () => entry.value);
        }
      }
      final contents = _normalize(
        child,
        fonts,
        inTable: inTable || tag == 'table',
        inheritedFonts: inTable || styles.isEmpty || child.children.isEmpty
            ? inheritedFonts
            : {
                ...inheritedFonts,
                for (final key in _NoticeFonts.inherited) key: ?styles[key],
              },
      );
      final background = child.attributes.remove('bgcolor');
      if (background != null)
        styles.putIfAbsent('background-color', () => background);
      child.attributes.remove('background');
      styles.remove('background-image');
      final cell = const {'td', 'th', 'col', 'colgroup'}.contains(tag);
      if (inTable || tag == 'table') {
        child.attributes.remove('height');
        for (final key in [
          'height',
          'min-height',
          'max-height',
          'mso-height-source',
          'mso-line-height-rule',
        ]) {
          styles.remove(key);
        }
        styles.remove('line-height');
        if (!cell) {
          styles['margin-left'] = '0';
          styles['margin-right'] = '0';
          styles['padding-left'] = '0';
          styles['padding-right'] = '0';
          styles['text-indent'] = '0';
        }
      }
      if (tag == 'table') {
        child.attributes.remove('width');
        for (final key in ['width', 'min-width', 'max-width']) {
          styles.remove(key);
        }
      }
      final alignment = (styles['text-align'] ?? child.attributes['align'])
          ?.toLowerCase()
          .replaceAll('!important', '')
          .trim();
      if (cell) {
        if (tag == 'td' || tag == 'th') {
          styles.putIfAbsent('padding-left', () => '8px');
          styles.putIfAbsent('padding-right', () => '8px');
          styles.putIfAbsent('padding-top', () => '4px');
          styles.putIfAbsent('padding-bottom', () => '4px');
        }
        child.attributes.remove('width');
        for (final key in ['width', 'min-width', 'max-width']) {
          // HtmlTable assigns the column first; CssSizing would apply a cell
          // percentage a second time to the text subtree inside that column.
          styles.remove(key);
        }
      }
      if (const {'span', 'font'}.contains(tag)) {
        for (final key in ['width', 'min-width', 'max-width'])
          styles.remove(key);
        if (styles['display'] == 'inline-block') styles.remove('display');
      }
      if (inTable && !cell) {
        // Editor paragraph widths must not constrain text inside an expanded cell.
        child.attributes.remove('width');
        for (final key in ['width', 'min-width', 'max-width']) {
          styles.remove(key);
        }
      }
      if (!inTable && const {'p', 'div', 'section'}.contains(tag)) {
        child.attributes.remove('width');
        for (final key in ['width', 'min-width', 'max-width']) {
          styles.remove(key);
        }
        styles['width'] = '100%';
      }
      if (alignment == 'right' || alignment == 'end') {
        styles['text-align'] = alignment!;
        styles['text-indent'] = '0';
        styles['margin-left'] = '0';
        styles['margin-right'] = '0';
        styles['padding-left'] = '0';
        styles['padding-right'] = '0';
      }
      final imageOnly = contents.image && !contents.text;
      if (tag == 'img' || imageOnly) {
        if (imageOnly) {
          for (final br in child.querySelectorAll('br')) {
            br.remove();
          }
        }
        for (final key in [
          'height',
          'min-height',
          'max-height',
          'width',
          'min-width',
          'max-width',
        ]) {
          styles.remove(key);
        }
        child.attributes.remove('height');
        child.attributes.remove('width');
        if (tag == 'img') {
          child.attributes.remove('width');
          styles.addAll({
            'display': 'block',
            'max-width': '100%',
            'height': 'auto',
          });
        }
      }
      if (styles.isNotEmpty)
        child.attributes['style'] = styles.entries
            .map((e) => '${e.key}:${e.value}')
            .join(';');
      else
        child.attributes.remove('style');
      if (const {'p', 'div', 'span', 'section'}.contains(tag) &&
          !contents.image &&
          !contents.tableOrRule &&
          !contents.text) {
        child.remove();
        continue;
      }
      image = image || tag == 'img' || contents.image;
      tableOrRule =
          tableOrRule || tag == 'table' || tag == 'hr' || contents.tableOrRule;
      text = text || contents.text;
    }
    return (image: image, tableOrRule: tableOrRule, text: text);
  }
}

class _NoticeFonts {
  const _NoticeFonts(this.platform);

  final TargetPlatform platform;

  static const inherited = [
    'font-family',
    'font-size',
    'font-weight',
    'font-style',
  ];
  static final documentStyle = RegExp(
    r'<(?:body|html)\b|<style\b[^>]*>(?:\s*<!--)?[^<]*(?:\bbody\b|\bhtml\b|:root)',
    caseSensitive: false,
  );
  static final hasFonts = RegExp(r'\bfont(?:-[a-z]+)?\s*:', caseSensitive: false);
  static final fontDeclaration = RegExp(
    r'^\s*(?:font(?:-family|-size|-weight|-style)?|mso-(?:fareast|ascii|hansi)-font-family)\s*:',
    caseSensitive: false,
  );
  static final _important = RegExp(r'!\s*important\s*$', caseSensitive: false);
  static final _shorthand = RegExp(
    r'^((?:(?:normal|italic|oblique|small-caps|bold|[1-9]00)\s+)*)'
    r'(\d*\.?\d+(?:px|pt|em|rem|%)|(?:xx?-)?(?:small|large)|medium)'
    r'(?:\s*/\s*\S+)?\s+(.+)$',
    caseSensitive: false,
    dotAll: true,
  );

  Map<String, String> stylesFor(dom.Element element) {
    final styles = <String, String>{};
    Set<String>? important;
    for (final declaration in (element.attributes['style'] ?? '').split(';')) {
      final colon = declaration.indexOf(':');
      if (colon <= 0) continue;
      final key = declaration.substring(0, colon).trim().toLowerCase();
      final raw = declaration.substring(colon + 1).trim();
      if (!fontDeclaration.hasMatch(declaration)) {
        styles[key] = raw;
        continue;
      }
      final value = raw.replaceFirst(_important, '').trimRight();
      void setFont(String property, String data) {
        if (value != raw) {
          (important ??= {}).add(property);
        } else if (important?.contains(property) == true) {
          return;
        }
        styles[property] = data;
      }

      if (key == 'font') {
        final match = _shorthand.firstMatch(value);
        if (match == null) continue;
        final options = match[1]!.toLowerCase().split(RegExp(r'\s+'));
        setFont('font-family', match[3]!);
        setFont('font-size', match[2]!.toLowerCase());
        setFont(
          'font-style',
          options.contains('italic') || options.contains('oblique')
              ? 'italic'
              : 'normal',
        );
        setFont(
          'font-weight',
          options.firstWhere(
            (v) => v == 'bold' || int.tryParse(v) != null,
            orElse: () => '400',
          ),
        );
      } else if (key == 'font-weight' && value == 'normal') {
        setFont(key, '400');
      } else if (value.isNotEmpty) {
        setFont(key, value);
      }
    }

    final face = element.localName == 'font'
        ? element.attributes.remove('face')
        : null;
    final family = styles.remove('font-family') ?? face;
    final east = styles.remove('mso-fareast-font-family');
    final ascii = styles.remove('mso-ascii-font-family');
    final hansi = styles.remove('mso-hansi-font-family');
    if (family == null && east == null && ascii == null && hansi == null) {
      return styles;
    }
    final names = _names(family ?? ascii ?? hansi).toList();
    if (east != null) {
      final generic = names.indexWhere(
        (v) => const {
          'serif',
          'sans-serif',
          'monospace',
        }.contains(v.toLowerCase()),
      );
      names.insertAll(generic == -1 ? names.length : generic, _names(east));
    }
    final resolved = <String>{};
    final fallback = <String>{};
    for (final name in names) {
      final families = _resolve(name);
      if (families.isEmpty) continue;
      resolved.add(families.first);
      fallback.addAll(families.skip(1));
    }
    resolved.addAll(fallback);
    if (resolved.length == 1 && resolved.first == 'Times New Roman') {
      resolved.addAll(_resolve('serif'));
    }
    if (resolved.isNotEmpty) {
      // fwfh maps each CSS literal to a separate Flutter family.
      styles['font-family'] = resolved.map((name) => '"$name"').join(',');
    }
    return styles;
  }

  static final _escape = RegExp(r'\\([0-9a-fA-F]{1,6})\s?');
  static final _separator = RegExp(r'[\s_-]+');
  static final _quotes = RegExp('["\']');
  static final _invalid = RegExp(r'[;{}\\\x00-\x1f]');

  Iterable<String> _names(String? value) sync* {
    if (value == null) return;
    for (final part in value.split(',')) {
      final name = part
          .replaceAllMapped(_escape, (match) {
            final code = int.parse(match[1]!, radix: 16);
            return code > 0 && code <= 0x10ffff ? String.fromCharCode(code) : '';
          })
          .replaceAll(_quotes, '')
          .trim();
      if (name.isEmpty || name.contains(_invalid)) continue;
      yield name;
    }
  }

  List<String> _resolve(String name) {
    final key = name.toLowerCase().replaceAll(_separator, '');
    final families = switch (key) {
      'inherit' || 'unset' => const <String>[],
      'initial' || 'revert' || 'serif' => platform == TargetPlatform.windows
          ? const ['Times New Roman', 'SimSun']
          : const ['serif'],
      'sansserif' => platform == TargetPlatform.windows
          ? const ['Arial', 'Microsoft YaHei']
          : const ['sans-serif'],
      'timesnewroman' || 'timesnewromanpsmt' => const ['Times New Roman'],
      '宋体' || 'simsun' => const ['SimSun'],
      '新宋体' || 'nsimsun' => const ['NSimSun'],
      '黑体' || 'simhei' => const ['SimHei'],
      '微软雅黑' || 'microsoftyahei' => const ['Microsoft YaHei'],
      '等线' => const ['DengXian'],
      '仿宋' || '仿宋体' || 'fangsong' => const ['FangSong'],
      '仿宋gb2312' || 'fangsonggb2312' => const ['FangSong_GB2312', 'FangSong'],
      '楷体' || 'kaiti' => const ['KaiTi'],
      '楷体gb2312' || 'kaitigb2312' => const ['KaiTi_GB2312', 'KaiTi'],
      '华文楷体' || 'stkaiti' => const ['STKaiti', 'KaiTi'],
      '华文仿宋' || 'stfangsong' => const ['STFangsong', 'FangSong'],
      '华文宋体' || 'stsong' => const ['STSong', 'SimSun'],
      '华文中宋' || 'stzhongsong' => const ['STZhongsong', 'SimSun'],
      '方正仿宋gbk' || 'fzfangsongz02' => const ['FZFangSong-Z02', 'FangSong'],
      '方正楷体gbk' || 'fzkaiz03' => const ['FZKai-Z03', 'KaiTi'],
      '方正小标宋简体' || 'fzxiaobiaosongb05s' =>
        const ['FZXiaoBiaoSong-B05S', 'STZhongsong', 'SimSun'],
      '方正小标宋gbk' || 'fzxiaobiaosongb05' =>
        const ['FZXiaoBiaoSong-B05', 'STZhongsong', 'SimSun'],
      _ => [name],
    };
    if (platform != TargetPlatform.android && platform != TargetPlatform.iOS) {
      return families;
    }
    if (families.isEmpty) return families;
    if (families.last == 'KaiTi') return const ['LXGWWenKai'];
    if (const {'FangSong', 'SimSun', 'NSimSun', 'serif'}.contains(families.last)) {
      return [
        ...families,
        if (platform == TargetPlatform.iOS) 'Songti SC',
        'serif',
      ];
    }
    return families;
  }
}

class _NoticeImage extends StatefulWidget {
  const _NoticeImage({
    required this.images,
    required this.source,
    this.url,
    this.bytes,
    required this.loadAsset,
    required this.onOpen,
  });
  final Set<_NoticeImageState> images;
  final String source;
  final Uri? url;
  final Uint8List? bytes;
  final NoticeBodyAssetLoader loadAsset;
  final Future<void> Function(Uint8List, Object) onOpen;
  @override
  State<_NoticeImage> createState() => _NoticeImageState();
}

class _NoticeImageState extends State<_NoticeImage> {
  final tag = GlobalKey();
  // While paging, the opening Hero still owns a placeholder. Restore its
  // thumbnail and hide only the current one until the route begins to pop.
  bool? _previewed;
  void setPreviewed(bool? value) {
    if (mounted && _previewed != value) setState(() => _previewed = value);
  }

  bool get visible {
    final box = tag.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return false;
    final rect = MatrixUtils.transformRect(
      box.getTransformTo(null),
      Offset.zero & box.size,
    );
    return rect.overlaps(Offset.zero & MediaQuery.sizeOf(context));
  }

  late Future<Uint8List> _future;
  @override
  void initState() {
    super.initState();
    widget.images.add(this);
    _load();
  }

  @override
  void dispose() {
    widget.images.remove(this);
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant _NoticeImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url || oldWidget.bytes != widget.bytes) _load();
  }

  void _load() {
    _future = widget.bytes != null
        ? Future.value(widget.bytes!)
        : widget.loadAsset(widget.url!);
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Uint8List>(
    key: ObjectKey(_future),
    future: _future,
    initialData: widget.bytes,
    builder: (context, snapshot) {
      if (snapshot.hasError) return const Text('图片读取失败');
      if (!snapshot.hasData) return const SmartWorkLoading(message: '正在读取通知图片');
      return Align(
        alignment: Alignment.centerLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 960),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: MouseRegion(
              cursor: SystemMouseCursors.zoomIn,
              child: SelectionContainer.disabled(
                child: GestureDetector(
                  onTap: () => widget.onOpen(snapshot.data!, tag),
                  onSecondaryTapDown: (details) => showEcjtuImageMenu(
                    context,
                    details.globalPosition,
                    bytes: snapshot.data!,
                  ),
                  child: Hero(
                    key: tag,
                    tag: tag,
                    createRectTween: (a, b) => RectTween(begin: a, end: b),
                    placeholderBuilder: _previewed == false
                        ? (_, size, child) =>
                              SizedBox.fromSize(size: size, child: child)
                        : null,
                    child: Visibility.maintain(
                      visible: _previewed != true,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: Image.memory(
                          snapshot.data!,
                          fit: BoxFit.contain,
                          alignment: Alignment.topLeft,
                          filterQuality: FilterQuality.medium,
                          errorBuilder: (_, _, _) => const Text('图片读取失败'),
                        ),
                      ),
                    ),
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

class _NoticeTable extends StatelessWidget {
  const _NoticeTable({
    required this.html,
    required this.baseUrl,
    required this.textStyle,
    required this.imageBuilder,
    this.onTapUrl,
  });
  final Widget? Function(dom.Element) imageBuilder;
  final Future<bool> Function(String)? onTapUrl;
  final String html;
  final Uri? baseUrl;
  final TextStyle textStyle;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => HtmlWidget(
      html,
      rebuildTriggers: [constraints.maxWidth],
      buildAsync: false,
      onLoadingBuilder: (_, _, _) =>
          const SmartWorkLoading(message: '正在读取通知详情'),
      baseUrl: baseUrl,
      textStyle: textStyle,
      customWidgetBuilder: imageBuilder,
      onTapUrl: onTapUrl ?? (_) => true,
      factoryBuilder: () => _NoticeTableFactory(),
    ),
  );
}

class _NoticeTableFactory extends WidgetFactory {
  @override
  void parse(BuildTree tree) {
    super.parse(tree);
    if (tree.element.attributes['data-diagonal-header'] != 'down') return;
    tree.register(BuildOp.v2(
      // Paint around the entire CSS box, including padding and vertical alignment.
      priority: kPriorityInlineBlockDefault,
      onRenderBlock: (_, placeholder) => placeholder.wrapWith((context, child) {
        final border = context.findAncestorWidgetOfExactType<HtmlTableCell>()?.border;
        final side = border?.top;
        return CustomPaint(
          key: const ValueKey('notice-diagonal-header'),
          foregroundPainter: _NoticeHeaderLine(
            side != null && side.style == BorderStyle.solid
                ? side : BorderSide(color: EcjtuColors.textFor(context)),
          ),
          child: child,
        );
      }),
    ));
  }

  @override
  Widget buildHorizontalScrollView(BuildTree tree, Widget child) =>
      _NoticeTableScroll(child: child);
}

class _NoticeHeaderLine extends CustomPainter {
  const _NoticeHeaderLine(this.side);
  final BorderSide side;

  @override
  void paint(Canvas canvas, Size size) =>
      canvas.drawLine(Offset.zero, size.bottomRight(Offset.zero), side.toPaint());

  @override
  bool shouldRepaint(_NoticeHeaderLine oldDelegate) => side != oldDelegate.side;
}

class _NoticeTableScroll extends StatefulWidget {
  const _NoticeTableScroll({required this.child});
  final Widget child;
  @override
  State<_NoticeTableScroll> createState() => _NoticeTableScrollState();
}

class _NoticeTableScrollState extends State<_NoticeTableScroll> {
  final _controller = ScrollController();
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => Builder(
      builder: (context) {
        final content = Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: SingleChildScrollView(
            controller: _controller,
            scrollDirection: Axis.horizontal,
            // A nonzero minimum width makes HtmlTable skip intrinsic column sizing.
            child: widget.child,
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
          controller: _controller,
          thumbVisibility: true,
          notificationPredicate: (notification) =>
              notification.metrics.axis == Axis.horizontal,
          child: content,
        );
      },
    ),
  );
}

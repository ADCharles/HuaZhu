import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../widgets/ecjtu_text_context_menu.dart';
import '../../widgets/ecjtu_image_gallery.dart';
import 'chat_models.dart';
import 'chat_ui_widgets.dart';
import 'provider_models.dart';
import 'web_search_reader.dart';

class ChatSearchResults extends StatelessWidget {
  const ChatSearchResults({
    super.key,
    required this.data,
    required this.onOpenLink,
  });

  final Map data;
  final ValueChanged<Uri>? onOpenLink;

  static String headline(Map data, String? toolName) {
    final queries = data['queries'];
    final query = queries is List ? queries.whereType<String>().join('、') : '';
    final action = switch (toolName) {
      'fetch_url' => '已读取网页',
      'search_images' => '已搜索图片',
      _ => '已搜索网页',
    };
    final title = toolName == 'fetch_url' ? data['title'] : query;
    return [
      title is String && title.isNotEmpty ? '$action「$title」' : action,
      if (data['source'] is String) data['source'],
    ].join(' · ');
  }

  static Map? fromEntry(AiChatEntry entry) {
    if (entry.isPending ||
        entry.isError ||
        !const {
          'search_web',
          'search_images',
          'fetch_url',
        }.contains(entry.toolName)) {
      return null;
    }
    final data = entry.result?['structuredContent'] ?? entry.result;
    if (data is! Map) return null;
    return data['results'] is List || data['text'] is String ? data : null;
  }

  static Iterable<({Uri uri, Map page})> _sources(Map data) sync* {
    final rows = data['results'];
    final pages = rows is List ? rows.whereType<Map>() : [data];
    for (final page in pages) {
      final uri = Uri.tryParse(page['url']?.toString() ?? '');
      if (uri == null ||
          !{'https', 'http'}.contains(uri.scheme) ||
          uri.host.isEmpty ||
          uri.userInfo.isNotEmpty)
        continue;
      yield (uri: uri, page: page);
    }
  }

  @override
  Widget build(BuildContext context) {
    final rows = data['results'];
    final sources = _sources(data).toList();
    final summary = [
      if (data['source'] is String) data['source'],
      if (rows is List && (sources.isNotEmpty || data['total'] != null))
        '${sources.length} 条结果',
    ].join(' · ');
    return ListView.separated(
      key: const ValueKey('ai-search-results'),
      primary: false,
      shrinkWrap: true,
      padding: EdgeInsets.zero,
      itemCount: sources.length + 1,
      separatorBuilder: (_, index) =>
          index == 0 ? const SizedBox(height: 4) : const Divider(height: 1),
      itemBuilder: (context, index) {
        if (index == 0) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(summary, style: Theme.of(context).textTheme.bodySmall),
              if ((rows is List || sources.isEmpty) && data['text'] is String)
                Text(data['text'] as String),
            ],
          );
        }
        final source = sources[index - 1];
        return _Source(
          key: ValueKey((source.uri, source.page['imageUrl'], index)),
          uri: source.uri,
          page: source.page,
          open: onOpenLink == null ? null : () => onOpenLink!(source.uri),
        );
      },
    );
  }
}

class _Source extends StatefulWidget {
  const _Source({
    required super.key,
    required this.uri,
    required this.page,
    required this.open,
  });
  final Uri uri;
  final Map page;
  final VoidCallback? open;

  @override
  State<_Source> createState() => _SourceState();
}

class _SourceState extends State<_Source> {
  bool expanded = false;
  final _cancel = AiChatCancellation();
  late final Uri? _picture = Uri.tryParse(
    (widget.page['imageUrl'] ?? widget.page['thumbnailUrl'] ?? '').toString(),
  );
  late final Uri? _thumb = Uri.tryParse(
    (widget.page['thumbnailUrl'] ?? widget.page['imageUrl'] ?? '').toString(),
  );
  late final Future<Uint8List> _preview = readSearchImage(
    _thumb!,
    cancellation: _cancel,
  );

  @override
  void dispose() {
    _cancel.cancel();
    super.dispose();
  }

  Widget _image(String title) {
    final description = (widget.page['imageAlt'] ?? title).toString();
    return Padding(
      padding: const EdgeInsets.only(right: 12),
      child: FutureBuilder<Uint8List>(
        future: _preview,
        builder: (context, snapshot) {
          if (snapshot.hasError) return const SizedBox.shrink();
          final data = snapshot.data;
          return ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: SizedBox.square(
              dimension: 64,
              child: data == null
                  ? const SizedBox.shrink()
                  : InkWell(
                      onTap: () => openImageGallery(context, [
                        GalleryImage(
                          name: description.isEmpty ? '图片' : description,
                          loadBytes: () async {
                            if (_picture == _thumb) return data;
                            try {
                              return await readSearchImage(
                                _picture!,
                                cancellation: AiChatCancellation(),
                              );
                            } catch (_) {
                              return data;
                            }
                          },
                        ),
                      ]),
                      child: Image.memory(
                        data,
                        fit: BoxFit.cover,
                        cacheWidth: 192,
                        semanticLabel: description,
                        errorBuilder: (_, _, _) => const SizedBox.shrink(),
                      ),
                    ),
            ),
          );
        },
      ),
    );
  }

  String _date(String date) {
    final local = RegExp(
      r'^(?:周.?,\s*)?(\d{1,2})\s+(\d{1,2})月\s+(\d{4})\b',
    ).firstMatch(date);
    if (local != null) {
      return '${local[3]}-${local[2]!.padLeft(2, '0')}-${local[1]!.padLeft(2, '0')}';
    }
    final calendar = RegExp(r'^\d{4}-\d{2}-\d{2}(?=[ T])').firstMatch(date);
    if (calendar != null) return calendar[0]!;
    final iso = DateTime.tryParse(date);
    if (iso != null) return iso.toIso8601String().split('T').first;
    try {
      return HttpDate.parse(date).toIso8601String().split('T').first;
    } on HttpException {
      return date;
    } on FormatException {
      return date;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ink = theme.colorScheme;
    final page = widget.page;
    final date = page['date']?.toString().trim() ?? '';
    final title = page['title']?.toString().trim() ?? '';
    final host = widget.uri.host.replaceFirst(RegExp(r'^www\.'), '');
    final article = page['text'] is String;
    final excerpt = (page['text'] ?? page['snippet'] ?? '').toString().trim();
    final style = theme.textTheme.bodyMedium?.copyWith(height: 1.45);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: widget.open,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 7),
              child: Row(
                children: [
                  if (_picture?.hasAuthority == true &&
                      _thumb?.hasAuthority == true)
                    _image(title),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        DecoratedBox(
                          decoration: ShapeDecoration(
                            shape: const StadiumBorder(),
                            color: ink.onSurface.withValues(alpha: .08),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 4,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                AiChatIcon(
                                  Icons.language,
                                  size: 14,
                                  color: ink.onSurfaceVariant,
                                ),
                                const SizedBox(width: 5),
                                Flexible(
                                  child: Text(
                                    [
                                      host,
                                      if (date.isNotEmpty) _date(date),
                                      if (page['read'] == 'completed') '已读原文',
                                    ].join(' · '),
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: ink.onSurfaceVariant,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        if (title.isNotEmpty && title != widget.uri.host)
                          Text(
                            title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                              color: ink.onSurface,
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (widget.open != null) ...[
                    const SizedBox(width: 8),
                    AiChatIcon(Icons.open_in_new, size: 16, color: ink.primary),
                  ],
                ],
              ),
            ),
          ),
          if (excerpt.isNotEmpty)
            if (article)
              SelectionArea(
                contextMenuBuilder: buildEcjtuPlatformSelectionContextMenu,
                child: Text(excerpt, style: style),
              )
            else
              InkWell(
                onTap: () => setState(() => expanded = !expanded),
                child: Text(
                  excerpt,
                  style: style,
                  maxLines: expanded ? null : 3,
                  overflow: expanded
                      ? TextOverflow.clip
                      : TextOverflow.ellipsis,
                ),
              ),
        ],
      ),
    );
  }
}

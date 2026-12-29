import '../../widgets/ecjtu_ios_icon_button.dart';
import '../../platform/ios_platform.dart';
import 'composer_popover.dart';
import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart' show CupertinoButton, CupertinoIcons;
import '../../theme/ecjtu_theme.dart';
import '../../theme/ecjtu_glass.dart';

import '../../widgets/ecjtu_widgets.dart';
import '../../widgets/ecjtu_image_gallery.dart';
import 'attachment_models.dart';
import 'chat_ui_widgets.dart';
import 'chat_attachment_thumbnail_cache.dart';

class AiChatAttachmentTray extends StatelessWidget {
  const AiChatAttachmentTray({
    super.key,
    required this.attachments,
    this.onRemove,
    this.thumbnails,
  });
  final List<AiAttachmentSummary> attachments;
  final ValueChanged<String>? onRemove;
  final AiChatAttachmentThumbnailCache? thumbnails;
  @override
  Widget build(BuildContext context) {
    if (attachments.isEmpty) return const SizedBox.shrink();
    final colors = Theme.of(context).colorScheme;
    return SizedBox(
      height: 60,
      child: ListView.separated(
        key: const ValueKey('ai-attachment-tray'),
        scrollDirection: Axis.horizontal,
        itemCount: attachments.length.clamp(0, 6),
        separatorBuilder: (_, _) => const SizedBox(width: 6),
        itemBuilder: (context, index) {
          final attachment = attachments[index];
          return SizedBox(
            key: ValueKey('ai-attachment-${attachment.id}'),
            width: 180,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: EcjtuCard(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Row(
                  children: [
                    if (attachment.kind == AiAttachmentKind.image &&
                        thumbnails != null)
                      _Thumbnail(
                        key: ValueKey(attachment.id),
                        id: attachment.id,
                        name: attachment.imageNumber == null
                            ? attachment.name
                            : '第${attachment.imageNumber}张 · ${attachment.name}',
                        cache: thumbnails!,
                      )
                    else
                      EcjtuIcon(
                        attachment.kind == AiAttachmentKind.image
                            ? 'smart_work_grid'
                            : 'smart_work_book',
                        size: 18,
                        color: colors.onSurfaceVariant,
                      ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            attachment.imageNumber == null
                                ? attachment.name
                                : '第${attachment.imageNumber}张 · ${attachment.name}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          Text(
                            '${(attachment.byteLength / 1024).ceil()} KB',
                            style: Theme.of(context).textTheme.labelSmall,
                          ),
                        ],
                      ),
                    ),
                    if (onRemove != null)
                      AiChatCompactAction(
                        tooltip: '移除 ${attachment.name}',
                        icon: Icons.close,
                        onPressed: () => onRemove!(attachment.id),
                      ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _Thumbnail extends StatefulWidget {
  const _Thumbnail({
    super.key,
    required this.id,
    required this.name,
    required this.cache,
  });
  final String id, name;
  final AiChatAttachmentThumbnailCache cache;
  @override
  State<_Thumbnail> createState() => _ThumbnailState();
}

class _ThumbnailState extends State<_Thumbnail> {
  late Future<ImageProvider?> _image = widget.cache.load(widget.id);
  bool _opening = false;
  bool _previewFailed = false;

  Future<void> _open() async {
    if (_opening) return;
    _opening = true;
    final id = widget.id;
    try {
      final bytes = await widget.cache.read(id);
      if (!mounted || widget.id != id) return;
      if (bytes == null || bytes.isEmpty) {
        setState(() => _previewFailed = true);
        return;
      }
      setState(() => _previewFailed = false);
      await openImageGallery(context, [
        GalleryImage(bytes: bytes, name: widget.name),
      ]);
    } catch (_) {
      if (mounted && widget.id == id) setState(() => _previewFailed = true);
    } finally {
      _opening = false;
    }
  }

  @override
  void didUpdateWidget(_Thumbnail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.cache != widget.cache || oldWidget.id != widget.id) {
      _image = widget.cache.load(widget.id);
      _previewFailed = false;
    }
  }

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: 42,
    child: Semantics(
      button: true,
      label: _previewFailed ? '图片暂时无法打开，点击重试' : '查看 ${widget.name}',
      child: InkWell(
        key: ValueKey('ai-attachment-preview-${widget.id}'),
        onTap: _open,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: FutureBuilder<ImageProvider?>(
            future: _image,
            builder: (context, snapshot) => _previewFailed
                ? const AiChatIcon(Icons.broken_image_outlined, size: 20)
                : snapshot.data == null
                ? const EcjtuIcon('smart_work_grid', size: 20)
                : Image(
                    key: ValueKey('ai-thumbnail-${widget.id}'),
                    image: snapshot.data!,
                    fit: BoxFit.cover,
                    gaplessPlayback: true,
                    errorBuilder: (_, _, _) =>
                        const EcjtuIcon('smart_work_grid', size: 20),
                  ),
          ),
        ),
      ),
    ),
  );
}

class AiChatAttachmentButton extends StatelessWidget {
  const AiChatAttachmentButton({
    super.key,
    required this.onPick,
    this.working = false,
  });
  final ValueChanged<bool>? onPick;
  final bool working;
  @override
  Widget build(BuildContext context) => working
      ? const Padding(
          padding: EdgeInsets.all(8),
          child: SizedBox.square(
            dimension: 16,
            child: CircularProgressIndicator(strokeWidth: 1.5),
          ),
        )
      : IosPlatform.usesSystemGlass && EcjtuMetrics.phoneLayout(context)
      ? EcjtuIosIconButton(
          key: const ValueKey('ai-attachment-add'),
          symbol: 'plus', label: '添加附件',
          color: EcjtuGlass.of(context).text,
          size: 34, symbolSize: 20,
          menu: const ['添加图片', '添加文件'],
          menuSymbols: const ['photo', 'doc'],
          onPressed: onPick == null ? null : () => onPick!(false),
          onSelected: (index) => onPick?.call(index == 0),
          fallback: const Icon(CupertinoIcons.add),
        )
      : EcjtuMetrics.phoneLayout(context)
      ? ComposerPopover(
          width: 188,
          height: 112,
          left: true,
          trigger: (_, toggle) => SizedBox.square(
            dimension: 34,
            key: const ValueKey('ai-attachment-add'),
            child: CupertinoButton(
              padding: EdgeInsets.zero,
              onPressed: onPick == null ? null : toggle,
              child: Icon(
                CupertinoIcons.add,
                semanticLabel: '添加附件',
                size: 23,
                color: EcjtuGlass.of(context).text,
              ),
            ),
          ),
          content: (_, close) => ListView(
            padding: const EdgeInsets.symmetric(vertical: 8),
            children: [
              for (final photo in [true, false])
                CupertinoButton(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  onPressed: onPick == null
                      ? null
                      : () {
                          close();
                          onPick!(photo);
                        },
                  child: SizedBox(
                    height: 48,
                    child: Row(
                      children: [
                        Icon(
                          photo ? CupertinoIcons.photo : CupertinoIcons.doc,
                          size: 21,
                          color: EcjtuGlass.of(context).text,
                        ),
                        const SizedBox(width: 12),
                        Text(
                          photo ? '添加图片' : '添加文件',
                          style: TextStyle(
                            fontSize: 16,
                            color: EcjtuGlass.of(context).text,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        )
      : MenuAnchor(
          alignmentOffset: const Offset(0, 8),
          style: MenuStyle(
            backgroundColor: WidgetStatePropertyAll(
              Theme.of(context).colorScheme.surface,
            ),
            elevation: const WidgetStatePropertyAll(0),
            side: WidgetStatePropertyAll(
              BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
            ),
            shape: WidgetStatePropertyAll(
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
            ),
          ),
          menuChildren: [
            for (final imagesOnly in [true, false])
              MenuItemButton(
                onPressed: onPick == null ? null : () => onPick!(imagesOnly),
                child: Text(
                  imagesOnly ? '添加图片' : '添加文件',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
          ],
          builder: (context, menu, _) => AiChatCompactAction(
            key: const ValueKey('ai-attachment-add'),
            tooltip: '添加附件',
            icon: Icons.add,
            onPressed: onPick == null
                ? null
                : () => menu.isOpen ? menu.close() : menu.open(),
          ),
        );
}

import 'package:huazhu/widgets/ecjtu_feedback.dart';
import 'mobile_sheet.dart';
import 'package:extended_image/extended_image.dart' as ext;
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:crypto/crypto.dart';
import 'dart:io';
import 'dart:async';
import 'ecjtu_image_cache.dart';
import 'ecjtu_text_context_menu.dart';
import 'package:window_manager/window_manager.dart';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:file_selector/file_selector.dart';
import 'package:flutter/gestures.dart' show kLongPressTimeout, kPrimaryButton, kTouchSlop;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:gal/gal.dart';
import 'package:pasteboard/pasteboard.dart';
import 'package:url_launcher/url_launcher.dart';
import '../features/workbench/smart_work_widgets.dart';

class GalleryImage {
  const GalleryImage({
    this.bytes,
    this.url = '',
    this.filePath = '',
    this.name = '图片',
    this.loadBytes,
    this.heroTag,
  });
  final Object? heroTag;
  final Uint8List? bytes;
  final String url, name, filePath;
  final Future<Uint8List> Function()? loadBytes;
}

final _openGalleryNavigators = <NavigatorState>{};

Future<void> openImageGallery(
  BuildContext context,
  List<GalleryImage> images, {
  int initialIndex = 0,
  ValueChanged<int?>? onPageChanged,
}) async {
  if (images.isEmpty || !context.mounted) return;
  final navigator = Navigator.of(context, rootNavigator: true);
  if (!_openGalleryNavigators.add(navigator)) return;
  try {
    final gallery = EcjtuImageGallery(
      images: images,
      initialIndex: initialIndex,
      onPageChanged: onPageChanged,
    );
    if (Theme.of(context).platform == TargetPlatform.windows) {
      await showDialog<void>(
        context: context,
        requestFocus: true,
        builder: (context) => Dialog(
          clipBehavior: Clip.antiAlias,
          insetPadding: const EdgeInsets.all(24),
          child: SizedBox(width: 1000, height: 720, child: gallery),
        ),
      );
    } else {
      final reduce = MediaQuery.disableAnimationsOf(context);
      final anchored = images.any((image) => image.heroTag != null);
      final route = PageRouteBuilder<void>(
        opaque: false,
        pageBuilder: (_, _, _) => gallery,
        transitionDuration: reduce
            ? Duration.zero
            : const Duration(milliseconds: 245),
        reverseTransitionDuration: reduce
            ? Duration.zero
            : Duration(milliseconds: anchored ? 275 : 185),
        transitionsBuilder: (context, animation, _, child) =>
            anchored && !reduce
            ? child
            : FadeTransition(
                opacity: animation.drive(CurveTween(curve: Curves.easeOut)),
                child: child,
              ),
      );
      await navigator.push(route);
      onPageChanged?.call(null);
      await route.completed;
    }
  } finally {
    _openGalleryNavigators.remove(navigator);
  }
}

enum _ImageAction { copy, save, open }

Future<void> showEcjtuImageMenu(
  BuildContext context,
  Offset position, {
  Uint8List? bytes,
  Future<void> Function()? onCopy,
  Future<void> Function()? onSave,
  Future<void> Function()? onOpen,
}) async {
  assert(bytes != null || (onCopy != null && onSave != null && onOpen != null));
  const labels = {
    _ImageAction.copy: '复制图片',
    _ImageAction.save: '保存图片',
    _ImageAction.open: '在默认应用中打开',
  };
  final navigator = Navigator.of(context, rootNavigator: true);
  final themes = InheritedTheme.capture(from: context, to: navigator.context);
  final action = await showGeneralDialog<_ImageAction>(
    context: context,
    barrierDismissible: true,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: Colors.transparent,
    transitionDuration: Duration.zero,
    pageBuilder: (_, _, _) => themes.wrap(
      Builder(
        builder: (menuContext) => buildEcjtuContextMenu(
          menuContext,
          [
            for (final entry in labels.entries)
              ContextMenuButtonItem(
                label: entry.value,
                onPressed: () => navigator.pop(entry.key),
              ),
          ],
          TextSelectionToolbarAnchors(primaryAnchor: position),
          customIcons: const {
            '复制图片': Icons.copy_outlined,
            '保存图片': Icons.save_alt_outlined,
            '在默认应用中打开': Icons.open_in_new_outlined,
          },
          desktopWidth: 200,
        ),
      ),
    ),
  );
  if (!context.mounted || action == null) return;
  final callback = switch (action) {
    _ImageAction.copy => onCopy,
    _ImageAction.save => onSave,
    _ImageAction.open => onOpen,
  };
  if (callback != null) {
    await callback();
    return;
  }
  try {
    switch (action) {
      case _ImageAction.copy:
        await _copyImageBytes(bytes!);
        if (context.mounted) showEcjtuFeedback(context, '图片已复制');
      case _ImageAction.save:
        final saved = await _saveImageBytes(
          bytes!,
          '图片.' + _imageExtension(bytes),
        );
        if (saved && context.mounted) showEcjtuFeedback(context, '图片已保存');
      case _ImageAction.open:
        await _launchImage(await _prepareExternal(bytes!));
    }
  } catch (_) {
    if (context.mounted) {
      showEcjtuFeedback(context, switch (action) {
        _ImageAction.copy => '图片复制失败，请重试',
        _ImageAction.save => '图片保存失败，请重试',
        _ImageAction.open => '无法打开系统看图工具',
      });
    }
  }
}

Future<bool> _saveImageBytes(Uint8List bytes, String name) async {
  final destination = await getSaveLocation(
    suggestedName: name,
    acceptedTypeGroups: [
      XTypeGroup(label: '图片', extensions: [_imageExtension(bytes)]),
    ],
  );
  if (destination == null) return false;
  await File(destination.path).writeAsBytes(bytes);
  return true;
}

Future<void> _launchImage(File file) async {
  final opened = await launchUrl(
    file.uri,
    mode: LaunchMode.externalApplication,
  );
  if (!opened) throw StateError('无法打开系统看图工具');
}

Future<void> _copyImageBytes(Uint8List bytes) async {
  if (Platform.isWindows && _imageExtension(bytes) != 'png') {
    final codec = await ui.instantiateImageCodec(bytes);
    try {
      final image = (await codec.getNextFrame()).image;
      try {
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        if (data == null) throw StateError('无法读取图片');
        await Pasteboard.writeImage(
          data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
        );
      } finally {
        image.dispose();
      }
    } finally {
      codec.dispose();
    }
  } else {
    await Pasteboard.writeImage(bytes);
  }
}

String _imageExtension(Uint8List bytes) {
  if (bytes.length >= 8 && bytes[0] == 137 && bytes[1] == 80) return 'png';
  if (bytes.length >= 12 && bytes[0] == 82 && bytes[8] == 87) return 'webp';
  if (bytes.length >= 3 && bytes[0] == 71 && bytes[1] == 73) return 'gif';
  return 'jpg';
}

Future<File> _prepareExternal(Uint8List bytes) async {
  final dir = Directory(
    '${Directory.systemTemp.path}${Platform.pathSeparator}ecjtu-image-viewer',
  );
  await dir.create(recursive: true);
  final file = File(
    '${dir.path}${Platform.pathSeparator}ECJTU-${sha256.convert(bytes)}.${_imageExtension(bytes)}',
  );
  if (!await file.exists()) await file.writeAsBytes(bytes);
  return file;
}

class EcjtuImageGallery extends StatefulWidget {
  const EcjtuImageGallery({
    super.key,
    required this.images,
    this.initialIndex = 0,
    this.independent = false,
    this.onPageChanged,
  });
  final List<GalleryImage> images;
  final int initialIndex;
  final bool independent;
  final ValueChanged<int>? onPageChanged;
  @override
  State<EcjtuImageGallery> createState() => _EcjtuImageGalleryState();
}

class _EcjtuImageGalleryState extends State<EcjtuImageGallery> {
  late int _index = widget.initialIndex.clamp(0, widget.images.length - 1);
  late final _pages = ext.ExtendedPageController(initialPage: _index);
  final _transform = TransformationController();
  final _stageKey = GlobalKey();
  final _downloads = <int, Future<Uint8List>>{};
  bool _busy = false, _zoomed = false;
  final _backdrop = ValueNotifier<Color>(Colors.black);
  bool get _hasOrigin => widget.images.any((image) => image.heroTag != null);
  bool _nearLeft = false, _nearRight = false;
  bool get _mobile =>
      Theme.of(context).platform == TargetPlatform.android ||
      Theme.of(context).platform == TargetPlatform.iOS;
  @override
  void initState() {
    super.initState();
    _transform.addListener(_updateZoom);
  }

  void _updateZoom() {
    final zoomed = _transform.value.getMaxScaleOnAxis() > 1.01;
    if (mounted && zoomed != _zoomed) setState(() => _zoomed = zoomed);
  }

  @override
  void dispose() {
    _transform.removeListener(_updateZoom);
    _backdrop.dispose();
    _pages.dispose();
    _transform.dispose();
    super.dispose();
  }

  final _externalFiles = <int, Future<File?>>{};
  Future<Uint8List> _read(int index) => _downloads.putIfAbsent(index, () async {
    final item = widget.images[index];
    final bytes =
        item.bytes ??
        await item.loadBytes?.call() ??
        (item.filePath.isNotEmpty
            ? await File(item.filePath).readAsBytes()
            : await EcjtuImageCache.read(item.url));
    if (mounted &&
        !_mobile &&
        !Platform.resolvedExecutable.endsWith('flutter_tester.exe')) {
      _externalFiles.putIfAbsent(
        index,
        () => _prepareExternal(
          bytes,
        ).then<File?>((file) => file).catchError((_) => null),
      );
    }
    return bytes;
  });
  void _close() {
    if (ModalRoute.isCurrentOf(context) == false) return;
    if (widget.independent) {
      windowManager.close();
    } else {
      Navigator.pop(context);
    }
  }

  void _select(int index) {
    if (index < 0 || index >= widget.images.length) return;
    if (_mobile && index != _index) widget.onPageChanged?.call(index);
    setState(() {
      _index = index;
      _transform.value = Matrix4.identity();
      _zoomed = false;
    });
    _downloads.removeWhere((key, _) => (key - index).abs() > 1);
    if (_mobile && _pages.hasClients && _pages.page?.round() != index)
      _pages.jumpToPage(index);
  }

  void _zoom(double multiplier) {
    final current = _transform.value.getMaxScaleOnAxis();
    final target = (current * multiplier).clamp(1.0, 8.0);
    final viewport = _stageKey.currentContext?.findRenderObject() as RenderBox?;
    final center = viewport == null
        ? Offset.zero
        : viewport.size.center(Offset.zero);
    final scene = _transform.toScene(center);
    final matrix = Matrix4.identity()
      ..translateByDouble(center.dx, center.dy, 0, 1)
      ..scaleByDouble(target, target, 1, 1)
      ..translateByDouble(-scene.dx, -scene.dy, 0, 1);
    setState(() {
      _transform.value = target == 1 ? Matrix4.identity() : matrix;
      _zoomed = target > 1.01;
    });
  }

  Future<void> _save({bool external = false}) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final index = _index;
      final bytes = await _read(index);
      if (external && !_mobile) {
        final file =
            await _externalFiles[index] ?? await _prepareExternal(bytes);
        await _launchImage(file);
        return;
      }
      final name = 'ECJTU-${sha256.convert(bytes)}.${_imageExtension(bytes)}';
      if (_mobile) {
        await Gal.putImageBytes(bytes, name: name);
      } else {
        if (!await _saveImageBytes(bytes, name)) return;
      }
      if (mounted && !external) showEcjtuFeedback(context, '图片已保存');
    } catch (error) {
      if (mounted)
        showEcjtuFeedback(
          context,
          error.toString().replaceFirst('Bad state: ', ''),
        );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _copyImage() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final bytes = await _read(_index);
      await _copyImageBytes(bytes);
      if (mounted) {
        showEcjtuFeedback(context, '图片已复制');
      }
    } catch (_) {
      if (mounted) {
        showEcjtuFeedback(context, '图片复制失败，请重试');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _showImageMenu(TapDownDetails details) => showEcjtuImageMenu(
    context,
    details.globalPosition,
    onCopy: _copyImage,
    onSave: _save,
    onOpen: () => _save(external: true),
  );

  Future<void> _saveMenu() async {
    final save = await showMobileSheet<bool>(
      context: context,
      heightFactor:
          ((138 * MediaQuery.textScalerOf(context).scale(16) / 16 +
                      MediaQuery.viewPaddingOf(context).bottom) /
                  MediaQuery.sizeOf(context).height)
              .clamp(.16, .95),
      builder: (context) {
        final theme = Theme.of(context);
        final dark = theme.brightness == Brightness.dark;
        Widget action(String text, bool save) => Material(
          color: dark ? const Color(0xff2c2c2e) : Colors.white,
          borderRadius: BorderRadius.circular(15),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => Navigator.pop(context, save),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (save) ...[
                    const Icon(CupertinoIcons.arrow_down_to_line, size: 20),
                    const SizedBox(width: 10),
                  ],
                  Text(
                    text,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      fontSize: 16,
                      height: 1.25,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
        return Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                action('保存图片', true),
                const SizedBox(height: 10),
                action('取消', false),
              ],
            ),
          ),
        );
      },
    );
    if (save == true && mounted) await _save();
  }

  Widget _image(int index) => FutureBuilder<Uint8List>(
    future: _read(index),
    initialData: widget.images[index].bytes,
    builder: (context, snapshot) {
      if (snapshot.hasError)
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('图片暂时无法读取'),
              const SizedBox(height: 12),
              SmartWorkHeaderAction(
                label: '重试',
                onPressed: () => setState(() => _downloads.remove(index)),
              ),
            ],
          ),
        );
      if (!snapshot.hasData)
        return const Center(child: CircularProgressIndicator());
      if (_mobile) {
        return _MobilePhoto(
          key: ValueKey(index),
          bytes: snapshot.data!,
          tag: widget.images[index].heroTag,
          current: _index == index,
          close: _close,
          save: _saveMenu,
        );
      }
      return LayoutBuilder(
        builder: (context, box) => GestureDetector(
          onSecondaryTapDown: (details) => unawaited(_showImageMenu(details)),
          onDoubleTap: () => _zoom(_zoomed ? .125 : 2),
          child: InteractiveViewer(
            transformationController: _transform,
            minScale: 1,
            maxScale: 8,
            panEnabled: _zoomed,
            child: Center(
              child: Image.memory(
                snapshot.data!,
                fit: BoxFit.contain,
                cacheWidth: math.min(
                  4096,
                  (box.maxWidth * MediaQuery.devicePixelRatioOf(context) * 2)
                      .round(),
                ),
                errorBuilder: (_, _, _) => const Text('图片格式无法显示'),
              ),
            ),
          ),
        ),
      );
    },
  );
  Widget _mobileGallery() {
    final route = ModalRoute.of(context)?.animation ?? kAlwaysCompleteAnimation;
    final linked = _hasOrigin && !MediaQuery.disableAnimationsOf(context);
    final shade = linked
        ? route.drive(CurveTween(curve: Curves.easeInOut))
        : kAlwaysCompleteAnimation;
    final returningToPhoto = linked && widget.images[_index].heroTag != null;
    return Material(
      type: MaterialType.transparency,
      child: Stack(
        fit: StackFit.expand,
        children: [
          FadeTransition(
            opacity: shade,
            child: ValueListenableBuilder<Color>(
              valueListenable: _backdrop,
              builder: (_, color, _) => ColoredBox(color: color),
            ),
          ),
          FadeTransition(
            opacity: returningToPhoto ? kAlwaysCompleteAnimation : shade,
            child: ScaleTransition(
              scale: widget.images[_index].heroTag != null
                  ? kAlwaysCompleteAnimation
                  : route
                        .drive(CurveTween(curve: Curves.easeOutCubic))
                        .drive(Tween(begin: .89, end: 1.0)),
              child: ext.ExtendedImageSlidePage(
                slideAxis: ext.SlideAxis.vertical,
                slideType: _hasOrigin
                    ? ext.SlideType.wholePage
                    : ext.SlideType.onlyImage,
                resetPageDuration: const Duration(milliseconds: 205),
                slidePageBackgroundHandler: (_, _) => Colors.transparent,
                onSlidingPage: (state) {
                  _backdrop.value = ext.defaultSlidePageBackgroundHandler(
                    offset: state.offset,
                    pageSize: state.pageSize,
                    pageGestureAxis: ext.SlideAxis.vertical,
                    color: Colors.black,
                  );
                },
                child: ext.ExtendedImageGesturePageView.builder(
                  controller: _pages,
                  itemCount: widget.images.length,
                  onPageChanged: _select,
                  itemBuilder: (_, index) => GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: _close,
                    child: _image(index),
                  ),
                ),
              ),
            ),
          ),
          if (widget.images.length > 1)
            IgnorePointer(
              child: FadeTransition(
                opacity: linked
                    ? route.drive(CurveTween(curve: const Interval(.72, 1)))
                    : kAlwaysCompleteAnimation,
                child: ValueListenableBuilder<Color>(
                  valueListenable: _backdrop,
                  builder: (_, color, child) => Opacity(
                    opacity: linked ? ((color.a - .75) * 4).clamp(0.0, 1.0) : 1,
                    child: child,
                  ),
                  child: SafeArea(
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 16),
                        child: Text(
                          '${_index + 1} / ${widget.images.length}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => CallbackShortcuts(
    bindings: {
      const SingleActivator(LogicalKeyboardKey.escape): () => _close(),
      if (!_mobile)
        const SingleActivator(LogicalKeyboardKey.keyC, control: true): () =>
            unawaited(_copyImage()),
      const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
          _select(_index - 1),
      const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
          _select(_index + 1),
    },
    child: Focus(
      autofocus: true,
      child: _mobile
          ? _mobileGallery()
          : Scaffold(
              backgroundColor: Theme.of(context).scaffoldBackgroundColor,
              body: SafeArea(
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 10,
                      ),
                      child: Row(
                        children: [
                          if (!widget.independent)
                            IconButton(
                              tooltip: '关闭图片',
                              onPressed: _close,
                              icon: const Icon(Icons.close),
                            ),
                          const SizedBox(width: 16),
                          const Spacer(),
                          Text(
                            '${_index + 1} / ${widget.images.length}',
                            style: const TextStyle(fontSize: 13),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: ClipRect(
                        key: _stageKey,
                        child: SizedBox.expand(
                          child: LayoutBuilder(
                            builder: (context, box) => MouseRegion(
                              onHover: _mobile
                                  ? null
                                  : (event) {
                                      final left = event.localPosition.dx < 150;
                                      final right =
                                          event.localPosition.dx >
                                          box.maxWidth - 150;
                                      if (left != _nearLeft ||
                                          right != _nearRight)
                                        setState(() {
                                          _nearLeft = left;
                                          _nearRight = right;
                                        });
                                    },
                              onExit: (_) {
                                if (_nearLeft || _nearRight)
                                  setState(() {
                                    _nearLeft = false;
                                    _nearRight = false;
                                  });
                              },
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  _image(_index),
                                  if (!_mobile && _nearLeft && _index > 0)
                                    Align(
                                      alignment: Alignment.centerLeft,
                                      child: Padding(
                                        padding: const EdgeInsets.only(
                                          left: 24,
                                        ),
                                        child: _GalleryEdgeButton(
                                          previous: true,
                                          onPressed: () => _select(_index - 1),
                                        ),
                                      ),
                                    ),
                                  if (!_mobile &&
                                      _nearRight &&
                                      _index < widget.images.length - 1)
                                    Align(
                                      alignment: Alignment.centerRight,
                                      child: Padding(
                                        padding: const EdgeInsets.only(
                                          right: 24,
                                        ),
                                        child: _GalleryEdgeButton(
                                          previous: false,
                                          onPressed: () => _select(_index + 1),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (!_mobile)
                      Padding(
                        padding: const EdgeInsets.all(12),
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            IconButton(
                              tooltip: '缩小',
                              onPressed: () => _zoom(.8),
                              icon: const Icon(Icons.zoom_out),
                            ),
                            TextButton(
                              child: Text(
                                '${(_transform.value.getMaxScaleOnAxis() * 100).round()}%',
                              ),
                              onPressed: () => _zoom(.125),
                            ),
                            IconButton(
                              tooltip: '放大',
                              onPressed: () => _zoom(1.25),
                              icon: const Icon(Icons.zoom_in),
                            ),
                            IconButton(
                              tooltip: '保存图片',
                              onPressed: _busy ? null : () => _save(),
                              icon: const Icon(Icons.save_alt),
                            ),
                            IconButton(
                              tooltip: '系统看图',
                              onPressed: _busy
                                  ? null
                                  : () => _save(external: true),
                              icon: const Icon(Icons.open_in_new),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
    ),
  );
}

class _MobilePhoto extends StatefulWidget {
  const _MobilePhoto({
    super.key,
    required this.bytes,
    required this.tag,
    required this.current,
    required this.close,
    required this.save,
  });
  final Uint8List bytes;
  final Object? tag;
  final bool current;
  final VoidCallback close, save;

  @override
  State<_MobilePhoto> createState() => _MobilePhotoState();
}

class _MobilePhotoState extends State<_MobilePhoto>
    with SingleTickerProviderStateMixin {
  final _gesture = GlobalKey<ext.ExtendedImageGestureState>();
  late final _zoom = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 215),
  );
  Animation<double>? _scale;
  Offset? _anchor;
  ext.GestureDetails? _view;
  PointerDownEvent? _blankTap;
  int _contacts = 0;

  void _down(PointerDownEvent event) {
    _zoom.stop();
    _contacts++;
    final image = _gesture.currentState?.gestureDetails?.destinationRect;
    _blankTap = _contacts == 1 &&
            event.buttons == kPrimaryButton &&
            image != null &&
            !image.contains(event.localPosition)
        ? event
        : null;
  }

  void _up(PointerEvent event) {
    _contacts--;
    final start = _blankTap;
    _blankTap = null;
    // ExtendedImage's double-tap recognizer covers the letterbox as well.
    if (start != null &&
        event is PointerUpEvent &&
        event.pointer == start.pointer &&
        event.timeStamp - start.timeStamp < kLongPressTimeout &&
        (event.position - start.position).distance < kTouchSlop &&
        widget.current) {
      widget.close();
    }
  }

  @override
  void initState() {
    super.initState();
    _zoom.addListener(() {
      _gesture.currentState?.handleDoubleTap(
        scale: _scale!.value,
        doubleTapPosition: _anchor,
      );
    });
  }

  @override
  void dispose() {
    _zoom.dispose();
    super.dispose();
  }

  void _doubleTap(ext.ExtendedImageGestureState state) {
    final start = state.gestureDetails?.totalScale ?? 1;
    _anchor = state.pointerDownPosition;
    _scale = _zoom
        .drive(CurveTween(curve: Curves.easeOutCubic))
        .drive(Tween(begin: start, end: start > 1.01 ? 1.0 : 2.5));
    _zoom.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final tag = widget.tag;
    if (tag == null || MediaQuery.disableAnimationsOf(context)) {
      return _photo();
    }
    return HeroMode(
      enabled: widget.current,
      child: Hero(
        tag: tag,
        curve: Curves.easeOutCubic,
        createRectTween: (a, b) => RectTween(begin: a, end: b),
        flightShuttleBuilder: (_, animation, direction, _, _) {
          // The Hero bounds already include the drag transform. Zoom and pan
          // are painted within those bounds by ExtendedImage.
          final view = direction == HeroFlightDirection.pop ? _view : null;
          final fitted = view?.rawDestinationRect;
          final current = view?.destinationRect;
          final viewport = view?.layoutRect;
          var scale = 1.0;
          var shift = Offset.zero;
          if (fitted != null &&
              current != null &&
              viewport != null &&
              !fitted.isEmpty &&
              !viewport.isEmpty) {
            scale = current.width / fitted.width;
            final delta = current.center - fitted.center;
            shift = Offset(
              delta.dx / viewport.width,
              delta.dy / viewport.height,
            );
          }
          return AnimatedBuilder(
            animation: animation,
            child: Image.memory(
              widget.bytes,
              fit: BoxFit.contain,
              filterQuality: FilterQuality.medium,
            ),
            builder: (_, image) {
              final t = animation.value;
              return ClipRRect(
                borderRadius: BorderRadius.circular(6 * (1 - t)),
                child: FractionalTranslation(
                  translation: shift * t,
                  child: Transform.scale(
                    scale: 1 + (scale - 1) * t,
                    child: image,
                  ),
                ),
              );
            },
          );
        },
        child: _photo(),
      ),
    );
  }

  Widget _photo() => LayoutBuilder(
    builder: (context, box) => Listener(
      onPointerDown: _down,
      onPointerMove: (event) {
        final start = _blankTap;
        if (start != null &&
            (event.position - start.position).distance >= kTouchSlop) {
          _blankTap = null;
        }
      },
      onPointerUp: _up,
      onPointerCancel: _up,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.close,
        onLongPress: widget.save,
        child: ext.ExtendedImage(
          image: ResizeImage.resizeIfNeeded(
            widget.tag != null
                ? null
                : math.min(
                    4096,
                    (box.maxWidth * MediaQuery.devicePixelRatioOf(context) * 2)
                        .round(),
                  ),
            null,
            MemoryImage(widget.bytes),
          ),
          width: box.maxWidth,
          height: box.maxHeight,
          extendedImageGestureKey: _gesture,
          mode: ext.ExtendedImageMode.gesture,
          enableSlideOutPage: true,
          fit: BoxFit.contain,
          filterQuality: FilterQuality.medium,
          onDoubleTap: _doubleTap,
          initGestureConfigHandler: (_) => ext.GestureConfig(
            gestureDetailsIsChanged: (details) => _view = details,
            minScale: 1,
            maxScale: 8,
            inPageView: true,
            hitTestBehavior: HitTestBehavior.opaque,
          ),
          loadStateChanged: (state) =>
              state.extendedImageLoadState == ext.LoadState.failed
              ? const Center(
                  child: Text(
                    '图片格式无法显示',
                    style: TextStyle(color: Colors.white),
                  ),
                )
              : null,
        ),
      ),
    ),
  );
}

class _GalleryEdgeButton extends StatefulWidget {
  const _GalleryEdgeButton({required this.previous, required this.onPressed});
  final bool previous;
  final VoidCallback onPressed;
  @override
  State<_GalleryEdgeButton> createState() => _GalleryEdgeButtonState();
}

class _GalleryEdgeButtonState extends State<_GalleryEdgeButton> {
  bool _hovered = false;
  @override
  Widget build(BuildContext context) => MouseRegion(
    onEnter: (_) => setState(() => _hovered = true),
    onExit: (_) => setState(() => _hovered = false),
    child: Tooltip(
      message: widget.previous ? '上一张' : '下一张',
      child: Material(
        color: Colors.black.withValues(alpha: _hovered ? .55 : .32),
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: widget.onPressed,
          child: SizedBox(
            width: 52,
            height: 52,
            child: Icon(
              widget.previous ? Icons.chevron_left : Icons.chevron_right,
              color: Colors.white,
              size: 32,
            ),
          ),
        ),
      ),
    ),
  );
}

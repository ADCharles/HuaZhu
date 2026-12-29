import 'package:flutter/services.dart';
import 'package:flutter/material.dart';

class EcjtuImageCache {
  static final _memory = <String, Uint8List>{};

  static Future<Uint8List> read(String url) async {
    if (!url.startsWith('assets/') || url.contains('..')) {
      throw ArgumentError.value(url, 'url');
    }
    if (_memory[url] case final bytes?) return bytes;
    final data = await rootBundle.load(url);
    return _memory[url] = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  }

  static void clear() => _memory.clear();
}

class EcjtuCachedImage extends StatefulWidget {
  const EcjtuCachedImage({super.key, required this.url, this.height = 220});
  final String url;
  final double height;
  @override
  State<EcjtuCachedImage> createState() => _EcjtuCachedImageState();
}

class _EcjtuCachedImageState extends State<EcjtuCachedImage> {
  late Future<Uint8List> _bytes = EcjtuImageCache.read(widget.url);
  @override
  void didUpdateWidget(EcjtuCachedImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) _bytes = EcjtuImageCache.read(widget.url);
  }

  @override
  Widget build(BuildContext context) {
    final cacheWidth = (MediaQuery.sizeOf(context).width *
            MediaQuery.devicePixelRatioOf(context))
        .ceil()
        .clamp(1, 2048)
        .toInt();
    final bytes = EcjtuImageCache._memory[widget.url];
    if (bytes != null) {
      return SizedBox(
        height: widget.height,
        child: Image.memory(bytes, fit: BoxFit.contain, gaplessPlayback: true,
            cacheWidth: cacheWidth, errorBuilder: (_, _, _) => const Text('图片格式无法显示')),
      );
    }
    return SizedBox(
      height: widget.height,
      child: FutureBuilder<Uint8List>(
        future: _bytes,
        builder: (context, data) {
          if (data.hasError) return const Center(child: Text('图片暂时无法读取'));
          if (!data.hasData) {
            return const Center(
              child: CircularProgressIndicator(strokeWidth: 2),
            );
          }
          return Image.memory(
            data.data!,
            fit: BoxFit.contain,
            cacheWidth: cacheWidth,
            errorBuilder: (_, _, _) => const Text('图片格式无法显示'),
          );
        },
      ),
    );
  }
}

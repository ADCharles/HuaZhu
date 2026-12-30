import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:flutter/material.dart';
import '../data/ai_network_attribution.dart';

class EcjtuImageCache {
  static AiNetworkAttribution? aiNetwork;
  static final _memory = <String, Uint8List>{};
  static final _pending = <String, Future<Uint8List>>{};
  static int _memoryBytes = 0;
  static int _generation = 0;
  static Timer? _trimTimer;
  static Future<void> _disk = Future<void>.value();
  static Future<void> _clearing = Future<void>.value();

  static Future<void> _enqueue(Future<void> Function() operation) {
    final next = _disk.then((_) => operation());
    _disk = next.catchError((Object _) {});
    return next;
  }

  static Future<void> clear() {
    _generation++;
    _trimTimer?.cancel();
    _trimTimer = null;
    _memory.clear();
    _memoryBytes = 0;
    _pending.clear();
    final removal = _enqueue(() async {
      final dir = await directory();
      await for (final file in dir.list(followLinks: false)) {
        if (file is File && file.path.endsWith('.image')) await file.delete();
      }
    });
    _clearing = _disk;
    return removal;
  }
  static Future<Directory> directory() async {
    final root = await getApplicationCacheDirectory();
    final dir = Directory('${root.path}${Platform.pathSeparator}images');
    await dir.create(recursive: true);
    return dir;
  }

  static Future<File> fileFor(String url) async => File(
    '${(await directory()).path}${Platform.pathSeparator}${sha256.convert(utf8.encode(url))}.image',
  );
  static Future<Uint8List> read(String url) async {
    final memory = _memory[url];
    if (memory != null) return memory;
    final existing = _pending[url];
    if (existing != null) return existing;
    final attribution = aiNetwork;
    final generation = _generation;
    final task = attribution == null
        ? _read(url, generation)
        : attribution.protect(() => _read(url, generation), feature: 'notice_assets');
    _pending[url] = task;
    try {
      final bytes = await task;
      if (generation != _generation) return bytes;
      _memory[url] = bytes;
      _memoryBytes += bytes.length;
      while (_memoryBytes > 64 * 1024 * 1024 && _memory.length > 1) {
        _memoryBytes -= _memory.remove(_memory.keys.first)!.length;
      }
      return bytes;
    } finally {
      if (identical(_pending[url], task)) _pending.remove(url);
    }
  }

  static Future<Uint8List> _read(String url, int generation) async {
    await _clearing;
    final file = await fileFor(url);
    try {
      if (await file.exists()) {
        final bytes = await file.readAsBytes();
        if (bytes.isNotEmpty) return bytes;
      }
    } on FileSystemException {
      // A concurrent trim can evict this file between exists and read.
    }
    final uri = Uri.parse(url);
    if (uri.scheme != 'http' && uri.scheme != 'https')
      throw StateError('图片地址无效');
    final client = http.Client();
    try {
      var target = uri;
      late http.StreamedResponse response;
      for (var count = 0; count <= 8; count++) {
        await aiNetwork?.beforeRequest('notice_assets');
        response = await client
            .send(http.Request('GET', target)..followRedirects = false)
            .timeout(const Duration(seconds: 20));
        final location = response.headers['location'];
        if (response.statusCode < 300 ||
            response.statusCode >= 400 ||
            location == null)
          break;
        await response.stream.drain<void>();
        if (count == 8) throw StateError('图片重定向过多');
        target = target.resolve(location);
        if (!{'http', 'https'}.contains(target.scheme))
          throw StateError('图片地址无效');
      }
      if (response.statusCode != 200) throw StateError('图片暂时无法读取');
      final builder = BytesBuilder(copy: false);
      var length = 0;
      await for (final chunk in response.stream.timeout(
        const Duration(seconds: 20),
      )) {
        length += chunk.length;
        if (length > 20 * 1024 * 1024) throw StateError('图片过大');
        builder.add(chunk);
      }
      final bytes = builder.takeBytes();
      if (bytes.isEmpty) throw StateError('图片为空');
      unawaited(_enqueue(() async {
        if (generation != _generation) return;
        await file.writeAsBytes(bytes, flush: true);
        if (generation != _generation) return;
        _trimTimer ??= Timer(const Duration(seconds: 3), () {
          _trimTimer = null;
          unawaited(_enqueue(() => _trim(file.parent)));
        });
      }));
      return bytes;
    } finally {
      client.close();
    }
  }

  static Future<void> _trim(Directory dir) async {
    final files = <({File file, FileStat stat})>[];
    await for (final entity in dir.list(followLinks: false)) {
      if (entity is File && entity.path.endsWith('.image'))
        files.add((file: entity, stat: await entity.stat()));
    }
    files.sort((a, b) => a.stat.modified.compareTo(b.stat.modified));
    var size = files.fold<int>(0, (total, item) => total + item.stat.size);
    for (final item in files) {
      if (size <= 128 * 1024 * 1024) break;
      await item.file.delete();
      size -= item.stat.size;
    }
  }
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
    if (bytes != null)
      return SizedBox(
        height: widget.height,
        child: Image.memory(bytes, fit: BoxFit.contain, gaplessPlayback: true,
            cacheWidth: cacheWidth, errorBuilder: (_, _, _) => const Text('图片格式无法显示')),
      );
    return SizedBox(
      height: widget.height,
      child: FutureBuilder<Uint8List>(
        future: _bytes,
        builder: (context, data) {
          if (data.hasError) return const Center(child: Text('图片暂时无法读取'));
          if (!data.hasData)
            return const Center(
              child: CircularProgressIndicator(strokeWidth: 2),
            );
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

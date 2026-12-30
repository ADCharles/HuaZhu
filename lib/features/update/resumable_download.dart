import 'dart:async';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'update_models.dart';

Future<void> downloadVerifiedFile({
  required File destination,
  required int size,
  required String sha256,
  required Future<http.StreamedResponse> Function(int offset) primary,
  Future<http.StreamedResponse> Function(int offset)? mirror,
  required void Function(double) onProgress,
  Duration idleTimeout = const Duration(seconds: 30),
}) async {
  final hash = sha256.toLowerCase();
  if (size <= 0 || !RegExp(r'^[0-9a-f]{64}$').hasMatch(hash)) {
    throw const UpdateFailure('更新包校验信息不完整');
  }
  final part = File('${destination.path}.$hash.part');
  var source = primary;
  var fallback = mirror;
  var reported = 0;
  void progress(int received) {
    if (reported == received) return;
    reported = received;
    onProgress(received / size);
  }

  Future<bool> verified() async {
    if (await verifyUpdateFile(part.path, hash, size: size)) return true;
    await part.delete();
    return false;
  }

  while (true) {
    var offset = await _partialLength(part, destination);
    if (offset >= size) {
      // A previous run may have stopped between closing the file and renaming it.
      if (await verified()) break;
      offset = 0;
    }
    progress(offset);
    try {
      final response = await source(offset);
      await _receive(response, part, offset, size, progress, idleTimeout);
      if (await verified()) break;
      // A resumed file can have a bad prefix even when the last source is good.
      if (response.statusCode == 206 && fallback == null) continue;
      throw const UpdateFailure('更新包校验失败，请重新下载');
    } on Exception catch (error) {
      if (fallback == null || !_canSwitchSource(error)) rethrow;
      source = fallback;
      fallback = null;
    }
  }
  await part.rename(destination.path);
  onProgress(1);
}

Future<int> _partialLength(File part, File destination) async {
  final type = await FileSystemEntity.type(part.path, followLinks: false);
  if (type == FileSystemEntityType.notFound) return 0;
  if (type != FileSystemEntityType.file ||
      (await destination.exists() &&
          await FileSystemEntity.identical(part.path, destination.path))) {
    throw const UpdateFailure('更新缓存文件无效');
  }
  return part.length();
}

bool _canSwitchSource(Exception error) => switch (error) {
  UpdateFailure() => !error.needsAuthorization,
  http.RequestAbortedException() => false,
  http.ClientException() ||
  TimeoutException() ||
  SocketException() ||
  HttpException() ||
  TlsException() => true,
  _ => false,
};

const _badLength = UpdateFailure('更新包大小不一致');
const _badRange = UpdateFailure('更新包下载范围无效');

int _responseStart(http.StreamedResponse response, int offset, int size) {
  String? header(String name) {
    final matches = response.headers.entries.where(
      (entry) => entry.key.toLowerCase() == name,
    );
    if (matches.length > 1) throw const UpdateFailure('更新服务响应无效');
    return matches.firstOrNull?.value;
  }

  final range = header('content-range');
  final int start;
  if (response.statusCode == 200) {
    if (range != null) throw _badRange;
    start = 0;
  } else if (response.statusCode == 206) {
    if (offset == 0 ||
        range?.toLowerCase() != 'bytes $offset-${size - 1}/$size') {
      throw _badRange;
    }
    start = offset;
  } else {
    throw UpdateFailure('更新服务暂不可用（${response.statusCode}）');
  }

  final expected = size - start;
  final length = header('content-length');
  if ((response.contentLength != null && response.contentLength != expected) ||
      (length != null &&
          (!RegExp(r'^[0-9]+$').hasMatch(length) ||
              int.tryParse(length) != expected))) {
    throw _badLength;
  }
  return start;
}

Future<void> _receive(
  http.StreamedResponse response,
  File part,
  int offset,
  int size,
  void Function(int) progress,
  Duration idleTimeout,
) async {
  final int start;
  try {
    start = _responseStart(response, offset, size);
  } on UpdateFailure {
    response.stream.listen(null).cancel().ignore();
    rethrow;
  }

  final chunks = StreamIterator(
    response.stream.where((data) => data.isNotEmpty),
  );
  RandomAccessFile? output;
  var received = start;
  try {
    while (await chunks.moveNext().timeout(idleTimeout)) {
      final data = chunks.current;
      if (data.length > size - received) {
        // A late extra chunk must not leave a seemingly complete file on disk.
        await output?.truncate(start);
        throw _badLength;
      }
      output ??= await part.open(
        mode: start == 0 ? FileMode.writeOnly : FileMode.writeOnlyAppend,
      );
      await output.writeFrom(data);
      received += data.length;
      if (received < size) progress(received);
    }
    if (received != size) throw _badLength;
    await output?.flush();
  } finally {
    // Some producers cannot finish cancellation until their pending read ends.
    chunks.cancel().ignore();
    await output?.close();
  }
}

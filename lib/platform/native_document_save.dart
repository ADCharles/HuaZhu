import 'dart:io';
import 'package:flutter/foundation.dart';
import 'dart:typed_data';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

Future<String?> saveNativeDocument(
  Uint8List bytes,
  String fileName, {
  String? mimeType,
  List<XTypeGroup> acceptedTypeGroups = const [],
}) async {
  final name = fileName.split(RegExp(r'[/\\]')).last;
  final contentType =
      mimeType ??
      switch (name.split('.').last.toLowerCase()) {
        'pdf' => 'application/pdf',
        'csv' => 'text/csv',
        'zip' => 'application/zip',
        'doc' => 'application/msword',
        'ppt' => 'application/vnd.ms-powerpoint',
        'pptx' => 'application/vnd.openxmlformats-officedocument.presentationml.presentation',
        'rar' => 'application/vnd.rar',
        '7z' => 'application/x-7z-compressed',
        'docx' =>
          'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
        'xls' => 'application/vnd.ms-excel',
        'xlsx' =>
          'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
        'json' => 'application/json',
        'txt' || 'md' => 'text/plain',
        _ => 'application/octet-stream',
      };
  final platform = defaultTargetPlatform;
  if (platform == TargetPlatform.android || platform == TargetPlatform.iOS) {
    final channel = MethodChannel(
      platform == TargetPlatform.android
          ? 'ecjtu/android_files'
          : 'ecjtu/ios_files',
    );
    final args = {'name': name, 'mimeType': contentType};
    if (platform != TargetPlatform.android || bytes.length < 512 * 1024) {
      return channel.invokeMethod<String>('saveDocument', {...args, 'bytes': bytes});
    }
    // Keep large buffers out of the Android platform channel during the activity transition.
    final cache = await getTemporaryDirectory();
    final dir = await cache.createTemp('document-export-');
    final file = File('${dir.path}/content');
    try {
      await file.writeAsBytes(bytes);
      return await channel.invokeMethod<String>('saveDocument', {
        ...args, 'staged': p.basename(dir.path),
      });
    } finally {
      try {
        if (await file.exists()) await file.delete();
        await dir.delete();
      } on FileSystemException {
        // The system can evict cache files while the picker is open.
      }
    }
  }
  final location = await getSaveLocation(
    suggestedName: name,
    acceptedTypeGroups: acceptedTypeGroups,
  );
  if (location == null) return null;
  await XFile.fromData(
    bytes,
    name: name,
    mimeType: contentType,
  ).saveTo(location.path);
  return location.path;
}

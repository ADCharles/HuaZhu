import 'package:flutter/foundation.dart';
import 'dart:typed_data';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';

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
    return MethodChannel(
      platform == TargetPlatform.android
          ? 'ecjtu/android_files'
          : 'ecjtu/ios_files',
    ).invokeMethod<String>('saveDocument', {
      'bytes': bytes,
      'name': name,
      'mimeType': contentType,
    });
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

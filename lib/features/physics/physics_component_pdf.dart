import 'dart:typed_data';
import '../../platform/native_document_save.dart';

class PhysicsComponentPdf {
  static Future<bool> Function(Uint8List bytes, String name)? share;
  static Future<bool> sharePdf({
    required Uint8List bytes,
    required String filename,
  }) async => share != null
      ? await share!(bytes, filename)
      : await saveNativeDocument(
              bytes,
              filename,
              mimeType: 'application/pdf',
            ) !=
            null;
}

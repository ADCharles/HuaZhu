import 'dart:typed_data';
import '../../platform/native_document_save.dart';

Future<bool> saveDiaryPdf(Uint8List bytes, String date) async =>
    await saveNativeDocument(
      bytes,
      'diary-$date.pdf',
      mimeType: 'application/pdf',
    ) !=
    null;

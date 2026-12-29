import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';

import 'package:ffi/ffi.dart';
import 'package:win32/win32.dart';

Future<List<String>> windowsFontFamilies() async {
  if (!Platform.isWindows) return const [];
  return Isolate.run(_readFamilies);
}

List<String> _readFamilies() {
  final names = <String>{};
  final dc = CreateCompatibleDC(0);
  if (dc == 0) throw StateError('CreateCompatibleDC failed');
  try {
    final filter = calloc<LOGFONT>();
    try {
      filter.ref.lfCharSet = DEFAULT_CHARSET;
      // EnumFontFamiliesEx calls back synchronously, once per charset/style.
      final callback = NativeCallable<FONTENUMPROC>.isolateLocal((
        Pointer<LOGFONT> font,
        Pointer<TEXTMETRIC> metrics,
        int type,
        int data,
      ) {
        final name = font.ref.lfFaceName.trim();
        if (font.ref.lfCharSet != SYMBOL_CHARSET &&
            name.isNotEmpty &&
            !name.startsWith('@') &&
            !name.contains('Icons') &&
            name != 'Segoe MDL2 Assets') {
          names.add(name);
        }
        return 1;
      }, exceptionalReturn: 0);
      try {
        EnumFontFamiliesEx(dc, filter, callback.nativeFunction, 0, 0);
      } finally {
        callback.close();
      }
    } finally {
      calloc.free(filter);
    }
  } finally {
    DeleteDC(dc);
  }
  return names.toList()
    ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
}

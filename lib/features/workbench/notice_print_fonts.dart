import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';

import 'package:ffi/ffi.dart';
import 'package:win32/win32.dart';

Future<List<String>> noticeFontFamilies() async {
  if (!Platform.isWindows) return const [];
  try {
    return await Isolate.run(_installed);
  } catch (_) {
    return const [];
  }
}

List<String> _installed() {
  final families = <String>{};
  final dc = GetDC(0);
  if (dc == 0) return const [];
  final query = calloc<LOGFONT>()..ref.lfCharSet = DEFAULT_CHARSET;
  final callback = NativeCallable<FONTENUMPROC>.isolateLocal((
    Pointer<LOGFONT> font,
    Pointer<TEXTMETRIC> metric,
    int type,
    int param,
  ) {
    final name = font.ref.lfFaceName;
    if (!name.startsWith('@') &&
        RegExp(
          r'仿宋|小标宋|小標宋|楷体|楷體|fang[-_ ]?song|xiaobiao[-_ ]?song|kaiti',
          caseSensitive: false,
        ).hasMatch(name)) {
      families.add(name);
    }
    return 1;
  }, exceptionalReturn: 0);
  try {
    EnumFontFamiliesEx(dc, query, callback.nativeFunction, 0, 0);
    return families.toList();
  } finally {
    callback.close();
    calloc.free(query);
    ReleaseDC(0, dc);
  }
}

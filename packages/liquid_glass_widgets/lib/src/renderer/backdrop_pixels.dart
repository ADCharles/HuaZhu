import 'dart:typed_data';

import 'package:flutter/foundation.dart' show listEquals;

/// Compares every RGBA channel without copying the readback buffer.
bool equalBackdropPixels(Uint8List? previous, Uint8List current) {
  if (previous == null || previous.length != current.length) return false;
  if (identical(previous, current)) return true;
  if ((previous.offsetInBytes | current.offsetInBytes | current.length) & 3 !=
      0) {
    return listEquals(previous, current);
  }

  final a = Uint32List.sublistView(previous);
  final b = Uint32List.sublistView(current);
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

import 'dart:typed_data';
import 'dart:ui' as ui;

typedef MobileWebContrast = ({bool dark, bool mixed});

typedef MobileWebSample = ({
  ui.Color? top,
  ui.Color? bottom,
  MobileWebPixels? pixels,
});

Future<MobileWebSample> resolveMobileWebSample(
  MobileWebPixels? pixels,
  Future<Object?> Function() readBackground, {
  bool backdropOnly = false,
}) async {
  late final hasColor = pixels?.hasVisibleColor ?? false;
  if (backdropOnly && hasColor) {
    return (top: null, bottom: null, pixels: pixels);
  }
  final top = pixels?.edge(top: true);
  final bottom = pixels?.edge(top: false);
  const black = ui.Color(0xff000000);
  final blank =
      pixels != null &&
      (top == null || top == black) &&
      (bottom == null || bottom == black) &&
      !hasColor;
  if (backdropOnly && (top == null || bottom == null)) {
    return (top: null, bottom: null, pixels: null);
  }
  if (!blank && top != null && bottom != null) {
    return (top: top, bottom: bottom, pixels: pixels);
  }

  ui.Color? opaque(Object? value) =>
      value is int && value >= 0 && value <= 0xffffff
      ? ui.Color(0xff000000 | value)
      : null;
  final (cssTop, cssBottom) = switch (await readBackground()) {
    [final upper, final lower] => (opaque(upper), opaque(lower)),
    _ => (null, null),
  };
  // Never publish a cleared bitmap as an overlay backdrop.
  if (blank &&
      (top != black ||
          bottom != black ||
          cssTop != black ||
          cssBottom != black)) {
    return (top: cssTop, bottom: cssBottom, pixels: null);
  }
  return (top: top ?? cssTop, bottom: bottom ?? cssBottom, pixels: pixels);
}

class MobileWebPixels {
  MobileWebPixels._(this.width, this.height, this.rowBytes, this.bytes);

  final int width, height, rowBytes;
  final Uint8List bytes;

  static MobileWebPixels? fromMap(Map<String, Object?>? frame) {
    if (frame case {
      'width': final int w,
      'height': final int h,
      'rowBytes': final int stride,
      'bytes': final Uint8List rgba,
    } when w > 0 && h > 0 && stride >= 4 * w && rgba.length == stride * h) {
      return MobileWebPixels._(w, h, stride, rgba);
    }
    return null;
  }

  // A cleared surface and a genuinely dark page can have identical edge votes.
  bool get hasVisibleColor {
    for (var y = 0; y < height; y++) {
      final start = y * rowBytes;
      final end = start + width * 4;
      for (var i = start; i < end; i += 4) {
        if (bytes[i + 3] != 0 &&
            (bytes[i] | bytes[i + 1] | bytes[i + 2]) != 0) {
          return true;
        }
      }
    }
    return false;
  }

  MobileWebContrast? get menuContrast {
    var dark = 0, total = 0, shadows = 0, lights = 0;
    for (var row = 1; row <= 7; row++) {
      final y = ((height - 1) * row ~/ 10) * rowBytes;
      for (var col = 8; col < 20; col++) {
        final i = y + 4 * ((width - 1) * col ~/ 20);
        if (bytes[i + 3] < 240) continue;
        final brightness = 54 * bytes[i] + 183 * bytes[i + 1] + 19 * bytes[i + 2];
        if (brightness < 128 * 256) dark++;
        if (brightness < 64 * 256) shadows++;
        if (brightness > 192 * 256) lights++;
        total++;
      }
    }
    if (total == 0) return null;
    return (dark: dark * 2 > total, mixed: shadows * 5 >= total && lights * 5 >= total);
  }

  ui.Color? edge({required bool top}) {
    final samples = <(double, ui.Color)>[];
    int? previous;
    for (final row in const [.005, .018, .036]) {
      final y = ((height - 1) * (top ? row : 1 - row)).round();
      for (var i = 1; i < 20; i++) {
        final index = y * rowBytes + 4 * ((width - 1) * i ~/ 20);
        if (bytes[index + 3] < 240) continue;
        final rgb =
            bytes[index] << 16 | bytes[index + 1] << 8 | bytes[index + 2];
        if (rgb == previous) {
          samples.add(samples.last);
        } else {
          final color = ui.Color(0xff000000 | rgb);
          samples.add((color.computeLuminance(), color));
          previous = rgb;
        }
      }
    }
    if (samples.isEmpty) return null;
    samples.sort((a, b) => a.$1.compareTo(b.$1));
    return samples[samples.length ~/ 2].$2;
  }

  Future<ui.Image> toImage() async {
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    try {
      final descriptor = ui.ImageDescriptor.raw(
        buffer,
        width: width,
        height: height,
        rowBytes: rowBytes,
        pixelFormat: ui.PixelFormat.rgba8888,
      );
      try {
        final codec = await descriptor.instantiateCodec();
        try {
          return (await codec.getNextFrame()).image;
        } finally {
          codec.dispose();
        }
      } finally {
        descriptor.dispose();
      }
    } finally {
      buffer.dispose();
    }
  }
}

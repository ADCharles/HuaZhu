import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show ThemeExtension;

import 'source_han_fonts.dart';

@immutable
class DisplayFont extends ThemeExtension<DisplayFont> {
  const DisplayFont({
    required this.family,
    required this.label,
    required this.storageValue,
  });

  /// Null delegates glyph selection to the platform.
  final String? family;
  final String label;
  final String storageValue;

  @override
  DisplayFont copyWith({String? label}) => DisplayFont(
    family: family,
    label: label ?? this.label,
    storageValue: storageValue,
  );

  @override
  DisplayFont lerp(DisplayFont? other, double t) =>
      other != null && t >= 0.5 ? other : this;

  @override
  bool operator ==(Object other) =>
      other is DisplayFont &&
      family == other.family &&
      label == other.label &&
      storageValue == other.storageValue;

  @override
  int get hashCode => Object.hash(family, label, storageValue);
}

/// Keep the built-in choices unchanged, including builds without Source Han.
List<String> displayFontFallback(String? family) {
  if (family == null) return const [];
  if (family == 'SourceHanSansCN') return const ['Microsoft YaHei'];
  if (family == 'Microsoft YaHei' && bundleSourceHan) {
    return const ['SourceHanSansCN'];
  }
  final platform = defaultTargetPlatform;
  return [
    if (platform == TargetPlatform.iOS)
      'PingFang SC'
    else if (bundleSourceHan)
      'SourceHanSansCN',
    if (platform == TargetPlatform.windows) 'Microsoft YaHei',
    'NotoSansSC',
    if (platform == TargetPlatform.windows) ...[
      'Segoe UI Emoji',
      'Segoe UI Symbol',
    ],
    if (platform == TargetPlatform.android) 'Noto Color Emoji',
    if (platform == TargetPlatform.iOS) 'Apple Color Emoji',
  ]..remove(family);
}

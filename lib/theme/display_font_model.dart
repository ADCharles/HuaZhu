import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show ThemeExtension;

@immutable
class DisplayFont extends ThemeExtension<DisplayFont> {
  const DisplayFont({
    required this.family,
    required this.label,
    required this.storageValue,
  });

  static const system = DisplayFont(
    family: null,
    label: '系统默认',
    storageValue: 'system',
  );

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

List<String> displayFontFallback(String? family) {
  const defaults = ['Microsoft YaHei UI', 'PingFang SC', 'Noto Sans CJK SC'];
  if (family == null) return defaults;
  return [
    ...defaults,
    if (defaultTargetPlatform == TargetPlatform.windows) ...[
      'Segoe UI Emoji',
      'Segoe UI Symbol',
    ],
    if (defaultTargetPlatform == TargetPlatform.android) 'Noto Color Emoji',
    if (defaultTargetPlatform == TargetPlatform.iOS) 'Apple Color Emoji',
  ]..remove(family);
}

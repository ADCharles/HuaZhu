import 'package:flutter/services.dart';

/// 调用原生 iOS UIMenu。iOS 26 上由系统提供液态玻璃菜单，iOS 16 为
/// 经典上下文菜单；不可用时抛出 MissingPluginException 供调用方降级。
abstract final class IosSystemMenu {
  static const _channel = MethodChannel('ecjtu/ios_menu');

  static Future<int?> show({
    required List<String> items,
    required int selected,
    required Rect rect,
    required bool dark,
    required int accent,
  }) => _channel.invokeMethod<int>('show', {
    'items': items,
    'selected': selected,
    'x': rect.left,
    'y': rect.top,
    'width': rect.width,
    'height': rect.height,
    'dark': dark,
    'accent': accent,
  });
}

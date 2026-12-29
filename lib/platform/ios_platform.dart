import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../app/app_edition.dart';
import '../widgets/ecjtu_text_field.dart';

class IosPlatformInfo {
  const IosPlatformInfo({
    this.systemVersion = '',
    this.sdkVersion = '',
    this.version = '',
    this.build = '',
    this.keychainGroup = '',
    this.legacyKeychainGroup = '',
    this.nativeTabs = false,
    this.isPad = false,
  });
  factory IosPlatformInfo.fromMap(Map<Object?, Object?> value) =>
      IosPlatformInfo(
        systemVersion: value['systemVersion'] as String? ?? '',
        sdkVersion: value['sdkVersion'] as String? ?? '',
        version: value['version'] as String? ?? '',
        build: value['build'] as String? ?? '',
        keychainGroup: value['keychainGroup'] as String? ?? '',
        legacyKeychainGroup: value['legacyKeychainGroup'] as String? ?? '',
        nativeTabs: value['nativeTabs'] == true,
        isPad: value['isPad'] == true,
      );
  final String systemVersion, sdkVersion, version, build;
  final String keychainGroup, legacyKeychainGroup;
  final bool nativeTabs, isPad;
}

class IosPlatform {
  static const channel = MethodChannel('ecjtu/ios_platform');
  static IosPlatformInfo info = const IosPlatformInfo();
  static final keyboardAccessoryHeight = ValueNotifier<double>(0);
  static final nativeTabBarHeight = ValueNotifier<double?>(null);
  static String? _appearance;

  static Future<ui.Image?> captureSurface(Rect rect) async {
    if (defaultTargetPlatform != TargetPlatform.iOS || rect.isEmpty) {
      return null;
    }
    try {
      final pixels = await channel.invokeMapMethod<String, dynamic>(
        'captureSurface',
        {
          'x': rect.left,
          'y': rect.top,
          'width': rect.width,
          'height': rect.height,
        },
      );
      if (pixels == null) return null;
      final buffer = await ui.ImmutableBuffer.fromUint8List(
        pixels['bytes'] as Uint8List,
      );
      final descriptor = ui.ImageDescriptor.raw(
        buffer,
        width: pixels['width'] as int,
        height: pixels['height'] as int,
        rowBytes: pixels['rowBytes'] as int,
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
        buffer.dispose();
      }
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  static Future<void> finishStartup() async {
    try {
      await channel.invokeMethod<void>('finishStartup');
    } on MissingPluginException {
      // The installed iOS host owns the launch cover.
    }
  }

  static Future<void> setAppearance(String mode) async {
    if (defaultTargetPlatform != TargetPlatform.iOS || _appearance == mode) {
      return;
    }
    try {
      await channel.invokeMethod<void>('setAppearance', mode);
      _appearance = mode;
    } on MissingPluginException {
      // Native appearance is optional outside the installed application.
    } on PlatformException {
      // Flutter still applies the saved theme if the window is unavailable.
    }
  }

  static Future<void> setKeyboardAppearance({
    required bool dark,
    required Color accent,
  }) async {
    if (defaultTargetPlatform != TargetPlatform.iOS) return;
    try {
      await channel.invokeMethod<void>('setKeyboardAppearance', {
        'dark': dark,
        'accent': accent.toARGB32(),
      });
    } on MissingPluginException {
      // The Flutter-only harness does not install the native input accessory.
    } on PlatformException {
      // A native appearance failure must not interrupt text entry.
    }
  }

  static final headerSafeInsets = ValueNotifier<EdgeInsets>(EdgeInsets.zero);

  // The host checks both the runtime and the linked SDK before enabling this.
  static bool get usesSystemGlass =>
      defaultTargetPlatform == TargetPlatform.iOS && info.nativeTabs;

  static bool get usesNativeTabs => usesSystemGlass;

  static void moveEditingFocus({required bool forward}) {
    final current = FocusManager.instance.primaryFocus;
    final context = current?.context;
    if (current == null || context == null) return;
    final nodes = FocusScope.of(context).traversalDescendants.where((node) {
      final editor = node.context
          ?.findAncestorWidgetOfExactType<EditableText>();
      final native = node.context
          ?.findAncestorWidgetOfExactType<EcjtuTextField>();
      return node.canRequestFocus &&
          !node.skipTraversal &&
          (editor != null && !editor.readOnly ||
              native != null && !native.readOnly);
    }).toList();
    if (nodes.length < 2 || !nodes.contains(current)) return;
    final ordered = _IosEditingTraversal().ordered(nodes, current);
    final index = ordered.indexOf(current);
    ordered[(index + (forward ? 1 : ordered.length - 1)) % ordered.length]
        .requestFocus();
  }

  static Future<void> initialize() async {
    if (defaultTargetPlatform != TargetPlatform.iOS) return;
    channel.setMethodCallHandler((call) async {
      if (call.method == 'keyboardAccessoryHeight' && call.arguments is num) {
        final height = (call.arguments as num).toDouble();
        if (height.isFinite && height >= 0 && height <= 120) {
          keyboardAccessoryHeight.value = height;
        }
      } else if (call.method == 'headerSafeInsets' && call.arguments is Map) {
        final values = call.arguments as Map;
        headerSafeInsets.value = EdgeInsets.only(
          left: (values['left'] as num?)?.toDouble() ?? 0,
          right: (values['right'] as num?)?.toDouble() ?? 0,
        );
      } else if (call.method == 'keyboardFocus' && call.arguments is bool) {
        moveEditingFocus(forward: call.arguments == true);
      } else if (call.method == 'keyboardDismissed') {
        FocusManager.instance.primaryFocus?.unfocus();
        await SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
      }
    });
    try {
      final values = await channel.invokeMapMethod<Object?, Object?>('getInfo');
      if (values == null) return;
      info = IosPlatformInfo.fromMap(values);
      if (info.version.isNotEmpty && info.build.isNotEmpty) {
        AppEdition.versionLabel = '${info.version}+${info.build}';
      }
    } on MissingPluginException {
      info = const IosPlatformInfo();
    } on PlatformException {
      info = const IosPlatformInfo();
    }
  }
}

class _IosEditingTraversal extends ReadingOrderTraversalPolicy {
  List<FocusNode> ordered(List<FocusNode> nodes, FocusNode current) =>
      sortDescendants(nodes, current).toList();
}

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

class ViewportTextureController implements AndroidViewController {
  ViewportTextureController(this.view, this.moving);
  final AndroidViewController view;
  final bool Function() moving;

  @override
  Future<void> setOffset(Offset offset) async {
    // Flutter already positions the texture. RenderAndroidView reports the
    // settled offset again after the last frame of the transition.
    if (!moving() ||
        view.requiresViewComposition ||
        WidgetsBinding.instance.semanticsEnabled) {
      await view.setOffset(offset);
    }
  }

  @override
  int get viewId => view.viewId;
  @override
  int? get textureId => view.textureId;
  @override
  bool get requiresViewComposition => view.requiresViewComposition;
  @override
  bool get isCreated => view.isCreated;
  @override
  bool get awaitingCreation => view.awaitingCreation;
  @override
  Future<void> create({Size? size, Offset? position}) {
    _initialSize = size;
    return view.create(size: size, position: position);
  }

  Size? _initialSize;
  @override
  Future<Size> setSize(Size size) {
    final initial = _initialSize;
    _initialSize = null;
    // PlatformViewLink creates with the placeholder size before the
    // texture's first performResize. Later resizes can change buffer size.
    return initial == size && !view.requiresViewComposition
        ? Future.value(size)
        : view.setSize(size);
  }

  @override
  Future<void> setLayoutDirection(TextDirection direction) =>
      view.setLayoutDirection(direction);
  @override
  Future<void> clearFocus() => view.clearFocus();
  @override
  Future<void> dispose() => view.dispose();
  @override
  PointTransformer get pointTransformer => view.pointTransformer;
  @override
  set pointTransformer(PointTransformer value) => view.pointTransformer = value;
  @override
  Future<void> dispatchPointerEvent(PointerEvent event) =>
      view.dispatchPointerEvent(event);
  @override
  Future<void> sendMotionEvent(AndroidMotionEvent event) =>
      view.sendMotionEvent(event);
  @override
  void addOnPlatformViewCreatedListener(PlatformViewCreatedCallback listener) =>
      view.addOnPlatformViewCreatedListener(listener);
  @override
  void removeOnPlatformViewCreatedListener(
          PlatformViewCreatedCallback listener) =>
      view.removeOnPlatformViewCreatedListener(listener);
  @override
  @visibleForTesting
  List<PlatformViewCreatedCallback> get createdCallbacks =>
      // ignore: invalid_use_of_visible_for_testing_member
      view.createdCallbacks;
}

/// Android draws the WebView between opaque Flutter toolbars. Keep the main
/// Flutter surface attached across the last platform view's removal. Swapping
/// via an ImageReader can expose an empty surface before Flutter draws again.
class DirectWebViewController extends ViewportTextureController {
  DirectWebViewController(super.view, super.moving) {
    if (_live.add(viewId) && _live.length == 1) {
      unawaited(_synchronize(false));
    }
  }

  // This switch belongs to the engine, not to an individual browser tab.
  static final _live = <int>{};

  static Future<void> _synchronize(bool enabled) async {
    try {
      await SystemChannels.platform_views.invokeMethod<void>(
        'synchronizeToNativeViewHierarchy',
        enabled,
      );
    } on MissingPluginException {
      // Older embeddings manage the render surface themselves.
    } on PlatformException {
      // The platform view may be detached together with the activity.
    }
  }

  @override
  Future<void> dispose() async {
    try {
      await super.dispose();
    } finally {
      if (_live.remove(viewId) && _live.isEmpty) {
        await _synchronize(true);
      }
    }
  }
}

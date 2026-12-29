import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/cupertino.dart';
import 'package:flutter/gestures.dart'
    show PointerEvent, PointerPanZoomStartEvent, PointerSignalEvent;
import 'package:flutter/material.dart' show Material, Theme;
import 'package:flutter/rendering.dart'
    show
        PipelineOwner,
        RenderBox,
        RenderRepaintBoundary,
        RenderView,
        ViewConfiguration;
import 'package:flutter/scheduler.dart' show Priority;
import 'package:liquid_glass_widgets/kyant_backdrop.dart' show BackdropSampling;
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart'
    show GlassAccessibilityData, GlassAccessibilityScope;

import '../features/settings/settings_models.dart'
    show CalendarSource, CalendarSourceDetails;
import '../features/settings/settings_rows.dart' show SettingsRow, SettingsSwitch;
import 'ecjtu_mobile_shell.dart' show EcjtuMobileCell;
import 'ecjtu_navigation.dart' show EcjtuSlidingSegments;
import 'mobile_chrome_button.dart' show MobileChromeButton;
import 'mobile_sheet_header.dart' show MobileSheetViewport;

class MobileSettingsEntryWarmUp {
  bool _pending = false;
  bool _ready = false;

  void schedule(OverlayState overlay, {required bool Function() canRun}) {
    if (_ready || _pending || !canRun()) return;
    _pending = true;
    final binding = WidgetsBinding.instance;
    var interrupted = false;
    void interrupt(PointerEvent event) {
      if (event.down ||
          event is PointerSignalEvent ||
          event is PointerPanZoomStartEvent) {
        interrupted = true;
      }
    }

    binding.pointerRouter.addGlobalRoute(interrupt);
    final task = binding.scheduleTask<void>(() {
      binding.pointerRouter.removeGlobalRoute(interrupt);
      _pending = false;
      if (interrupted ||
          !overlay.mounted ||
          binding.lifecycleState != AppLifecycleState.resumed ||
          !canRun()) {
        return;
      }
      final image = _render(overlay.context);
      _ready = true;
      unawaited(image.then((value) => value.dispose()).catchError(_report));
    }, Priority.idle);
    unawaited(task.catchError(_report));
  }

  static void _report(Object error, StackTrace stack) {
    FlutterError.reportError(FlutterErrorDetails(exception: error, stack: stack));
  }

  static Future<ui.Image> _render(BuildContext context) {
    const size = Size(224, 180);
    final view = View.of(context);
    final accessibility = GlassAccessibilityData.of(context);
    final ratio = view.devicePixelRatio;
    final root = RenderView(
      view: view,
      configuration: ViewConfiguration(
        logicalConstraints: BoxConstraints.tight(size),
        physicalConstraints: BoxConstraints.tight(size * ratio),
        devicePixelRatio: ratio,
      ),
    );
    final pipeline = PipelineOwner()..rootNode = root;
    root.prepareInitialFrame();

    // The lens resolves its source via the binding's GlobalKey registry.
    // Use a separate build scope and pipeline, without registering a view.
    final owner = WidgetsBinding.instance.buildOwner!;
    final element = _SampleRoot(
      container: root,
      child: RepaintBoundary(
        child: MediaQuery(
          data: context.getInheritedWidgetOfExactType<MediaQuery>()!.data,
          child: Directionality(
            textDirection: Directionality.of(context),
            child: Theme(
              data: Theme.of(context),
              child: GlassAccessibilityScope(
                reduceMotion: accessibility.reduceMotion,
                reduceTransparency: accessibility.reduceTransparency,
                child: const _SettingsSample(),
              ),
            ),
          ),
        ),
      ),
    ).attachToRenderTree(owner);
    try {
      pipeline
        ..flushLayout()
        ..flushCompositingBits()
        ..flushPaint();
      final boundary = root.child! as RenderRepaintBoundary;
      return boundary.toImage(pixelRatio: ratio);
    } finally {
      owner.buildScope(element, () {
        element.update(_SampleRoot(container: root));
      });
      owner.finalizeTree();
      pipeline.rootNode = null;
      root.dispose();
      pipeline.dispose();
    }
  }
}

// The standard adapter keys its container globally. A one-shot root has no
// parent to unmount that key when its children are detached.
class _SampleRoot extends RenderObjectToWidgetAdapter<RenderBox> {
  _SampleRoot({required super.container, super.child});

  @override
  Key? get key => null;
}

class _SettingsSample extends StatelessWidget {
  const _SettingsSample();

  static void _ignoreTap() {}

  @override
  Widget build(BuildContext context) => const TickerMode(
    enabled: false,
    child: BackdropSampling(
      paused: true,
      child: ClipRSuperellipse(
        borderRadius: BorderRadius.vertical(top: Radius.circular(38)),
        child: MobileSheetViewport(
          header: Center(
            child: MobileChromeButton(
              inScene: true,
              icon: Icon(CupertinoIcons.xmark, size: 21),
              onTap: _ignoreTap,
            ),
          ),
          content: _SettingsRows(),
        ),
      ),
    ),
  );
}

class _SettingsRows extends StatelessWidget {
  const _SettingsRows();

  @override
  Widget build(BuildContext context) => Material(
    child: CustomScrollView(
      primary: false,
      slivers: [
        SliverList.list(
          addAutomaticKeepAlives: false,
          addRepaintBoundaries: false,
          addSemanticIndexes: false,
          children: [
            const ClipRRect(
              borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
              child: RepaintBoundary(
                child: EcjtuMobileCell(label: '日历设置', showBottomBorder: true),
              ),
            ),
            EcjtuSlidingSegments(
              items: [
                for (final source in CalendarSource.values) source.displayName,
              ],
              selectedIndex: 1,
              height: 42,
              onChanged: (_) {},
            ),
            SettingsRow(
              title: '离线模式',
              trailing: SettingsSwitch(value: false, onChanged: (_) {}),
            ),
          ],
        ),
      ],
    ),
  );
}

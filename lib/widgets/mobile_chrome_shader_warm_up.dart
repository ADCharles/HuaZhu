import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';

import 'ecjtu_icon.dart';

/// On Skia, the first use of the sheet clip, the moving shadow and the
/// filtered icon can each compile a different program on the raster thread.
class MobileChromeShaderWarmUp extends ShaderWarmUp {
  const MobileChromeShaderWarmUp();

  @override
  Future<void> warmUpOnCanvas(ui.Canvas canvas) async {
    const bounds = Rect.fromLTWH(0, 0, 100, 100);
    const circle = Rect.fromLTWH(28, 28, 44, 44);
    const pill = Rect.fromLTWH(6, 28, 88, 44);
    const radius = Radius.circular(22);
    final surface = Paint()
      ..shader = ui.Gradient.linear(
        Offset.zero, bounds.bottomLeft,
        const [Color(0xffe8e8ea), Color(0xfffbfbfb)],
      );
    canvas.save();
    canvas.clipRSuperellipse(RSuperellipse.fromRectAndRadius(
      bounds, const Radius.circular(38),
    ));
    canvas.drawRect(bounds, surface);
    final shadow = const BoxShadow(
      color: Color(0x12000000), blurRadius: 14, offset: Offset(0, 2),
    ).toPaint();
    canvas.drawOval(circle.shift(const Offset(0, 2)), shadow);
    canvas.drawRRect(RRect.fromRectAndRadius(pill, radius), shadow);
    // Include both downsampled and small-kernel blur passes.
    for (final sigma in const [2.0, 7.0, 15.0]) {
      canvas.saveLayer(bounds, Paint()
        ..imageFilter = ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma)
        ..color = const Color(0x88ffffff));
      canvas.drawRRect(
        RRect.fromRectAndRadius(pill, radius),
        Paint()..color = const Color(0x80ffffff),
      );
      canvas.drawCircle(circle.center, 20, Paint()
        ..shader = ui.Gradient.radial(
          circle.center, 20,
          const [
            Color(0x1c000000), Color(0x19000000), Color(0x12000000),
            Color(0x0a000000), Color(0x04000000), Color(0x00000000),
          ],
          const [0, .2, .4, .6, .8, 1],
        ));
      canvas.restore();
    }
    canvas.restore();
  }

  Future<void> warmTransitions({
    required double pixelRatio,
    required bool Function() canRun,
  }) async {
    final bounds = Offset.zero & size;
    // Queue the next pass only once the raster thread has finished the last.
    for (final draw in [_drawer, _sheet]) {
      if (!canRun()) return;
      await SchedulerBinding.instance.scheduleTask<void>(() async {
        if (!canRun()) return;
        final root = OffsetLayer();
        final handle = LayerHandle(root);
        try {
          draw(root, bounds);
          final image = await root.toImage(bounds, pixelRatio: pixelRatio);
          image.dispose();
        } finally {
          handle.layer = null;
        }
      }, Priority.idle);
    }
  }

  static PictureLayer _picture(Rect bounds, void Function(Canvas) paint) {
    final recorder = ui.PictureRecorder();
    paint(Canvas(recorder, bounds));
    return PictureLayer(bounds)..picture = recorder.endRecording();
  }

  static void _icon(Canvas canvas, String name, Offset center, double size) {
    final icon = EcjtuIconPictures.read(name);
    if (icon == null) return;
    final rect = Rect.fromCenter(center: center, width: size, height: size);
    const tint = ColorFilter.mode(Color(0xff000000), BlendMode.srcIn);
    canvas.saveLayer(rect, Paint()..colorFilter = tint);
    canvas.clipRect(rect);
    canvas.translate(rect.left, rect.top);
    canvas.scale(size / icon.size.width, size / icon.size.height);
    canvas.drawPicture(icon.picture);
    canvas.restore();
  }

  static void _drawer(OffsetLayer root, Rect bounds) {
    root.append(
      _picture(bounds, (canvas) {
        _icon(canvas, 'desktop_refresh.svg', const Offset(24, 24), 26);
        _icon(canvas, 'desktop_settings.svg', const Offset(24, 76), 23);
      }),
    );

    final scale = TransformLayer(
      transform: Matrix4.diagonal3Values(1.04, 1.04, 1),
    );
    final fade = OpacityLayer(alpha: 192);
    final blur = ImageFilterLayer(
      imageFilter: ui.ImageFilter.blur(
        sigmaX: 2,
        sigmaY: 2,
        tileMode: TileMode.decal,
      ),
    );
    root.append(scale);
    scale.append(fade);
    fade.append(blur);
    blur.append(
      _picture(bounds, (canvas) {
        _icon(canvas, 'shell_ai.svg', const Offset(72, 48), 23);
      }),
    );
  }

  static void _sheet(OffsetLayer root, Rect bounds) {
    const radius = Radius.circular(38);
    final sheet = ClipRSuperellipseLayer(
      clipRSuperellipse: RSuperellipse.fromRectAndCorners(
        bounds,
        topLeft: radius,
        topRight: radius,
      ),
    );
    root.append(sheet);
    sheet.append(
      _picture(bounds, (canvas) {
        const base = Color(0xfff2f2f7);
        const header = Rect.fromLTWH(0, 0, 100, 90);
        const alphas = [1.0, 1.0, 1.0, 1.0, .995, .76, .2, 0.0];
        final gradient = ui.Gradient.linear(
          header.topCenter,
          header.bottomCenter,
          [for (final alpha in alphas) base.withValues(alpha: alpha)],
          const [0, .22, .44, .58, .69, .78, .9, 1],
        );
        canvas.drawRect(bounds, Paint()..color = const Color(0xffffffff));
        canvas.drawRect(header, Paint()..shader = gradient);
        gradient.dispose();
      }),
    );

    // BackdropFilter reads the header already painted under the button.
    const button = Rect.fromLTWH(28, 28, 44, 44);
    final clip = ClipRRectLayer(
      clipRRect: RRect.fromRectAndRadius(button, const Radius.circular(22)),
    );
    final glass = BackdropFilterLayer(
      filter: ui.ImageFilter.compose(
        outer: ui.ColorFilter.saturation(1.5),
        inner: ui.ImageFilter.blur(sigmaX: 2, sigmaY: 2),
      ),
    );
    sheet.append(clip);
    clip.append(glass);
    glass.append(
      _picture(button, (canvas) {
        canvas.drawRect(button, Paint()..color = const Color(0x80ffffff));
      }),
    );
  }
}

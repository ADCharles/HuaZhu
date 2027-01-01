part of 'kyant_backdrop.dart';

/// Draws the track and the moving Kyant lens together. The sampling source
/// consists of the current row colour and the two capsule fills.
class _TrackPainter extends CustomPainter {
  _TrackPainter(
      this.state, this.control, this.dark, this.rtl, this.dpr, this.surface)
      : super(repaint: state._trackMotion);

  final _KyantState state;
  final KyantControl control;
  final bool dark;
  final bool rtl;
  final double dpr;
  final Color surface;

  static const _toggleShadow = BoxShadow(
    color: Color(0x0D000000),
    blurRadius: 4,
    offset: Offset(0, 4 / 6),
  );

  @override
  void paint(Canvas canvas, Size size) {
    final slider = control.part == _Part.slider;
    final fraction =
        (slider ? control.value : state.position.value).clamp(0.0, 1.0);
    final off = control.inactive ??
        (dark ? const Color(0x5C787880) : const Color(0x33787878));
    final on = slider
        ? (dark ? const Color(0xFF0091FF) : const Color(0xFF0088FF))
        : control.active ??
            (dark ? const Color(0xFF30D158) : const Color(0xFF34C759));
    final track = slider ? off : Color.lerp(off, on, fraction)!;
    final width = size.width;
    final height = slider ? 6.0 : size.height;
    final thumbX = slider
        ? (width < 20 ? width / 2 : (fraction * width).clamp(10.0, width - 10))
        : 20.5 + fraction * 22;
    final half = slider ? 20.0 : 18.5;
    const curvature = Radius.circular(100);
    final progress = state.press.value.clamp(0.0, 1.0);
    final paint = Paint();
    RRect rail(double w) => RRect.fromRectAndRadius(
        Rect.fromLTWH(0, -height / 2, w, height), curvature);
    canvas.save();
    canvas.translate(rtl ? width : 0, size.height / 2);
    if (rtl) canvas.scale(-1, 1);
    canvas.drawRRect(rail(width), paint..color = track);
    if (slider && fraction > 0)
      canvas.drawRRect(rail(width * fraction), paint..color = on);
    canvas.translate(thumbX, 0);
    final v = state.speed.value / (slider ? 10 : 50);
    final scaleX = state.sx.value / (1 - (v * .75).clamp(-.2, .2));
    final scaleY = state.sy.value * (1 - (v * .25).clamp(-.2, .2));
    canvas.scale(scaleX, scaleY);
    final rect = Rect.fromLTRB(-half, -12, half, 12);
    final thumb = RRect.fromRectAndRadius(rect, curvature);
    void shadow(BoxShadow s) {
      canvas.drawRRect(thumb.shift(s.offset), s.toPaint());
    }

    if (slider) {
      shadow(_sliderContact.boxShadow!.first);
      shadow(_sliderShadow.first);
    } else {
      shadow(_toggleShadow);
    }
    if (progress < .001) {
      canvas.drawRRect(thumb, paint..color = CupertinoColors.white);
    } else {
      final base = Color.alphaBlend(track, surface);
      final shader =
          state._trackShader ??= NativeBackdrop._trackProgram!.fragmentShader();
      shader
        ..setFloat(0, width)
        ..setFloat(1, thumbX)
        ..setFloat(2, fraction)
        ..setFloat(3, slider ? 1 : 0)
        ..setFloat(4, half)
        ..setFloat(5, 12)
        ..setFloat(6, progress)
        ..setFloat(7, dpr)
        ..setFloat(8, base.r)
        ..setFloat(9, base.g)
        ..setFloat(10, base.b)
        ..setFloat(11, 1)
        ..setFloat(12, surface.r)
        ..setFloat(13, surface.g)
        ..setFloat(14, surface.b)
        ..setFloat(15, 1)
        ..setFloat(16, on.r)
        ..setFloat(17, on.g)
        ..setFloat(18, on.b)
        ..setFloat(19, 1 - progress * (slider && dark ? .86 : 1))
        ..setFloat(20, slider ? 1 : scaleX)
        ..setFloat(21, slider ? 1 : scaleY);
      canvas.drawRect(
          rect.inflate(1 / dpr),
          paint
            ..color = CupertinoColors.white
            ..shader = shader);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_TrackPainter old) =>
      old.state != state ||
      old.dark != dark ||
      old.rtl != rtl ||
      old.surface != surface ||
      old.dpr != dpr ||
      old.control.value != control.value ||
      old.control.inactive != control.inactive ||
      old.control.active != control.active;
}

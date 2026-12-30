import 'package:flutter/widgets.dart';

abstract final class MobileDrawerMotion {
  static const duration = Duration(milliseconds: 315);
  static const restore = Duration(milliseconds: 180);
  static const curve = Curves.linearToEaseOut;

  static bool shouldDismiss(double progress, double velocity) =>
      velocity < -350 || (velocity <= 350 && progress < .68);

  static double offset(double progress) => progress - 1;

  static Widget push(double progress, Widget child) => FractionalTranslation(
    translation: Offset(progress, 0),
    child: child,
  );
}

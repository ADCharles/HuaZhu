import 'package:flutter/material.dart';

import '../../data/app_models.dart';

class LoginCaptchaImage extends StatelessWidget {
  const LoginCaptchaImage({super.key, required this.mode, required this.child});

  final AuthMode mode;
  final Image child;

  @override
  Widget build(BuildContext context) {
    if (mode != AuthMode.jwxt ||
        Theme.of(context).brightness != Brightness.dark) {
      return child;
    }
    return ColorFiltered(
      colorFilter: const ColorFilter.matrix(<double>[
        -1,  0,  0, 0, 255,
         0, -1,  0, 0, 255,
         0,  0, -1, 0, 255,
         0,  0,  0, 1,   0,
      ]),
      child: child,
    );
  }
}

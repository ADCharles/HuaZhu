import 'package:flutter/foundation.dart';

/// 全局的“控件风格”开关。设置页写入，`EcjtuSelectBox` 在打开时读取。
abstract final class EcjtuNativeControls {
  static final ValueNotifier<bool?> systemSearch = ValueNotifier<bool?>(null);
  static bool useSystemSearch(int majorVersion) =>
      majorVersion >= 16 && (systemSearch.value ?? majorVersion >= 26);
  static final ValueNotifier<bool> pageSlideAnimation = ValueNotifier<bool>(
    true,
  );
  static final ValueNotifier<bool> swipeBack = ValueNotifier<bool>(true);
  static final ValueNotifier<bool> componentBlur = ValueNotifier<bool>(true);
  static final ValueNotifier<bool> systemSelect = ValueNotifier<bool>(false);
}

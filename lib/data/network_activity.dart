import 'package:flutter/foundation.dart';

/// 当前进行中的学校网络请求数量。仅用于标题栏的轻量活动指示，
/// 不参与业务判断；请求结束（成功、失败或取消）都必须配对调用 [end]。
abstract final class NetworkActivity {
  static final ValueNotifier<int> active = ValueNotifier<int>(0);
  static int _count = 0;

  static void begin() {
    _count += 1;
    active.value = _count;
  }

  static void end() {
    if (_count == 0) return;
    _count -= 1;
    active.value = _count;
  }
}

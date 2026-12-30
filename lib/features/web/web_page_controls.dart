import 'dart:async';

import 'package:flutter_inappwebview_windows/flutter_inappwebview_windows.dart';

class WebPageControls {
  Object? _owner;
  Future<Map<String, Object?>> Function(Map<String, Object?>)? _mobile;
  Future<void> Function(Uri)? _retryFailedGet;
  Future<void> retryFailedGet(Uri target) async {
    final state = snapshot;
    if (_owner != null && state['loadFailed'] == true &&
        state['url'] == target.toString()) {
      await _retryFailedGet?.call(target);
    }
  }

  bool get mobileReady => _mobile != null && snapshot['ready'] == true && snapshot['loadFailed'] != true;

  Future<Map<String, Object?>> mobileAction(Map<String, Object?> input) async {
    final owner = _owner;
    final run = _mobile;
    if (owner == null || run == null) throw StateError('网页未连接');
    final result = await run(input).timeout(const Duration(seconds: 5));
    if (!identical(owner, _owner)) throw StateError('网页已切换');
    return result;
  }
  Map<String, Object?> Function()? _read;
  Future<void> Function()? _back;
  WindowsInAppWebViewController? Function()? _readAutomationController;

  WindowsInAppWebViewController? get automationController =>
      _readAutomationController?.call();

  void attach({
    required Object owner,
    Future<void> Function(Uri)? retryFailedGet,
    Future<Map<String, Object?>> Function(Map<String, Object?>)? mobile,
    required Map<String, Object?> Function() read,
    required Future<void> Function() back,
    WindowsInAppWebViewController? Function()? readAutomationController,
  }) {
    _owner = owner;
    _retryFailedGet = retryFailedGet;
    _mobile = mobile;
    _read = read;
    _readAutomationController = readAutomationController;
    _back = back;
  }

  void detach(Object owner) {
    if (!identical(owner, _owner)) return;
    _owner = null;
    _retryFailedGet = null;
    _mobile = null;
    _read = null;
    _readAutomationController = null;
    _back = null;
  }

  Map<String, Object?> get snapshot =>
      _read?.call() ??
      const {
        'ready': false,
        'loading': true,
        'canGoBack': false,
        'loadFailed': false,
        'loaded': false,
      };

  Future<void> goBack() async {
    if (_owner == null || snapshot['canGoBack'] != true) {
      throw StateError('网页当前不能后退');
    }
    await _back!();
  }

  Future<void> waitUntilReady({
    Duration timeout = const Duration(seconds: 15),
  }) async {
    final timer = Stopwatch()..start();
    while (timer.elapsed < timeout) {
      final state = snapshot;
      if (state['loadFailed'] == true) throw StateError('网页未能加载');
      if (state['ready'] == true) return;
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    throw TimeoutException('网页宿主暂未就绪');
  }

  Future<void> waitUntilLoaded({
    Duration timeout = const Duration(seconds: 20),
  }) async {
    final timer = Stopwatch()..start();
    while (timer.elapsed < timeout) {
      final state = snapshot;
      if (state['loadFailed'] == true) throw StateError('网页未能加载');
      if (state['ready'] == true && state['loaded'] == true) return;
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    throw TimeoutException('网页仍在加载');
  }
}

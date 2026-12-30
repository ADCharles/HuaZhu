import 'dart:io' show Directory;

// 本地保留的旧 WebView 页面仍引用这些类型，宿主不再提供组件实例。
abstract final class PhysicsComponentManager {
  static PhysicsComponentManager get instance =>
      throw UnsupportedError('PhysicsComponentManager');

  Future<void> initialize();
  bool get installed;
  Directory get directory;
  abstract int leases;
}

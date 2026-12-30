import 'dart:io';

import '../data/client_data.dart';

const String kEcjtuEdition = String.fromEnvironment(
  'ECJTU_EDITION',
  defaultValue: 'dev',
);

class AppEdition {
  const AppEdition._();

  /// 是否为测试版构建。
  static const bool isTest = kEcjtuEdition == 'test';
  static const bool isDevelopment = kEcjtuEdition == 'dev';
  static const bool isPro = kEcjtuEdition == 'pro';
  static const bool hasUpdateSettings = isPro || isTest;
  static const bool supportsUpdates = hasUpdateSettings && !useLocalCatalog;
  static const String channel = isDevelopment
      ? 'dev'
      : isTest
      ? 'test'
      : isPro
      ? 'stable'
      : 'other';
  static const bool supportsFullDeveloperMode = isDevelopment || isTest;
  static const int testRevision = int.fromEnvironment(
    'ECJTU_TEST_REVISION',
    defaultValue: 1,
  );

  /// 窗口标题与任务栏名称。
  static const String windowTitle = isTest
      ? 'HuaZhu Test'
      : isDevelopment
      ? 'HuaZhu Dev'
      : 'HuaZhu';

  /// 系统界面中展示的应用名。
  ///
  /// Android 的最近任务卡走的是 [MaterialApp.title]，需要显示产品中文名；
  /// 其它平台继续沿用 [windowTitle]，Windows 任务栏标题保持不变。
  static String get systemTitle =>
      Platform.isAndroid ? displayName : windowTitle;

  /// 用户可见的产品名称。
  static const String displayName = isTest
      ? '华助·测试版'
      : isDevelopment
      ? '华助·开发版'
      : '华助';

  /// 标题栏品牌角标。
  static const String badge = isDevelopment
      ? 'Dev'
      : isTest
      ? 'TEST'
      : isPro
      ? 'Pro'
      : 'Other';

  /// 「关于」弹窗中的版本行。
  static String versionLabel =
      '${const String.fromEnvironment('ECJTU_APP_VERSION', defaultValue: '1.0.1')}+${const String.fromEnvironment('ECJTU_BUILD_NUMBER', defaultValue: '678')}';
  static String get productVersion => versionLabel.split('+').first;
  static String get displayVersionLabel =>
      isTest ? '$productVersion test v$testRevision' : productVersion;
  static String get aboutVersionLine => '$displayName · $displayVersionLabel';
}

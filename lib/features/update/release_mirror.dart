class ReleaseMirror {
  static const configured = String.fromEnvironment(
    'HUAZHU_CNB_REPOSITORY',
    defaultValue: 'ADCharles/HuaZhu',
  );
  static final _segment = RegExp(
    r'^[a-zA-Z0-9][a-zA-Z0-9_-]*(?:\.[a-zA-Z0-9_-]+)*$',
  );
  static bool valid(String path) {
    final parts = path.split('/');
    return parts.length == 2 &&
        parts.every(_segment.hasMatch) &&
        !path.toLowerCase().endsWith('.git');
  }

  static Uri asset(String repository, String tag, String name) {
    final assetName = RegExp(r'^[a-zA-Z0-9][a-zA-Z0-9._+-]*$');
    if (!valid(repository) ||
        !assetName.hasMatch(tag) ||
        !assetName.hasMatch(name)) {
      throw const FormatException('备用下载地址无效');
    }
    return Uri.https('cnb.cool', '/$repository/-/releases/download/$tag/$name');
  }

  static bool trusted(Uri uri) =>
      uri.scheme == 'https' &&
      uri.userInfo.isEmpty &&
      uri.port == 443 &&
      const {'cnb.cool', 'asset.cnb.cool'}.contains(uri.host);
}

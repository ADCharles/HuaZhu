import 'dart:io';

import 'package:flutter/services.dart';

const bundleSourceHan = bool.fromEnvironment(
  'ECJTU_BUNDLE_SOURCE_HAN',
  defaultValue: true,
);
const String? sourceHanFamily = bundleSourceHan ? 'SourceHanSansCN' : null;
const sourceHanFallback = bundleSourceHan ? ['NotoSansSC'] : <String>[];

Future<void> loadSourceHanSans() async {
  if (!bundleSourceHan || Platform.isAndroid || Platform.isIOS) return;
  final loader = FontLoader('SourceHanSansCN');
  for (final weight in ['Regular', 'Medium', 'Bold', 'Heavy']) {
    loader.addFont(rootBundle.load('assets/fonts/SourceHanSansCN-$weight.otf'));
  }
  await loader.load();
}

Future<void> loadStartupSourceHanBold() async {
  if (!bundleSourceHan || Platform.isAndroid || Platform.isIOS) return;
  final loader = FontLoader('StartupSourceHanBold');
  loader.addFont(rootBundle.load('assets/fonts/SourceHanSansCN-Bold.otf'));
  await loader.load();
}

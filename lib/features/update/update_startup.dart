import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../app/app_edition.dart';
import '../../platform/windows_close.dart';
import 'android_update_service.dart';
import 'windows_update_service.dart';
import 'update_dialog.dart';

Future<bool> applyPendingUpdateBeforeLaunch(Future<Object?> policySync) async {
  if (!Platform.isWindows || !AppEdition.supportsUpdates) return false;
  try {
    final prefs = await SharedPreferences.getInstance();
    final prefix = 'ecjtu.pro.update.${AppEdition.channel}';
    if (!prefs.containsKey('$prefix.huazhu.pending') ||
        prefs.getBool('$prefix.automatic') == false ||
        prefs.getBool('$prefix.huazhu.installSuspended') == true)
      return false;
    final service = WindowsUpdateService.instance;
    await service.initialize();
    if (!service.hasPending) return false;
    if (!await policySync
        .then((_) => true)
        .timeout(const Duration(seconds: 2), onTimeout: () => false))
      return false;
    return await service.applyAtStartup();
  } on Object {
    return false;
  }
}

Future<void> showUpdatesAtStartup() async {
  if (!AppEdition.supportsUpdates ||
      !(Platform.isWindows || Platform.isAndroid))
    return;
  final service = Platform.isAndroid
      ? AndroidUpdateService.instance
      : WindowsUpdateService.instance;
  service.startBackgroundChecks();
  try {
    await service.initialize();
    if (!service.canAutoUpdate) return;
    if (!service.hasPending) await service.check(background: true);
    if (!Platform.isAndroid || !service.hasPending || !service.canAutoUpdate)
      return;
  } on Object {
    return;
  }
  BuildContext? context;
  for (var i = 0; i < 100; i++) {
    final candidate = WindowsClose.navigatorKey.currentContext;
    if (candidate != null &&
        candidate.mounted &&
        !WindowsClose.startupCoverVisible.value) {
      context = candidate;
      break;
    }
    await Future<void>.delayed(const Duration(milliseconds: 100));
  }
  if (context != null &&
      context.mounted &&
      service.canAutoUpdate &&
      service.hasPending) {
    await showUpdateDialog(context);
  }
}

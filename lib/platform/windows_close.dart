import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../widgets/ecjtu_dialog.dart';

class WindowsClose {
  static final navigatorKey = GlobalKey<NavigatorState>();
  static final navigationBackdrop = ValueNotifier<bool>(false);
  static const _channel = MethodChannel('huazhu/windows_close');
  static const _actionKey = 'huazhu.windows.close_action';
  static bool _busy = false;

  static void initialize() {
    if (!Platform.isWindows) return;
    _channel.setMethodCallHandler((call) async {
      if (call.method != 'requestClose') throw MissingPluginException();
      await requestClose();
    });
  }

  static Future<void> requestClose() async {
    if (Platform.isWindows) await choose();
  }

  static Future<void> choose({bool settings = false}) async {
    if (_busy) return;
    _busy = true;
    try {
      SharedPreferences? prefs;
      try {
        prefs = await SharedPreferences.getInstance().timeout(
          const Duration(seconds: 1),
        );
      } catch (_) {
        if (settings) return;
      }
      final saved = switch (prefs?.get(_actionKey)) {
        'hide' => 'hide',
        'exit' => 'exit',
        _ => null,
      };
      String? choice = settings ? null : saved;
      if (choice == null) {
        final context = navigatorKey.currentContext;
        if (context == null || !context.mounted) {
          return;
        }
        var remember = settings || saved != null;
        var configured = saved == 'exit' ? 'exit' : 'hide';
        choice = await showDialog<String>(
          context: context,
          builder: (context) => StatefulBuilder(
            builder: (context, setState) => EcjtuDialog(
              title: Text(settings ? '关闭窗口设置' : '关闭窗口'),
              maxWidth: 460,
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (settings) ...[
                    const Text('关闭窗口后', style: TextStyle(fontSize: 16)),
                    const SizedBox(height: 8),
                    RadioGroup<String>(
                      groupValue: configured,
                      onChanged: (value) {
                        if (value != null) setState(() => configured = value);
                      },
                      child: const Column(
                        children: [
                          RadioListTile<String>(
                            contentPadding: EdgeInsets.zero,
                            value: 'hide',
                            title: Text('最小化到托盘'),
                          ),
                          RadioListTile<String>(
                            contentPadding: EdgeInsets.zero,
                            value: 'exit',
                            title: Text('退出应用'),
                          ),
                        ],
                      ),
                    ),
                  ] else
                    const Text('选择此次关闭窗口的操作', style: TextStyle(fontSize: 16)),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      '以后使用此操作',
                      style: TextStyle(fontSize: 16),
                    ),
                    value: remember,
                    onChanged: (value) =>
                        setState(() => remember = value ?? false),
                  ),
                ],
              ),
              actions: [
                EcjtuDialogAction(
                  onPressed: () => Navigator.pop(context),
                  label: '取消',
                ),
                if (settings)
                  EcjtuDialogAction(
                    onPressed: () => Navigator.pop(context, configured),
                    label: '保存',
                  )
                else ...[
                  OutlinedButton(
                    onPressed: () => Navigator.pop(context, 'hide'),
                    child: const Text('最小化到托盘'),
                  ),
                  OutlinedButton(
                    onPressed: () => Navigator.pop(context, 'exit'),
                    child: const Text('退出应用'),
                  ),
                ],
              ],
            ),
          ),
        );
        if (choice == null) return;
        if (remember) {
          await prefs?.setString(_actionKey, choice);
        } else if (settings) {
          await prefs?.remove(_actionKey);
        }
      }
      if (!settings && (choice == 'hide' || choice == 'exit')) {
        await _channel.invokeMethod<void>(choice);
      }
    } catch (_) {
      // A failed dialog must leave the user's window open.
    } finally {
      _busy = false;
    }
  }
}

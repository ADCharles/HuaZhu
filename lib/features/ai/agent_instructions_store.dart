import 'dart:io';

import 'package:path_provider/path_provider.dart';

abstract interface class AiAgentInstructionsStore {
  static String validate(String value) => value.replaceAll('\r\n', '\n').trim();

  Future<String> load();
  Future<void> save(String text);
}

class AiFileAgentInstructionsStore implements AiAgentInstructionsStore {
  AiFileAgentInstructionsStore({Future<Directory> Function()? directory})
    : _directory = directory ?? getApplicationSupportDirectory;
  final Future<Directory> Function() _directory;
  Future<void> _writes = Future.value();

  Future<File> _file() async {
    final root = await _directory();
    return File(
      '${root.path}${Platform.pathSeparator}ai-chat-config${Platform.pathSeparator}agent.md',
    );
  }

  @override
  Future<String> load() async {
    await _writes;
    final file = await _file();
    if (!await file.exists()) return '';
    return AiAgentInstructionsStore.validate(await file.readAsString());
  }

  @override
  Future<void> save(String text) {
    final value = AiAgentInstructionsStore.validate(text);
    final next = _writes.then((_) async {
      final file = await _file();
      await file.parent.create(recursive: true);
      final pending = File('${file.path}.pending');
      await pending.writeAsString(value, flush: true);
      await pending.rename(file.path);
    });
    _writes = next.catchError((_) {});
    return next;
  }
}

class AiMemoryAgentInstructionsStore implements AiAgentInstructionsStore {
  AiMemoryAgentInstructionsStore([this.text = '']);
  String text;
  @override
  Future<String> load() async => AiAgentInstructionsStore.validate(text);
  @override
  Future<void> save(String value) async {
    text = AiAgentInstructionsStore.validate(value);
  }
}

import 'dart:async';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:huazhu/theme/display_font.dart';

class _MemoryStat extends Fake implements FileStat {
  _MemoryStat(this.size, this.modified);

  @override
  final int size;

  @override
  final DateTime modified;

  @override
  FileSystemEntityType get type => FileSystemEntityType.file;
}

class _MemoryFile extends Fake implements File {
  Uint8List? content;
  int writes = 0;

  @override
  Future<bool> exists() async => content != null;

  @override
  Future<FileStat> stat() async =>
      _MemoryStat(content!.length, DateTime.utc(2026, 1, 1, 0, writes));

  @override
  Future<int> length() async => content!.length;

  @override
  Future<Uint8List> readAsBytes() async => content!;

  @override
  Future<File> writeAsBytes(
    List<int> bytes, {
    FileMode mode = FileMode.write,
    bool flush = false,
  }) async {
    expect(flush, isTrue);
    content = Uint8List.fromList(bytes);
    writes++;
    return this;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('TTF 和 OTF 可在内存预览，确认后保存副本并在新实例中恢复', () async {
    final files = <String, _MemoryFile>{};
    Future<File> lookup(String name) async {
      expect(name, matches(RegExp(r'^display-font-[0-9a-f]{64}\.bin$')));
      return files.putIfAbsent(name, _MemoryFile.new);
    }

    late XFile selected;
    final fonts = DisplayFonts(
      selectFile: () async => selected,
      storedFile: lookup,
    );
    final registered = <String>[];
    final cold = DisplayFonts(
      storedFile: lookup,
      register: (family, _) async => registered.add(family),
    );
    final saved = <DisplayFont>[];
    for (final (path, name) in [
      ('packages/cupertino_icons/assets/CupertinoIcons.ttf', 'Sample.ttf'),
      ('fonts/MaterialIcons-Regular.otf', 'Example.OTF'),
    ]) {
      final data = await rootBundle.load(path);
      selected = XFile.fromData(Uint8List.sublistView(data), path: name);
      final before = files.length;
      final font = (await fonts.pickFile())!;
      expect(font.label, name.split('.').first);
      expect(font.storageValue, isNot(contains('/')));
      expect(files, hasLength(before));
      saved.add(await fonts.save(font));
      expect(await fonts.save(font), font);
      expect(files.values.last.writes, 1);
      expect(await cold.restore(font.storageValue), font);
      expect(await cold.restore(font.storageValue), font);
    }
    expect(saved[0].family, isNot(saved[1].family));
    expect(registered, saved.map((font) => font.family));
    await files.values.last.writeAsBytes(
      files.values.first.content!,
      flush: true,
    );
    expect(await cold.restore(saved.last.storageValue), isNull);
    files.values.first.content = null;
    expect(await cold.restore(saved.first.storageValue), isNull);
  });

  test('取消、超限、错后缀和损坏字体不会注册', () async {
    XFile? choice;
    var attempts = 0;
    final fonts = DisplayFonts(
      selectFile: () async => choice,
      register: (_, _) async => attempts++,
    );
    expect(await fonts.pickFile(), isNull);
    final bad = Uint8List(128);
    ByteData.sublistView(bad)
      ..setUint32(0, 0x4f54544f)
      ..setUint16(4, 1)
      ..setUint32(20, 0xffffffff);
    for (final file in [
      XFile.fromData(Uint8List(1), path: 'sample.ttc'),
      XFile.fromData(Uint8List(0), path: 'sample.ttf'),
      XFile.fromData(bad, path: 'sample.OTF'),
      XFile.fromData(
        Uint8List(1),
        path: 'sample.ttf',
        length: DisplayFonts.maxBytes + 1,
      ),
    ]) {
      choice = file;
      await expectLater(fonts.pickFile(), throwsFormatException);
    }
    expect(attempts, 0);
  });

  test('文档提供方重命名的字体仍校验类型和内容', () async {
    final data = await rootBundle.load(
      'packages/cupertino_icons/assets/CupertinoIcons.ttf',
    );
    final bytes = Uint8List.sublistView(data);
    late XFile choice;
    var registrations = 0;
    final service = DisplayFonts(
      selectFile: () async => choice,
      register: (_, _) async => registrations++,
    );
    for (final (type, name) in [
      ('application/octet-stream', 'Sample.bin'),
      ('application/font-sfnt', 'Sample.sfnt'),
      ('font/sfnt', 'Sample.sfnt'),
    ]) {
      choice = XFile.fromData(bytes, path: name, mimeType: type);
      expect((await service.pickFile())?.label, 'Sample');
      choice = XFile.fromData(Uint8List(16), path: name, mimeType: type);
      await expectLater(service.pickFile(), throwsFormatException);
    }
    choice = XFile.fromData(bytes, path: 'Sample.bin', mimeType: 'text/plain');
    await expectLater(service.pickFile(), throwsFormatException);
    expect(registrations, 1);
  });

  test('同一文件并发加载合并，失败后可重试', () async {
    final data = await rootBundle.load(
      'packages/cupertino_icons/assets/CupertinoIcons.ttf',
    );
    var attempts = 0;
    final fonts = DisplayFonts(
      selectFile: () async =>
          XFile.fromData(Uint8List.sublistView(data), path: 'Sample.ttf'),
      register: (_, _) async {
        if (++attempts == 1) throw StateError('load');
      },
    );
    await expectLater(fonts.pickFile(), throwsStateError);
    final pair = await Future.wait([fonts.pickFile(), fonts.pickFile()]);
    expect(pair.first, pair.last);
    expect(attempts, 2);
  });

  test('无效设置和已卸载字体安全回退，文件名只从摘要生成', () async {
    var reads = 0;
    final fonts = DisplayFonts(
      enumerate: () async => ['Sample Sans'],
      storedFile: (name) async {
        reads++;
        throw const FileSystemException();
      },
    );
    for (final key in [
      null,
      '',
      'system',
      'installed:missing',
      'file:../a:b',
      'file:${'a' * 64}:../x',
    ]) {
      expect(await fonts.restore(key), isNull);
    }
    expect(reads, 0);
    expect(await fonts.restore('file:${'a' * 64}:Sample'), isNull);
    expect(reads, 1);
    final font = await fonts.useInstalled('Sample Sans');
    expect(await fonts.restore(font.storageValue), font);
    await expectLater(fonts.useInstalled('missing'), throwsFormatException);
  });

  test('切换字体后忽略旧的异步加载结果', () async {
    final pending = Completer<DisplayFont?>();
    final window = WindowDisplayFont(fonts: _DelayedFonts(pending.future));
    var callbacks = 0;
    final family = 'DisplayFont_${'a' * 64}';
    window.update(family, () => callbacks++);
    window.update('Sample Sans', () => callbacks++);
    pending.complete(
      DisplayFont(family: family, label: 'Sample', storageValue: 'sample'),
    );
    await Future<void>.delayed(Duration.zero);
    expect(window.value?.family, 'Sample Sans');
    expect(callbacks, 0);
    window.update(null, () => callbacks++);
    expect(window.value, isNull);
  });

  test('Windows 实际枚举结果去重且排除竖排字体', () async {
    final fonts = DisplayFonts();
    final names = await fonts.installedFamilies();
    expect(names, isNotEmpty);
    expect(names.toSet().length, names.length);
    expect(names.any((name) => name.startsWith('@')), isFalse);
    expect((await fonts.useInstalled(names.first)).family, names.first);
  }, skip: !Platform.isWindows);
}

class _DelayedFonts extends DisplayFonts {
  _DelayedFonts(this.pending);
  final Future<DisplayFont?> pending;
  @override
  Future<DisplayFont?> restore(String? storageValue) => pending;
}

import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:crypto/crypto.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'display_font_model.dart';
import 'windows_font_families.dart';

export 'display_font_model.dart';

class DisplayFonts {
  DisplayFonts({
    Future<XFile?> Function()? selectFile,
    Future<File> Function(String name)? storedFile,
    Future<List<String>> Function()? enumerate,
    Future<void> Function(String family, Uint8List bytes)? register,
  }) : _selectFile = selectFile ?? _open,
       _storedFile = storedFile ?? _file,
       _enumerate = enumerate ?? windowsFontFamilies,
       _register = register ?? _load;

  static final instance = DisplayFonts();
  static const maxBytes = 64 * 1024 * 1024;
  static const _familyPrefix = 'DisplayFont_';
  static final _fileKey = RegExp(
    r'^file:([0-9a-f]{64}):([^/\\\x00-\x1f]{1,128})$',
  );

  final Future<XFile?> Function() _selectFile;
  final Future<File> Function(String name) _storedFile;
  final Future<List<String>> Function() _enumerate;
  final Future<void> Function(String family, Uint8List bytes) _register;
  final _registrations = <String, Future<void>>{};
  final _verifiedFiles = <String, (int, DateTime)>{};

  static Future<XFile?> _open() => openFile(
    acceptedTypeGroups: const [
      XTypeGroup(
        label: '字体',
        extensions: ['ttf', 'otf'],
        uniformTypeIdentifiers: [
          'public.font',
          'public.truetype-font',
          'public.opentype-font',
        ],
        mimeTypes: [
          'font/ttf',
          'font/otf',
          'font/sfnt',
          'application/font-sfnt',
          'application/x-font-ttf',
          'application/x-font-opentype',
          'application/vnd.ms-opentype',
          'application/octet-stream',
        ],
      ),
    ],
  );

  static Future<File> _file(String name) async =>
      File(p.join((await getApplicationSupportDirectory()).path, name));

  static Future<void> _load(String family, Uint8List bytes) async {
    final loader = FontLoader(family)
      ..addFont(Future.value(ByteData.sublistView(bytes)));
    await loader.load();
  }

  Future<void> _registerOnce(String family, Uint8List bytes) async {
    // FontLoader registers for the entire engine lifetime, including previews.
    final pending = _registrations.putIfAbsent(
      family,
      () => _register(family, bytes),
    );
    try {
      await pending;
    } catch (_) {
      if (identical(pending, _registrations[family])) {
        _registrations.remove(family);
      }
      rethrow;
    }
  }

  Future<List<String>> installedFamilies() => _enumerate();

  Future<DisplayFont> useInstalled(String name) async {
    if (name.isEmpty || !(await installedFamilies()).contains(name)) {
      throw const FormatException('字体已不可用');
    }
    return DisplayFont(
      family: name,
      label: name,
      storageValue: 'installed:$name',
    );
  }

  /// The preview owns the bytes until the user confirms the selection.
  Future<DisplayFont?> pickFile() async {
    final file = await _selectFile();
    if (file == null) return null;
    final name = file.name;
    final extension = p.extension(name).toLowerCase();
    // Some Android document providers replace the original extension with
    // one derived from the MIME type. The sfnt checks below still apply.
    final providerAlias = switch (file.mimeType) {
      'application/octet-stream' => extension == '.bin',
      'font/sfnt' || 'application/font-sfnt' => extension == '.sfnt',
      _ => false,
    };
    if (!providerAlias && !const {'.ttf', '.otf'}.contains(extension)) {
      throw const FormatException('请选择 TTF 或 OTF 字体');
    }
    if (await file.length() > maxBytes) {
      throw const FormatException('请选择不超过 64 MB 的字体');
    }
    final bytes = await file.readAsBytes();
    final digest = await _fingerprint(bytes);
    final family = '$_familyPrefix$digest';
    await _registerOnce(family, bytes);
    final stem = p
        .basenameWithoutExtension(name)
        .replaceAll(RegExp(r'[/\\\x00-\x1f]'), '')
        .trim();
    final label = stem.isEmpty
        ? '自定义字体'
        : String.fromCharCodes(stem.runes.take(64));
    return _PickedFont(
      family: family,
      label: label,
      storageValue: 'file:$digest:$label',
      digest: digest,
      bytes: bytes,
    );
  }

  Future<DisplayFont> save(DisplayFont font) async {
    if (font is! _PickedFont) return font;
    final target = await _storedFile('display-font-${font.digest}.bin');
    if (!await target.exists() || !await _matches(target, font.digest)) {
      await target.writeAsBytes(font.bytes, flush: true);
    }
    return DisplayFont(
      family: font.family,
      label: font.label,
      storageValue: font.storageValue,
    );
  }

  static Future<bool> _matches(File file, String digest) async {
    if (await file.length() > maxBytes) return false;
    try {
      return await _fingerprint(await file.readAsBytes()) == digest;
    } on FormatException {
      return false;
    }
  }

  /// Built-in choices and unavailable fonts both defer to the host's preset.
  Future<DisplayFont?> restore(String? storageValue) async {
    if (storageValue == null) return null;
    try {
      if (storageValue.startsWith('installed:')) {
        return await useInstalled(storageValue.substring('installed:'.length));
      }
      final match = _fileKey.firstMatch(storageValue);
      if (match == null) return null;
      final digest = match[1]!;
      final family = '$_familyPrefix$digest';
      final file = await _storedFile('display-font-$digest.bin');
      final stat = await file.stat();
      if (stat.type != FileSystemEntityType.file || stat.size > maxBytes) {
        return null;
      }
      final stamp = (stat.size, stat.modified);
      if (_verifiedFiles[family] != stamp) {
        final bytes = await file.readAsBytes();
        if (await _fingerprint(bytes) != digest) return null;
        await _registerOnce(family, bytes);
        _verifiedFiles[family] = stamp;
      }
      return DisplayFont(
        family: family,
        label: match[2]!,
        storageValue: storageValue,
      );
    } catch (_) {
      return null;
    }
  }
}

/// Secondary Flutter engines only receive a family name from the host.
/// Resolve a content-addressed copy locally, never a path supplied by a window.
class WindowDisplayFont {
  WindowDisplayFont({DisplayFonts? fonts})
    : _fonts = fonts ?? DisplayFonts.instance;

  final DisplayFonts _fonts;
  String? _requested;
  DisplayFont? value;

  void update(String? family, void Function() loaded) {
    if (family == _requested) return;
    _requested = family;
    value = null;
    if (family == null || family == 'SourceHanSansCN') return;
    if (!family.startsWith(DisplayFonts._familyPrefix)) {
      value = DisplayFont(
        family: family,
        label: family,
        storageValue: 'installed:$family',
      );
      return;
    }
    final digest = family.substring(DisplayFonts._familyPrefix.length);
    unawaited(
      _fonts.restore('file:$digest:自定义字体').then((font) {
        if (_requested != family || font == null || font.family != family) {
          return;
        }
        value = font;
        loaded();
      }),
    );
  }
}

class _PickedFont extends DisplayFont {
  const _PickedFont({
    required super.family,
    required super.label,
    required super.storageValue,
    required this.digest,
    required this.bytes,
  });

  final String digest;
  final Uint8List bytes;
}

Future<String> _fingerprint(Uint8List bytes) => Isolate.run(() {
  // FontLoader can complete even when the engine has rejected a broken font.
  // Check the sfnt directory before passing it to the engine.
  const invalid = FormatException('无法读取字体，请选择有效的 TTF 或 OTF 文件');
  if (bytes.length < 12 || bytes.length > DisplayFonts.maxBytes) throw invalid;
  final data = ByteData.sublistView(bytes);
  final signature = data.getUint32(0);
  final cff = signature == 0x4f54544f; // OTTO
  if (!cff && signature != 0x00010000 && signature != 0x74727565) throw invalid;
  final count = data.getUint16(4);
  final start = 12 + 16 * count;
  if (count == 0 || start > bytes.length) throw invalid;
  final tables = <String, ByteData>{};
  for (var i = 12; i < start; i += 16) {
    final tag = String.fromCharCodes(bytes, i, i + 4);
    final offset = data.getUint32(i + 8);
    final length = data.getUint32(i + 12);
    if (offset < start ||
        offset + length > bytes.length ||
        tables.containsKey(tag)) {
      throw invalid;
    }
    tables[tag] = ByteData.sublistView(bytes, offset, offset + length);
  }
  ByteData table(String name, int min) {
    final table = tables[name];
    if (table == null || table.lengthInBytes < min) throw invalid;
    return table;
  }

  final glyphs = table('maxp', 6).getUint16(4);
  final head = table('head', 54);
  if (head.getUint32(12) != 0x5f0f3cf5 || glyphs == 0) throw invalid;
  final cmap = table('cmap', 12);
  final mappings = cmap.getUint16(2);
  final recordsEnd = 4 + 8 * mappings;
  if (mappings == 0 || recordsEnd > cmap.lengthInBytes) throw invalid;
  var unicode = false;
  for (var i = 4; i < recordsEnd; i += 8) {
    final platform = cmap.getUint16(i);
    final encoding = cmap.getUint16(i + 2);
    final offset = cmap.getUint32(i + 4);
    if (offset < recordsEnd || offset + 4 > cmap.lengthInBytes) throw invalid;
    if (platform == 0 || (platform == 3 && (encoding == 1 || encoding == 10))) {
      unicode = true;
    }
  }
  if (!unicode) throw invalid;
  table('name', 6);
  final metrics = table('hhea', 36).getUint16(34);
  if (metrics < 1 || metrics > glyphs) throw invalid;
  table('hmtx', 2 * (metrics + glyphs));
  if (cff) {
    table(tables.containsKey('CFF2') ? 'CFF2' : 'CFF ', 4);
  } else {
    table('glyf', 1);
    table('loca', (glyphs + 1) * (head.getInt16(50) == 0 ? 2 : 4));
  }
  return sha256.convert(bytes).toString();
});

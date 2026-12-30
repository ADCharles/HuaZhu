import 'dart:ffi' show Abi;
import 'dart:io';
import 'dart:typed_data';

import 'package:huazhu/features/physics/physics_formula_assets.dart';
import 'package:standard_message_codec/standard_message_codec.dart';

import '../physics/index_vectors.dart' show formulaVectors;

const _formulaPrefix = 'assets/physics_formulas/';

Set<String> formulaFiles() {
  final files = {
    for (final vector in formulaVectors(physicsFormulaAssets))
      '$_formulaPrefix${vector['id']}.svg.vec',
  };
  if (files.isEmpty) throw StateError('Empty formula index.');
  return files;
}

bool _sourceHanAsset(String key) =>
    key.startsWith('assets/fonts/SourceHanSansCN-') ||
    key == 'assets/licenses/SourceHanSansCN-OFL.txt';

// Flutter writes the binary index before Gradle applies the APK copy filters.
Uint8List filterAssets(
  Uint8List bytes, {
  required bool bundleSourceHan,
  Set<String>? formulas,
}) {
  const codec = StandardMessageCodec();
  final assets = codec.decodeMessage(ByteData.sublistView(bytes)) as Map;
  assets.removeWhere(
    (key, _) =>
        key is String &&
        ((!bundleSourceHan && _sourceHanAsset(key)) ||
            (formulas != null &&
                key.startsWith(_formulaPrefix) &&
                !formulas.contains(key))),
  );
  if (formulas != null && !formulas.every(assets.containsKey)) {
    throw StateError('Missing formula entries in the Flutter asset manifest.');
  }
  return Uint8List.sublistView(codec.encodeMessage(assets)!);
}

Set<int> reportCharacters(Directory project) {
  final points = <int>{};
  for (final (start, end) in [
    (0x20, 0x7e),
    (0xa0, 0xff),
    (0x370, 0x3ff),
    (0x2000, 0x22ff),
    (0x3000, 0x303f),
    (0xff01, 0xff60),
  ]) {
    for (var n = start; n <= end; n++) {
      points.add(n);
    }
  }
  final physics = Directory.fromUri(
    project.uri.resolve('lib/features/physics/'),
  );
  for (final source in [
    File.fromUri(project.uri.resolve('lib/data/demo_accounts.dart')),
    ...physics
        .listSync(recursive: true)
        .whereType<File>()
        .where((file) => file.path.endsWith('.dart')),
  ]) {
    final text = source.readAsStringSync();
    points.addAll(text.runes.where((n) => n >= 32));
    for (final match in RegExp(
      r'\\u(?:\{([0-9A-Fa-f]{1,6})\}|([0-9A-Fa-f]{4}))',
    ).allMatches(text)) {
      points.add(int.parse(match[1] ?? match[2]!, radix: 16));
    }
  }
  return points;
}

Future<void> _prepareReports(Directory project, Directory bundle) async {
  final cache = File(Platform.resolvedExecutable).parent.parent.parent;
  final os = Platform.isMacOS ? 'darwin' : Platform.operatingSystem;
  final arch = Abi.current().toString().split('_').last;
  final name = Platform.isWindows ? 'font-subset.exe' : 'font-subset';
  final tool = [arch, if (Platform.isMacOS) 'x64']
      .map(
        (cpu) =>
            File.fromUri(cache.uri.resolve('artifacts/engine/$os-$cpu/$name')),
      )
      .firstWhere(
        (file) => file.existsSync(),
        orElse: () => throw StateError(
          'Flutter $name missing for $os-$arch in ${cache.path}',
        ),
      );
  final points = reportCharacters(project).toList()..sort();
  final input = points.map((n) => n < 127 ? '$n' : 'optional:$n').join(' ');
  for (final weight in ['Regular', 'Bold']) {
    final path = 'assets/fonts/NotoSansSC-$weight.ttf';
    final original = File.fromUri(project.uri.resolve(path));
    final output = File.fromUri(bundle.uri.resolve(path));
    if (!output.existsSync() ||
        FileSystemEntity.identicalSync(original.path, output.path)) {
      throw StateError('Expected a staged copy of $path');
    }
    final process = await Process.start(tool.path, [
      output.path,
      original.path,
    ]);
    final streams = [
      stdout.addStream(process.stdout),
      stderr.addStream(process.stderr),
    ];
    process.stdin.writeln(input);
    await process.stdin.close();
    await Future.wait(streams);
    if (await process.exitCode != 0 || output.lengthSync() < 1024) {
      throw StateError('Failed to subset $path');
    }
  }
}

Future<void> main(List<String> args) async {
  final bundle = Directory(args[0]).absolute;
  final bundleSourceHan = bool.parse(args[1]);
  final release = bool.parse(args[2]);
  final manifest = File.fromUri(bundle.uri.resolve('AssetManifest.bin'));
  if (bundle.uri.pathSegments.where((s) => s.isNotEmpty).last !=
          'flutter_assets' ||
      !manifest.existsSync()) {
    throw ArgumentError('Expected the Gradle flutter_assets directory.');
  }
  final formulas = release ? formulaFiles() : null;
  final filtered = filterAssets(
    manifest.readAsBytesSync(),
    bundleSourceHan: bundleSourceHan,
    formulas: formulas,
  );
  if (formulas != null) {
    final directory = Directory.fromUri(bundle.uri.resolve(_formulaPrefix));
    final missing = {...formulas};
    for (final file in directory.listSync().whereType<File>()) {
      final key = '$_formulaPrefix${file.uri.pathSegments.last}';
      if (missing.remove(key)) continue;
      if (key.endsWith('.svg') ||
          key.endsWith('.svg.vec') ||
          key == '${_formulaPrefix}manifest.json') {
        file.deleteSync();
      } else {
        throw StateError('Unexpected formula asset: $key');
      }
    }
    if (missing.isNotEmpty) {
      throw StateError('Missing formula: ${missing.first}');
    }
    // Only the system-font build can trim Noto. Other builds also use it for arbitrary UI text.
    if (!bundleSourceHan) {
      await _prepareReports(
        Directory.fromUri(Platform.script.resolve('../../')),
        bundle,
      );
    }
  }
  manifest.writeAsBytesSync(filtered);
}

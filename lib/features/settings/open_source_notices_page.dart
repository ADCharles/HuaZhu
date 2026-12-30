import 'package:huazhu/widgets/ecjtu_text_context_menu.dart';
import 'dart:io';
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../theme/ecjtu_theme.dart';
import '../../widgets/ecjtu_document_scroll_view.dart';
import '../../widgets/mobile_sheet_header.dart' show MobileSheetViewport;

class OpenSourceNoticesPage extends StatelessWidget {
  const OpenSourceNoticesPage({super.key});

  @override
  Widget build(BuildContext context) {
    final page = Scaffold(
      appBar: AppBar(
        title: const Text('开源软件声明'),
        centerTitle: true,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
      ),
      body: const OpenSourceNoticesContent(),
    );
    if (!Platform.isWindows) return page;
    final titleInset = MediaQuery.paddingOf(context).top;
    return Padding(
      padding: EdgeInsets.only(top: titleInset),
      child: MediaQuery.removePadding(
        context: context,
        removeTop: true,
        child: page,
      ),
    );
  }
}

class OpenSourceNoticesContent extends StatefulWidget {
  const OpenSourceNoticesContent({super.key, this.embedded = false});

  final bool embedded;
  static final _prepared = <TargetPlatform, _NoticeBundle>{};

  @visibleForTesting
  static void clearPreparedNotices() => _prepared.clear();

  @override
  State<OpenSourceNoticesContent> createState() =>
      _OpenSourceNoticesContentState();
}

class _OpenSourceNoticesContentState extends State<OpenSourceNoticesContent> {
  StreamIterator<LicenseEntry>? _licenses;
  late final Future<_NoticeBundle?> _bundle;

  @override
  void initState() {
    super.initState();
    final platform = defaultTargetPlatform;
    final cached = OpenSourceNoticesContent._prepared[platform];
    if (cached != null) {
      _bundle = SynchronousFuture<_NoticeBundle?>(cached);
    } else {
      _licenses = StreamIterator(LicenseRegistry.licenses);
      _bundle = _loadNotices(platform);
    }
  }

  Future<_NoticeBundle?> _loadNotices(TargetPlatform platform) async {
    final entries = <LicenseEntry>[];
    final licenses = _licenses!;
    while (mounted && await licenses.moveNext()) {
      if (!mounted) return null;
      entries.add(licenses.current);
      if (entries.length % 4 == 0) {
        await Future<void>.delayed(Duration.zero);
      }
    }
    if (!mounted) return null;
    final bundle = await compute(_buildNoticeBundle, (platform, entries));
    if (mounted) OpenSourceNoticesContent._prepared[platform] = bundle;
    return bundle;
  }

  @override
  void dispose() {
    if (_licenses case final licenses?) unawaited(licenses.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_NoticeBundle?>(
      future: _bundle,
      builder: (context, snapshot) =>
          buildBody(context, snapshot, embedded: widget.embedded),
    );
  }

  static Widget buildBody(
    BuildContext context,
    AsyncSnapshot<_NoticeBundle?> snapshot, {
    required bool embedded,
  }) {
    final padding = embedded
        ? const EdgeInsets.only(top: MobileSheetViewport.inset, bottom: 44)
        : const EdgeInsets.fromLTRB(24, 28, 24, 44);
    final ink = EcjtuColors.textFor(context);
    final muted = EcjtuColors.mutedFor(context);
    if (!snapshot.hasData) {
      if (snapshot.hasError) {
        return Center(
          child: Text('许可证信息读取失败', style: TextStyle(color: muted)),
        );
      }
      return Padding(
        padding: padding,
        child: Text('正在读取', style: TextStyle(color: muted)),
      );
    }
    final bundle = snapshot.data!;
    final surfaceInk = Theme.of(context).colorScheme.onSurface;
    final decoration = BoxDecoration(
      color: surfaceInk.withValues(alpha: .065),
      borderRadius: BorderRadius.circular(9),
    );
    final linkStyle = TextButton.styleFrom(
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(vertical: 8),
      minimumSize: const Size(48, 44),
      foregroundColor: surfaceInk,
      overlayColor: surfaceInk,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
    );
    final labelStyle = embedded
        ? (TextButtonTheme.of(context).style?.textStyle?.resolve({}) ??
                Theme.of(context).textTheme.labelLarge)
            ?.copyWith(color: surfaceInk)
        : null;
    return SelectionArea(
      contextMenuBuilder: buildEcjtuPlatformSelectionContextMenu,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth -
              padding.horizontal -
              _NoticeRow.padding.horizontal;
          return EcjtuDocumentScrollView.builder(
            padding: padding,
            itemCount: bundle.components.length + 1,
            itemBuilder: (context, index) {
              if (index == 0) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 18),
                  child: Text(
                    '华助的诞生离不开各大开源软件和开源社区的支持。',
                    style: TextStyle(color: ink, height: 1.6),
                  ),
                );
              }
              final component = bundle.components[index - 1];
              return _NoticeRow(
                key: ValueKey(component.name),
                component: component,
                compact: width < 360,
                decoration: decoration,
                linkStyle: linkStyle,
                labelStyle: labelStyle,
              );
            },
          );
        },
      ),
    );
  }
}

class _NoticeRow extends StatefulWidget {
  const _NoticeRow({
    super.key,
    required this.component,
    required this.compact,
    required this.decoration,
    required this.linkStyle,
    required this.labelStyle,
  });

  static const padding = EdgeInsets.fromLTRB(14, 12, 14, 6);
  final _ComponentNotice component;
  final bool compact;
  final BoxDecoration decoration;
  final ButtonStyle linkStyle;
  final TextStyle? labelStyle;

  @override
  State<_NoticeRow> createState() => _NoticeRowState();
}

class _NoticeRowState extends State<_NoticeRow>
    with AutomaticKeepAliveClientMixin {
  static final _packageName = RegExp(r'^[a-z][a-z0-9_]*$');
  bool expanded = false;
  @override
  bool get wantKeepAlive => expanded;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final component = widget.component;
    final name = component.name;
    final home = switch (component.sortName) {
      'flutter' ||
      'flutter_localizations' ||
      'sky_engine' => 'https://flutter.dev/',
      'dart' || 'dart sdk' => 'https://dart.dev/',
      'skia' => 'https://skia.org/',
      'chromium' => 'https://www.chromium.org/',
      'sqlite' => 'https://sqlite.org/',
      'flutter_inappwebview_windows' => 'https://inappwebview.dev/',
      'libpng' => 'https://www.libpng.org/pub/png/libpng.html',
      'harfbuzz' => 'https://harfbuzz.github.io/',
      'libjpeg-turbo' => 'https://libjpeg-turbo.org/',
      'libwebp' => 'https://developers.google.com/speed/webp',
      'icu' => 'https://icu.unicode.org/',
      'freetype' => 'https://freetype.org/',
      'boringssl' => 'https://boringssl.googlesource.com/boringssl/',
      'zlib' => 'https://zlib.net/',
      _ =>
        _packageName.hasMatch(name)
            ? 'https://pub.dev/packages/$name'
            : null,
    };
    late final bodyStyle = TextStyle(
      color: EcjtuColors.mutedFor(context),
      fontSize: 14,
      height: 1.55,
    );
    final title = Text(
      name,
      textAlign: TextAlign.center,
      style: TextStyle(
        color: EcjtuColors.textFor(context),
        fontWeight: FontWeight.w500,
        fontSize: 15,
      ),
    );
    Widget link(String label, VoidCallback onTap) {
      final style = widget.labelStyle;
      if (style == null) {
        return TextButton(
          style: widget.linkStyle,
          onPressed: onTap,
          child: Text(label),
        );
      }
      return Semantics(
        button: true,
        child: InkWell(
          borderRadius: BorderRadius.circular(6),
          onTap: onTap,
          overlayColor: widget.linkStyle.overlayColor,
          child: Container(
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Align(
              widthFactor: 1,
              heightFactor: 1,
              child: Text(label, style: style),
            ),
          ),
        ),
      );
    }

    final links = Wrap(
      alignment: WrapAlignment.center,
      spacing: 18,
      children: [
        link(expanded ? '收起许可证' : '查看许可证', () {
          setState(() => expanded = !expanded);
          updateKeepAlive();
        }),
        if (home != null)
          link(
            '项目主页',
            () => launchUrl(
              Uri.parse(home),
              mode: LaunchMode.externalApplication,
            ),
          ),
      ],
    );
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: _NoticeRow.padding,
      decoration: widget.decoration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (widget.compact)
            SizedBox(
              width: double.infinity,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [title, links],
              ),
            )
          else
            Row(children: [Expanded(child: title), links]),
          if (expanded)
            for (final notice in component.notices) ...[
              Text(notice.licenseName),
              for (final block in notice.blocks)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(block, style: bodyStyle),
                ),
            ],
        ],
      ),
    );
  }
}

class _NoticeBundle {
  const _NoticeBundle(this.components);
  final List<_ComponentNotice> components;
}

const _blockLimit = 2400;

Iterable<String> _textBlocks(String text) sync* {
  var nextBreak = text.indexOf('\n');
  for (var start = 0; start < text.length;) {
    var end = (start + _blockLimit).clamp(0, text.length);
    if (end < text.length) {
      if (nextBreak >= 0 && nextBreak <= end) {
        final line = text.lastIndexOf('\n', end);
        if (line > start) end = line + 1;
        nextBreak = text.indexOf('\n', end);
      }
      final previous = text.codeUnitAt(end - 1);
      if (previous >= 0xD800 && previous <= 0xDBFF) end--;
    }
    yield text.substring(start, end);
    start = end;
  }
}

class _ComponentNotice {
  _ComponentNotice({required this.name, required this.notices})
    : sortName = name.toLowerCase();

  final String name, sortName;
  final List<_LicenseNotice> notices;
}

class _LicenseNotice {
  const _LicenseNotice({required this.licenseName, required this.blocks});

  final String licenseName;
  final List<String> blocks;
}

_NoticeBundle _buildNoticeBundle((TargetPlatform, List<LicenseEntry>) input) {
  final (platform, entries) = input;
  final platformPackages = _packagesFor(platform);
  final allPlatformPackages = _platformPackages.values
      .expand((packages) => packages)
      .followedBy(_webOnlyPackages)
      .toSet();
  final componentLicenses = <String, List<_LicenseNotice>>{};
  for (final entry in entries) {
    final packages =
        entry.packages
            .where(
              (package) =>
                  !allPlatformPackages.contains(package) ||
                  platformPackages.contains(package),
            )
            .toSet()
            .toList()
          ..sort();
    if (packages.isEmpty) continue;
    final text = entry.paragraphs.map(_paragraphText).join('\n\n').trim();
    if (text.isEmpty) continue;
    final licenseName = licenseNameForText(text);
    final notice = _LicenseNotice(
      licenseName: licenseName,
      blocks: text.length <= _blockLimit
          ? [text]
          : _textBlocks(text).toList(growable: false),
    );
    for (final package in packages) {
      (componentLicenses[package] ??= []).add(notice);
    }
  }
  final components =
      componentLicenses.entries
          .map(
            (entry) => _ComponentNotice(name: entry.key, notices: entry.value),
          )
          .toList()
        ..sort((a, b) => a.sortName.compareTo(b.sortName));
  return _NoticeBundle(components);
}

String _paragraphText(LicenseParagraph paragraph) {
  if (paragraph.indent <= 0) return paragraph.text;
  return '${'  ' * paragraph.indent}${paragraph.text}';
}

@visibleForTesting
String licenseNameForText(String text) {
  final value = text.toLowerCase();
  if (value.contains('apache license') && value.contains('version 2.0')) {
    return 'Apache License 2.0';
  }
  if (value.contains('mozilla public license') || value.contains('mpl 2.0')) {
    return 'Mozilla Public License 2.0';
  }
  if (value.contains('gnu lesser general public license')) return 'LGPL';
  if (value.contains('gnu general public license')) return 'GPL';
  if (value.contains('permission is hereby granted, free of charge')) {
    return 'MIT License';
  }
  if (value.contains('neither the name') &&
      value.contains('redistribution and use in source and binary forms')) {
    return 'BSD 3-Clause';
  }
  if (value.contains('redistribution and use in source and binary forms')) {
    return 'BSD License';
  }
  if (value.contains('isc license') ||
      (value.contains('permission to use, copy, modify, and/or distribute') &&
          value.contains('with or without fee is hereby granted'))) {
    return 'ISC License';
  }
  if (value.contains('sil open font license')) return 'SIL Open Font License';
  if (value.contains('zlib license') ||
      value.contains('this software is provided \'as-is\'')) {
    return 'zlib License';
  }
  return 'Open Source License';
}

Set<String> _packagesFor(TargetPlatform platform) =>
    _platformPackages[platform] ?? const <String>{};

const _platformPackages = <TargetPlatform, Set<String>>{
  TargetPlatform.windows: {
    'file_selector_windows',
    'flutter_inappwebview_windows',
    'flutter_secure_storage_windows',
    'jni',
    'path_provider_windows',
    'screen_retriever_windows',
    'shared_preferences_windows',
    'url_launcher_windows',
    'webview_windows',
    'window_manager',
  },
  TargetPlatform.android: {
    'file_selector_android',
    'flutter_inappwebview_android',
    'jni',
    'jni_flutter',
    'path_provider_android',
    'shared_preferences_android',
    'url_launcher_android',
  },
  TargetPlatform.iOS: {
    'file_selector_ios',
    'flutter_inappwebview_ios',
    'path_provider_foundation',
    'shared_preferences_foundation',
    'url_launcher_ios',
  },
  TargetPlatform.macOS: {
    'file_selector_macos',
    'flutter_inappwebview_macos',
    'flutter_secure_storage_macos',
    'path_provider_foundation',
    'screen_retriever_macos',
    'shared_preferences_foundation',
    'url_launcher_macos',
  },
  TargetPlatform.linux: {
    'file_selector_linux',
    'flutter_secure_storage_linux',
    'path_provider_linux',
    'screen_retriever_linux',
    'shared_preferences_linux',
    'url_launcher_linux',
  },
  TargetPlatform.fuchsia: {},
};

const _webOnlyPackages = <String>{
  'file_selector_web',
  'flutter_inappwebview_web',
  'flutter_secure_storage_web',
  'shared_preferences_web',
  'url_launcher_web',
};

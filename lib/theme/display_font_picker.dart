import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'display_font.dart';

/// The first preset is the reset choice. Only an explicit apply returns a font.
Future<DisplayFont?> showDisplayFontPicker({
  required BuildContext context,
  required DisplayFont current,
  List<DisplayFont> presets = const [DisplayFont.system],
  Future<void> Function(DisplayFont font)? onApply,
  DisplayFonts? fonts,
}) {
  assert(presets.isNotEmpty);
  return showDialog<DisplayFont>(
    context: context,
    builder: (_) => _FontPicker(
      current: current,
      onApply: onApply,
      presets: presets,
      fonts: fonts ?? DisplayFonts.instance,
    ),
  );
}

class _FontPicker extends StatefulWidget {
  const _FontPicker({
    required this.current,
    required this.onApply,
    required this.presets,
    required this.fonts,
  });

  final DisplayFont current;
  final Future<void> Function(DisplayFont font)? onApply;
  final List<DisplayFont> presets;
  final DisplayFonts fonts;

  @override
  State<_FontPicker> createState() => _FontPickerState();
}

class _FontPickerState extends State<_FontPicker> {
  late DisplayFont _draft = widget.current;
  bool _busy = false;
  bool _applying = false;
  String? _error;

  void _choose(DisplayFont font) {
    setState(() {
      _draft = font;
      _error = null;
    });
  }

  Future<DisplayFont?> _installed() async {
    final names = await widget.fonts.installedFamilies();
    if (!mounted || ModalRoute.of(context)?.isCurrent != true) return null;
    if (names.isEmpty) throw const FormatException('未找到可用字体');
    setState(() => _busy = false);
    final name = await showDialog<String>(
      context: context,
      builder: (_) => _InstalledFonts(names: names, current: _draft.family),
    );
    if (!mounted || name == null) return null;
    setState(() => _busy = true);
    return widget.fonts.useInstalled(name);
  }

  Future<void> _pick(Future<DisplayFont?> Function() select) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final font = await select();
      if (mounted && font != null) _choose(font);
    } on FormatException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) setState(() => _error = '字体加载失败，请重新选择');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _apply() async {
    if (_busy) return;
    setState(() {
      _busy = _applying = true;
      _error = null;
    });
    try {
      final saved = await widget.fonts.save(_draft);
      if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
      await widget.onApply?.call(saved);
      if (mounted && ModalRoute.of(context)?.isCurrent == true) {
        Navigator.of(context).pop(saved);
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = _applying = false;
          _error = '字体保存失败，请检查可用空间后重试';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final preview = TextStyle(
      inherit: false,
      fontFamily: _draft.family,
      fontFamilyFallback: displayFontFallback(_draft.family),
      fontSize: 16,
      height: 1.5,
      color: theme.colorScheme.onSurface,
      fontWeight: FontWeight.w400,
    );
    final windows = defaultTargetPlatform == TargetPlatform.windows;
    final minimum = Size(0, windows ? 40 : 44);
    return PopScope<DisplayFont>(
      canPop: !_applying,
      child: AlertDialog(
        title: const Text('界面字体'),
        scrollable: true,
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        constraints: const BoxConstraints(maxWidth: 480),
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                Semantics(
                  liveRegion: true,
                  child: Text(_draft.label, style: theme.textTheme.titleMedium),
                ),
                TextButton(
                  style: TextButton.styleFrom(minimumSize: minimum),
                  onPressed: _busy ? null : () => _choose(widget.presets.first),
                  child: const Text('恢复默认'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: theme.dividerColor),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '清风与明月',
                      style: preview.copyWith(
                        fontSize: 20,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text('山间有风，窗前有光。\nAa Bb Cc   0123456789', style: preview),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (widget.presets.length > 1)
                  for (final font in widget.presets)
                    ChoiceChip(
                      label: Text(font.label),
                      selected: font == _draft,
                      onSelected: _busy ? null : (_) => _choose(font),
                    ),
                if (windows)
                  OutlinedButton.icon(
                    icon: const Icon(Icons.font_download_outlined),
                    label: const Text('已安装字体'),
                    onPressed: _busy ? null : () => _pick(_installed),
                  ),
                OutlinedButton.icon(
                  icon: const Icon(Icons.folder_open_outlined),
                  label: const Text('选择字体文件'),
                  onPressed: _busy ? null : () => _pick(widget.fonts.pickFile),
                ),
              ],
            ),
            if (_busy) ...[
              const SizedBox(height: 12),
              const LinearProgressIndicator(),
            ],
            if (_error != null) ...[
              const SizedBox(height: 12),
              Semantics(
                liveRegion: true,
                child: Text(
                  _error!,
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: _applying ? null : () => Navigator.of(context).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: _busy ? null : _apply,
            child: const Text('应用'),
          ),
        ],
      ),
    );
  }
}

class _InstalledFonts extends StatefulWidget {
  const _InstalledFonts({required this.names, required this.current});

  final List<String> names;
  final String? current;

  @override
  State<_InstalledFonts> createState() => _InstalledFontsState();
}

class _InstalledFontsState extends State<_InstalledFonts> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final names = widget.names
        .where((name) => name.toLowerCase().contains(_query))
        .toList();
    return AlertDialog(
      title: const Text('已安装字体'),
      constraints: const BoxConstraints(maxWidth: 440),
      content: SizedBox(
        width: 392,
        height: 400,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              autofocus: true,
              decoration: const InputDecoration(
                hintText: '搜索字体',
                prefixIcon: Icon(Icons.search),
              ),
              onChanged: (value) =>
                  setState(() => _query = value.trim().toLowerCase()),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: names.isEmpty
                  ? const Center(child: Text('没有匹配的字体'))
                  : ListView.builder(
                      key: ValueKey(_query),
                      itemCount: names.length,
                      itemBuilder: (context, i) {
                        final name = names[i];
                        final selected = name == widget.current;
                        return ListTile(
                          selected: selected,
                          title: Text(name),
                          trailing: selected ? const Icon(Icons.check) : null,
                          onTap: () => Navigator.of(context).pop(name),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
      ],
    );
  }
}

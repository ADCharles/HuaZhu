import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../widgets/ecjtu_dialog.dart';
import '../widgets/ecjtu_text_field.dart';
import 'display_font.dart';

/// The first preset is the reset choice. Only an explicit apply returns a font.
Future<DisplayFont?> showDisplayFontPicker({
  required BuildContext context,
  required DisplayFont current,
  required List<DisplayFont> presets,
  DisplayFonts? fonts,
}) {
  assert(presets.isNotEmpty);
  return showEcjtuDialog<DisplayFont>(
    context: context,
    builder: (_) => _FontPicker(
      current: current,
      presets: presets,
      fonts: fonts ?? DisplayFonts.instance,
    ),
  );
}

class _FontPicker extends StatefulWidget {
  const _FontPicker({
    required this.current,
    required this.presets,
    required this.fonts,
  });

  final DisplayFont current;
  final List<DisplayFont> presets;
  final DisplayFonts fonts;

  @override
  State<_FontPicker> createState() => _FontPickerState();
}

class _FontPickerState extends State<_FontPicker> {
  late DisplayFont _draft = widget.current;
  bool _busy = false;
  String? _error;

  void _choose(DisplayFont font) {
    setState(() {
      _draft = font;
      _error = null;
    });
  }

  Future<DisplayFont?> _installed() async {
    final names = await widget.fonts.installedFamilies();
    if (!mounted) return null;
    if (names.isEmpty) throw const FormatException('未找到可用字体');
    setState(() => _busy = false);
    final name = await showEcjtuDialog<String>(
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
    setState(() => _busy = true);
    try {
      final saved = await widget.fonts.save(_draft);
      if (mounted && ModalRoute.of(context)?.isCurrent == true) {
        Navigator.of(context).pop(saved);
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = false;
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
    return EcjtuDialog(
      title: const Text('界面字体'),
      maxWidth: 480,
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
              EcjtuDialogAction(
                label: '恢复默认',
                minimumSize: minimum,
                onPressed: _busy ? null : () => _choose(widget.presets.first),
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
                    '今日课表',
                    style: preview.copyWith(
                      fontSize: 20,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '星期一  08:00–09:40\n大学英语  English  Aa 123',
                    style: preview,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final font in widget.presets)
                Semantics(
                  selected: font == _draft,
                  child: EcjtuDialogAction(
                    label: font.label,
                    minimumSize: minimum,
                    selected: font == _draft,
                    onPressed: _busy ? null : () => _choose(font),
                  ),
                ),
              if (windows)
                EcjtuDialogAction(
                  label: '已安装字体',
                  minimumSize: minimum,
                  onPressed: _busy ? null : () => _pick(_installed),
                ),
              EcjtuDialogAction(
                label: '选择字体文件',
                minimumSize: minimum,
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
        EcjtuDialogAction(
          label: '取消',
          minimumSize: minimum,
          onPressed: () => Navigator.of(context).pop(),
        ),
        EcjtuDialogAction(
          label: '应用',
          minimumSize: minimum,
          onPressed: _busy ? null : _apply,
        ),
      ],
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
    return EcjtuDialog(
      title: const Text('已安装字体'),
      maxWidth: 440,
      scrollContent: false,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          EcjtuTextField(
            autofocus: true,
            decoration: const InputDecoration(hintText: '搜索字体'),
            onChanged: (value) =>
                setState(() => _query = value.trim().toLowerCase()),
          ),
          const SizedBox(height: 12),
          if (names.isEmpty)
            const Text('没有匹配的字体')
          else
            Flexible(
              child: ListView.separated(
                key: ValueKey(_query),
                shrinkWrap: true,
                itemCount: names.length,
                separatorBuilder: (_, _) => const SizedBox(height: 6),
                itemBuilder: (context, i) => EcjtuDialogAction(
                  label: names[i],
                  minimumSize: const Size(0, 40),
                  selected: names[i] == widget.current,
                  onPressed: () => Navigator.of(context).pop(names[i]),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

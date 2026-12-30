import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart' show SchedulerBinding;
import '../../widgets/ecjtu_icon.dart';
import 'provider_models.dart';

class ServicePreset {
  const ServicePreset(
    this.name,
    this.icon,
    this.address, [
    this.protocol = AiProviderProtocol.chatCompletions,
  ]);
  final String name, icon, address;
  final AiProviderProtocol protocol;
  static const values = [
    ServicePreset(
      'DeepSeek',
      'deepseek-color',
      'https://api.deepseek.com',
      AiProviderProtocol.responses,
    ),
    ServicePreset(
      '通义千问',
      'qwen-color',
      'https://dashscope.aliyuncs.com/compatible-mode/v1',
      AiProviderProtocol.responses,
    ),
    ServicePreset(
      'Kimi',
      'kimi-color',
      'https://api.moonshot.cn/v1',
      AiProviderProtocol.responses,
    ),
    ServicePreset(
      '智谱 GLM',
      'zhipu-color',
      'https://open.bigmodel.cn/api/v1',
      AiProviderProtocol.responses,
    ),
    ServicePreset(
      '豆包',
      'doubao-color',
      'https://ark.cn-beijing.volces.com/api/v3',
      AiProviderProtocol.responses,
    ),
    ServicePreset(
      'MiniMax',
      'minimax-color',
      'https://api.minimax.cn/v1',
      AiProviderProtocol.responses,
    ),
    ServicePreset(
      '腾讯混元',
      'hunyuan-color',
      'https://tokenhub.tencentmaas.com/v1',
      AiProviderProtocol.responses,
    ),

    ServicePreset(
      'OpenAI',
      'openai',
      'https://api.openai.com/v1',
      AiProviderProtocol.responses,
    ),
    ServicePreset(
      'Claude',
      'claude-color',
      'https://api.anthropic.com',
      AiProviderProtocol.anthropicMessages,
    ),
    ServicePreset(
      'Gemini',
      'gemini-color',
      'https://generativelanguage.googleapis.com/v1beta/openai',
    ),
    ServicePreset(
      'Grok',
      'grok',
      'https://api.x.ai/v1',
      AiProviderProtocol.responses,
    ),
    ServicePreset(
      'Mistral',
      'mistral-color',
      'https://api.mistral.ai/v1',
      AiProviderProtocol.responses,
    ),
    ServicePreset(
      'OpenRouter',
      'openrouter',
      'https://openrouter.ai/api/v1',
      AiProviderProtocol.responses,
    ),
  ];
  static final _addresses = {for (final p in values) p.address: p};
  static final _hosts = {for (final p in values) Uri.parse(p.address).host: p};
  static String addressFor(String address, AiProviderProtocol protocol) {
    const deep = 'https://api.deepseek.com';
    final base = address.trim().replaceFirst(RegExp(r'/+$'), '');
    if (const {
      deep,
      '$deep/v1',
      '$deep/anthropic',
      '$deep/anthropic/v1',
    }.contains(base)) {
      return protocol == AiProviderProtocol.anthropicMessages
          ? '$deep/anthropic'
          : deep;
    }
    const glm = 'https://open.bigmodel.cn/api';
    if (base == '$glm/paas/v4' && protocol == AiProviderProtocol.responses)
      return '$glm/v1';
    if (base == '$glm/v1' && protocol == AiProviderProtocol.chatCompletions)
      return '$glm/paas/v4';
    return address;
  }

  static ServicePreset? lookup(String address) {
    final trimmed = address.trim();
    final exact = _addresses[trimmed];
    if (exact != null) return exact;
    final uri = Uri.tryParse(trimmed);
    if (uri == null || uri.scheme != 'https' || uri.userInfo.isNotEmpty)
      return null;
    final host = switch (uri.host) {
      'api.minimaxi.com' => 'api.minimax.cn',
      'api.hunyuan.cloud.tencent.com' => 'tokenhub.tencentmaas.com',
      final h when h.endsWith('.maas.aliyuncs.com') => 'dashscope.aliyuncs.com',
      final h => h,
    };
    return _hosts[host];
  }
}

class ServiceMark extends StatelessWidget {
  const ServiceMark(this.name, this.address, {super.key, this.size = 24})
    : _preset = null, _raster = null;

  ServiceMark.preset(ServicePreset preset, {super.key, this.size = 24, ui.Image? raster})
    : _raster = raster,
      name = preset.name,
      address = preset.address,
      _preset = preset;

  final ServicePreset? _preset;
  final ui.Image? _raster;
  final String name, address;
  final double size;

  static Future<void> prepare(bool Function() active, {
    required Map<String, ui.Image> logos,
    required int pixels,
    Iterable<String> configured = const [],
  }) async {
    if (!active()) return;
    final missing = {
      for (final preset in ServicePreset.values)
        if (pixels > 0 ? !logos.containsKey(preset.icon)
            : EcjtuIconPictures.read('provider-${preset.icon}') == null) preset,
    };
    if (missing.isEmpty) return;
    final ordered = {
      ...configured
          .map(ServicePreset.lookup)
          .whereType<ServicePreset>()
          .where(missing.contains),
      ...missing,
    };
    for (final preset in ordered) {
      final name = 'provider-${preset.icon}';
      if (logos.containsKey(preset.icon)) continue;
      if (!active()) return;
      try {
        // A queued idle task keeps reposting zero-delay callbacks while a
        // transition is ticking. Yield to the frame that finishes it instead.
        final scheduler = SchedulerBinding.instance;
        do {
          await scheduler.endOfFrame;
          if (!active()) return;
        } while (scheduler.transientCallbackCount != 0);
        if (pixels > 0) {
          final image = await EcjtuIconPictures.rasterize(name, pixels);
          if (!active() || logos.containsKey(preset.icon)) {
            image.dispose();
          } else {
            logos[preset.icon] = image;
          }
        } else if (EcjtuIconPictures.read(name) == null) {
          await EcjtuIconPictures.load(name);
        }
      } catch (_) {
        // A failed prefetch may be retried when the row is mounted.
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final preset = _preset ?? ServicePreset.lookup(address);
    final raster = _raster;
    if (raster != null && preset != null &&
        raster.width == (MediaQuery.devicePixelRatioOf(context) * size).ceil()) {
      final original = preset.icon.endsWith('-color');
      final image = RawImage(
        image: raster,
        width: size,
        height: size,
        color: original ? null : Theme.of(context).colorScheme.onSurface,
        colorBlendMode: BlendMode.srcIn,
      );
      return original ? image : Semantics(label: 'provider-${preset.icon}', child: image);
    }
    if (preset != null && preset.icon.endsWith('-color')) {
      return EcjtuIcon.original('provider-${preset.icon}', size: size);
    }
    final ink = Theme.of(context).colorScheme.onSurface;
    if (preset != null) {
      return EcjtuIcon('provider-${preset.icon}', size: size, color: ink);
    }
    final letters = name.trim().characters;
    return SizedBox.square(
      dimension: size,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: ink.withValues(alpha: .08),
          shape: BoxShape.circle,
        ),
        child: Center(
          child: Text(
            letters.isEmpty ? '·' : letters.first.toUpperCase(),
            style: TextStyle(
              fontSize: size * .56,
              color: ink,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}

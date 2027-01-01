import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../update/update_models.dart';
import 'provider_models.dart';

class AiProviderModelCatalog {
  AiProviderModelCatalog({Future<SharedPreferences> Function()? preferences})
    : _preferences = preferences ?? SharedPreferences.getInstance;
  static const preferencesKey = 'ecjtu.ai.model.catalog.v1';
  final Future<SharedPreferences> Function() _preferences;
  late final Future<void> _upgrade = _clearLegacyCatalog();
  Future<void> _clearLegacyCatalog() async {
    try {
      final prefs = await _preferences();
      if (prefs.containsKey(preferencesKey)) await prefs.remove(preferencesKey);
    } catch (_) {}
  }

  final _memory = <String, List<String>>{};

  String _identity(AiProviderConfig config) => sha256Bytes(
    utf8.encode(
      '${config.serviceId.isEmpty || config.serviceId == 'legacy' ? '' : '${config.serviceId}|'}${config.protocol.name}|${config.endpointIdentity}',
    ),
  );

  List<String> _normalize(Iterable<Object?> values, AiProviderConfig config) {
    final models =
        values
            .whereType<String>()
            .where(
              (name) =>
                  name.trim().isNotEmpty &&
                  name.length <= 256 &&
                  !name.contains(RegExp(r'[\x00-\x1f]')) &&
                  (config.apiKey.isEmpty || !name.contains(config.apiKey)),
            )
            .map((name) => name.trim())
            .toSet()
            .take(1000)
            .toList()
          ..sort();
    return List.unmodifiable(models);
  }

  Future<List<String>> load(AiProviderConfig config) async {
    await _upgrade;
    return _memory[_identity(config)] ?? const [];
  }

  Future<List<String>> remember(
    AiProviderConfig config,
    Iterable<String> models,
  ) async {
    await _upgrade;
    return _memory[_identity(config)] = _normalize(models, config);
  }
}

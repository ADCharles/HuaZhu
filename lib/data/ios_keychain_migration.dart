import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Copy protected material across the former and current app identities.
/// Current values win; the original Keychain items are never removed.
class IosKeychainMigration {
  static const marker = 'ecjtu.ios.legacy-keychain-migrated.v1';
  static const memoryKey = 'ecjtu.ai.chat.memory.key.v1';
  static const recoveryKeys = 'ecjtu.ai.chat.memory.recovery.keys.v1';

  static Future<void> migrate({
    required FlutterSecureStorage storage,
    required String currentGroup,
    required String legacyGroup,
  }) async {
    if (legacyGroup.isEmpty ||
        legacyGroup.contains(r'$') ||
        currentGroup == legacyGroup)
      return;
    final current = IOSOptions(groupId: currentGroup);
    final legacy = IOSOptions(groupId: legacyGroup);
    if (await storage.read(key: marker, iOptions: current) == '1') return;
    final old = await storage.readAll(iOptions: legacy);
    // An inaccessible/empty legacy group may become available on a later run.
    if (old.isEmpty) return;
    Future<void> copy(String key, String value) async {
      await storage.write(key: key, value: value, iOptions: current);
      if (await storage.read(key: key, iOptions: current) != value) {
        throw const FormatException('Keychain migration verification failed');
      }
    }

    for (final entry in old.entries) {
      final key = entry.key;
      if (!(key.startsWith('ecjtu.auth.credential.') ||
          key.startsWith('ecjtu.auth.sessions.') ||
          key == memoryKey ||
          key == recoveryKeys))
        continue;
      final saved = await storage.read(key: key, iOptions: current);
      if (saved == null) {
        await copy(key, entry.value);
      } else if (key == memoryKey && saved != entry.value) {
        final raw = await storage.read(key: recoveryKeys, iOptions: current);
        final ring = <String>{
          if (raw != null) ...List<String>.from(jsonDecode(raw) as List),
          entry.value,
        };
        await copy(recoveryKeys, jsonEncode(ring.toList()));
      } else if (key == recoveryKeys) {
        final ring = <String>{
          ...List<String>.from(jsonDecode(saved) as List),
          ...List<String>.from(jsonDecode(entry.value) as List),
        };
        await copy(key, jsonEncode(ring.toList()));
      } else if (key == 'ecjtu.auth.credential.index') {
        final ids = <String>{
          ...List<String>.from(jsonDecode(saved) as List),
          ...List<String>.from(jsonDecode(entry.value) as List),
        };
        await copy(key, jsonEncode(ids.toList()));
      } else if (key.startsWith('ecjtu.auth.sessions.')) {
        final before = jsonDecode(entry.value) as Map;
        final now = jsonDecode(saved) as Map;
        await copy(key, jsonEncode({...before, ...now}));
      }
    }
    await copy(marker, '1');
  }
}

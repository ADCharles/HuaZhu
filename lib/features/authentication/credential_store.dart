import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../../data/serialized_secure_storage.dart';

import '../../data/app_models.dart';
import 'account_store.dart';

class StoredCredentials {
  const StoredCredentials({
    required this.studentId,
    required this.casPassword,
    required this.jwxtPassword,
    required this.authMode,
  });

  final String studentId;
  final String casPassword;
  final String jwxtPassword;
  final AuthMode authMode;

  String passwordFor(AuthMode mode) =>
      mode == AuthMode.jwxt ? jwxtPassword : casPassword;
}

class CredentialStore {
  const CredentialStore({FlutterSecureStorage? storage})
    : _storage = storage ?? const SerializedSecureStorage();

  static const _indexKey = 'ecjtu.auth.credential.index';
  static const _keyPrefix = 'ecjtu.auth.credential.';
  final FlutterSecureStorage _storage;

  Future<StoredCredentials?> read(String studentId) async {
    final target = studentId.trim();
    if (target.isEmpty) return null;
    final raw = await _storage.read(key: _key(target));
    if (raw == null || raw.isEmpty) return null;
    try {
      final value = jsonDecode(raw);
      if (value is! Map) return null;
      final id = value['studentId']?.toString().trim() ?? '';
      if (id != target) return null;
      var casPassword = value['casPassword']?.toString() ?? '';
      var jwxtPassword = value['jwxtPassword']?.toString() ?? '';
      if (casPassword.isEmpty != jwxtPassword.isEmpty) {
        final shared = casPassword.isNotEmpty ? casPassword : jwxtPassword;
        casPassword = shared;
        jwxtPassword = shared;
        try {
          await _storage.write(
            key: _key(target),
            value: jsonEncode({
              ...value,
              'casPassword': casPassword,
              'jwxtPassword': jwxtPassword,
            }),
          );
        } catch (_) {}
      }
      return StoredCredentials(
        studentId: id,
        casPassword: casPassword,
        jwxtPassword: jwxtPassword,
        authMode: _authMode(value['authMode']),
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> save({
    required String studentId,
    required AuthMode authMode,
    String? password,
    bool remember = true,
    bool updateExisting = true,
  }) async {
    final target = studentId.trim();
    if (target.isEmpty) return;
    if (!remember) {
      await remove(target);
      return;
    }
    final existing = await read(target);
    var casPassword = existing?.casPassword ?? '';
    var jwxtPassword = existing?.jwxtPassword ?? '';
    final value = password ?? '';
    if (updateExisting || existing == null) {
      if (authMode == AuthMode.jwxt) {
        if (value.isNotEmpty) jwxtPassword = value;
      } else if (value.isNotEmpty) {
        casPassword = value;
      }
    }
    if (existing == null) {
      if (casPassword.isEmpty && value.isNotEmpty) casPassword = value;
      if (jwxtPassword.isEmpty && value.isNotEmpty) jwxtPassword = value;
    }
    if (casPassword.isEmpty && jwxtPassword.isEmpty) return;
    await _storage.write(
      key: _key(target),
      value: jsonEncode({
        'version': 1,
        'studentId': target,
        'casPassword': casPassword,
        'jwxtPassword': jwxtPassword,
        'authMode': authMode.storageValue,
      }),
    );
    final ids = await _readIndex();
    if (!ids.contains(target)) {
      ids.add(target);
      await _writeIndex(ids);
    }
  }

  Future<List<AccountCredentialStatus>> listStatus(
    Iterable<AccountIdentity> accounts,
  ) async {
    final result = <AccountCredentialStatus>[];
    for (final account in accounts) {
      final stored = await read(account.studentId);
      result.add(
        AccountCredentialStatus(
          studentId: account.studentId,
          authMode: account.authMode,
          hasCasPassword: stored?.casPassword.isNotEmpty ?? false,
          hasJwxtPassword: stored?.jwxtPassword.isNotEmpty ?? false,
        ),
      );
    }
    return result;
  }

  Future<void> remove(String studentId) async {
    final target = studentId.trim();
    if (target.isEmpty) return;
    await _storage.delete(key: _key(target));
    final ids = await _readIndex()
      ..remove(target);
    await _writeIndex(ids);
  }

  Future<void> clear() async {
    final ids = await _readIndex();
    for (final studentId in ids) {
      await _storage.delete(key: _key(studentId));
    }
    await _storage.delete(key: _indexKey);
  }

  Future<List<String>> _readIndex() async {
    final raw = await _storage.read(key: _indexKey);
    if (raw == null || raw.isEmpty) return <String>[];
    try {
      final value = jsonDecode(raw);
      if (value is! List) return <String>[];
      return value
          .map((item) => item.toString().trim())
          .where((item) => item.isNotEmpty)
          .toSet()
          .toList();
    } catch (_) {
      return <String>[];
    }
  }

  Future<void> _writeIndex(List<String> ids) async {
    if (ids.isEmpty) {
      await _storage.delete(key: _indexKey);
    } else {
      await _storage.write(key: _indexKey, value: jsonEncode(ids));
    }
  }

  String _key(String studentId) =>
      '$_keyPrefix${base64Url.encode(utf8.encode(studentId))}';

  AuthMode _authMode(Object? value) {
    for (final mode in AuthMode.values) {
      if (mode.storageValue == value?.toString()) return mode;
    }
    return AuthMode.cas;
  }
}

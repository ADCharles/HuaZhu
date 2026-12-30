import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../data/app_models.dart';
import 'authentication_models.dart';

class AccountStore {
  static const _key = 'ecjtu.auth.accounts';
  static const _signedOutKey = 'ecjtu.auth.signed_out';

  Future<List<AccountIdentity>> readAll() async {
    final preferences = await SharedPreferences.getInstance();
    final raw = preferences.getString(_key);
    if (raw == null || raw.isEmpty) return const <AccountIdentity>[];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return const <AccountIdentity>[];
      final values = decoded['accounts'];
      if (values is! List) return const <AccountIdentity>[];
      return values
          .map(AccountIdentity.fromJson)
          .whereType<AccountIdentity>()
          .fold<List<AccountIdentity>>(<AccountIdentity>[], (result, value) {
            if (result.every((item) => item.studentId != value.studentId)) {
              result.add(value);
            }
            return result;
          });
    } on FormatException {
      return const <AccountIdentity>[];
    }
  }

  Future<AccountIdentity?> active() async {
    final preferences = await SharedPreferences.getInstance();
    final accounts = await readAll();
    if (accounts.isEmpty) return null;
    String activeId = '';
    final raw = preferences.getString(_key);
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) activeId = decoded['activeId']?.toString() ?? '';
      } catch (_) {
        activeId = '';
      }
    }
    return accounts.cast<AccountIdentity?>().firstWhere(
      (account) => account!.studentId == activeId,
      orElse: () => accounts.first,
    );
  }

  Future<AccountIdentity> upsert(
    AccountIdentity identity, {
    bool makeActive = true,
  }) async {
    final accounts = await readAll();
    final previous = accounts.cast<AccountIdentity?>().firstWhere(
      (account) => account!.studentId == identity.studentId,
      orElse: () => null,
    );
    final merged = identity.copyWith(
      calendarUrl: identity.calendarUrl.isNotEmpty
          ? identity.calendarUrl
          : previous?.calendarUrl,
      className: identity.className.isNotEmpty
          ? identity.className
          : previous?.className,
      enrollmentStatus: identity.enrollmentStatus.isNotEmpty
          ? identity.enrollmentStatus
          : previous?.enrollmentStatus,
    );
    final next = [
      for (final account in accounts)
        if (account.studentId != merged.studentId) account,
      merged,
    ];
    await _write(next, makeActive ? merged.studentId : (await _activeId()));
    return merged;
  }

  Future<AccountIdentityReconciliation> reconcileIdentity(
    AccountIdentity identity, {
    bool makeActive = true,
  }) async {
    final target = identity.studentId.trim();
    if (target.isEmpty) {
      throw const FormatException('账号标识不能为空');
    }
    final accounts = await readAll();
    final previous = accounts.cast<AccountIdentity?>().firstWhere(
      (account) => account!.studentId == target,
      orElse: () => null,
    );
    final studentName = identity.studentName.trim();
    final alias =
        studentName.isNotEmpty &&
            studentName != target &&
            accounts.any((account) => account.studentId == studentName)
        ? studentName
        : '';
    final aliasAccount = alias.isEmpty
        ? null
        : accounts.cast<AccountIdentity?>().firstWhere(
            (account) => account!.studentId == alias,
            orElse: () => null,
          );
    final canonical = identity.copyWith(
      className: identity.className.isNotEmpty
          ? identity.className
          : previous?.className ?? aliasAccount?.className,
      enrollmentStatus: identity.enrollmentStatus.isNotEmpty
          ? identity.enrollmentStatus
          : previous?.enrollmentStatus ?? aliasAccount?.enrollmentStatus,
      studentName: studentName.isEmpty
          ? previous?.studentName ?? aliasAccount?.studentName ?? ''
          : studentName,
      calendarUrl: identity.calendarUrl.trim().isNotEmpty
          ? identity.calendarUrl
          : previous?.calendarUrl.trim().isNotEmpty == true
          ? previous!.calendarUrl
          : aliasAccount?.calendarUrl ?? '',
    );
    final next = [
      for (final account in accounts)
        if (account.studentId != target && account.studentId != alias) account,
      canonical,
    ];
    var activeId = makeActive ? target : await _activeId();
    if (activeId == alias) activeId = target;
    await _write(next, activeId);
    if (alias.isNotEmpty) await setSignedOut(alias, false);
    return AccountIdentityReconciliation(
      identity: canonical,
      aliasStudentId: alias,
    );
  }

  Future<AccountIdentity?> setCalendarUrl(
    String studentId,
    String calendarUrl,
  ) async {
    final target = studentId.trim();
    if (target.isEmpty) return null;
    final accounts = await readAll();
    AccountIdentity? updated;
    final normalized = _normalizeCalendarUrl(calendarUrl);
    final next = accounts
        .map((account) {
          if (account.studentId != target) return account;
          updated = account.copyWith(calendarUrl: normalized);
          return updated!;
        })
        .toList(growable: false);
    if (updated == null) return null;
    await _write(next, await _activeId());
    return updated;
  }

  String _normalizeCalendarUrl(String value) {
    final text = value.trim();
    if (text.isEmpty) return '';
    final uri = Uri.tryParse(text);
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) return text;
    final query = <String, String>{
      for (final entry in uri.queryParameters.entries)
        if (entry.key != 'date') entry.key: entry.value,
    };
    return uri.replace(queryParameters: query).toString();
  }

  Future<void> setActive(String studentId) async {
    final accounts = await readAll();
    if (accounts.every((account) => account.studentId != studentId)) {
      throw StateError('账号不存在');
    }
    await _write(accounts, studentId);
  }

  Future<void> remove(String studentId) async {
    final accounts = await readAll();
    final next = accounts
        .where((account) => account.studentId != studentId)
        .toList(growable: false);
    final current = await _activeId();
    final activeId = current == studentId
        ? (next.isEmpty ? '' : next.first.studentId)
        : current;
    await _write(next, activeId);
  }

  Future<void> clear() async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.remove(_key);
    await preferences.remove(_signedOutKey);
  }

  Future<bool> isSignedOut(String studentId) async {
    final preferences = await SharedPreferences.getInstance();
    return preferences.getStringList(_signedOutKey)?.contains(studentId) ??
        false;
  }

  Future<void> setSignedOut(String studentId, bool value) async {
    final target = studentId.trim();
    if (target.isEmpty) return;
    final preferences = await SharedPreferences.getInstance();
    final ids = preferences.getStringList(_signedOutKey) ?? <String>[];
    if (value) {
      if (!ids.contains(target)) ids.add(target);
    } else {
      ids.remove(target);
    }
    if (ids.isEmpty) {
      await preferences.remove(_signedOutKey);
    } else {
      await preferences.setStringList(_signedOutKey, ids);
    }
  }

  Future<String> _activeId() async {
    final preferences = await SharedPreferences.getInstance();
    final raw = preferences.getString(_key);
    if (raw == null || raw.isEmpty) return '';
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map ? decoded['activeId']?.toString() ?? '' : '';
    } catch (_) {
      return '';
    }
  }

  Future<void> _write(List<AccountIdentity> accounts, String activeId) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(
      _key,
      jsonEncode({
        'version': 1,
        'activeId': activeId,
        'accounts': accounts.map((account) => account.toJson()).toList(),
      }),
    );
  }
}

class AccountCredentialStatus {
  const AccountCredentialStatus({
    required this.studentId,
    required this.authMode,
    required this.hasCasPassword,
    required this.hasJwxtPassword,
  });

  final String studentId;
  final AuthMode authMode;
  final bool hasCasPassword;
  final bool hasJwxtPassword;

  bool get hasPassword =>
      authMode == AuthMode.jwxt ? hasJwxtPassword : hasCasPassword;
}

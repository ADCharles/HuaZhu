import 'dart:convert';
import 'dart:typed_data';

import 'package:pointycastle/export.dart';

import '../../data/session_store.dart';

class MobileContainerAuthorization {
  const MobileContainerAuthorization(this.session);

  final SessionSnapshot session;
  static const userInfoKey = 'mobile_user_info';
  static const cloudConfigKey = 'mobile_cloud_config';
  static const ticketsKey = 'mobile_tgt_info';

  static Object? normalizeTickets(Object? value, int timestamp) => null;

  static Object? decode(Object? value) => null;

  Map<String, dynamic> get cloudConfig => {};
  Map<String, dynamic> get userInfo => {};
  String get domain => '';
  String get serverAuthority => '';

  String sign(String originalUrl, String launchUrl, {int? timestamp}) => '';

  Map<String, Object?> identity(int timestamp) => {};

  List<Map<String, Object?>> cookiesFor(Uri target) => [];

  static String defaultCookiePath(Uri target) => '';

  static String appendQuery(String rawUrl, Map<String, String> fields) => '';

}

extension on String {
  String? get takeIfNotEmpty => isEmpty ? null : this;
}

import 'dart:convert';
import '../../data/app_models.dart';
import '../../data/school_http_client.dart';
import '../../data/service_contract.dart';

SchoolRequest mobileLoginRequest({
  required bool ios,
  required String studentId,
  required String password,
  required Map<String, String> identity,
  String captcha = '',
}) => throw StateError('暂无本地数据');

SchoolRequest iosMobileLoginPublicKeyRequest({
  required String studentId,
  required Map<String, String> identity,
}) => throw StateError('暂无本地数据');

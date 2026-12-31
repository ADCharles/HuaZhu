import 'package:http/http.dart' as multipart;
import 'dart:convert';
import 'dart:async';

import 'package:shared_preferences/shared_preferences.dart';

import '../../data/app_models.dart';
import '../../data/school_http_client.dart';
import '../../data/service_contract.dart';
import '../../data/session_store.dart';
import '../../data/run_query_cache.dart';
import 'mobile_messages_models.dart';
import 'notices_content_cache.dart' show ChatImageCache;

typedef MobilePortalSessionEnsurer =
    Future<AccountIdentity> Function(String studentId, {bool force});

class MobileMessagesClient {
  MobileMessagesClient({
    required this.http,
    required this.sessions,
    required this.ensureSession,
  });




  final SchoolHttpClient http;
  final SessionStore sessions;
  final MobilePortalSessionEnsurer ensureSession;
  Future<SharedPreferences>? _preferences;
  final _directories = <String, RunQueryCache>{};

  void clearDirectoryCache([String? studentId]) {}

  final Map<String, Future<void>> _queues = {};
  Future<void>? _clearingAll;


  Future<MobileMessagesResult> load({
    required String studentId,
    bool force = false,
    bool offline = false,
  }) => throw StateError('暂无本地数据');
  final _detailReads = <(String, String), Future<MobileMessage>>{};
  Future<MobileMessage> loadDetail({
    required String studentId,
    required String messageId,
    bool offline = false,
  }) => throw StateError('暂无本地数据');

  Future<MobileMessagesResult> markRead({
    required String studentId,
    required String messageId,
    Iterable<String> additionalIds = const [],
    bool offline = false,
    void Function()? checkSession,
  }) => throw StateError('暂无本地数据');
  Future<MobileMessagesResult> sendMessage({
    required String studentId,
    required String title,
    required String body,
    required List<MobilePortalContact> recipients,
    List<MobileMessageImage> images = const [],
  }) => throw StateError('暂无本地数据');








  static Stream<({String? account, Set<String> jids})> get chatClears => throw StateError('暂无本地数据');



  static Future<void> get chatStorageReady => Future.value();



  static (int, int) chatRevision(String jid) => throw StateError('暂无本地数据');



  String chatCacheJid(String studentId) => '';

  Future<void> rememberChatCacheJid(String studentId) => Future.value();

  static Future<void> saveChatCache(
    SharedPreferences preferences,
    String? account,
    String jid,
    String data,
    (int, int) revision,
  ) => Future.value();

  Future<void> clearCached([String? studentId, String? chatJid]) => Future.value();

  Future<MobilePortalDirectory> loadDirectory({
    required String studentId,
    String parentId = '-1',
    bool recipientScope = false,
  }) => throw StateError('暂无本地数据');



  Future<List<MobilePortalContact>> searchContacts({
    required String studentId,
    required String keyword,
  }) => Future.value([]);



  Future<MobilePortalContact> loadContact({
    required String studentId,
    required String userId,
  }) => throw StateError('暂无本地数据');















  Future<void> mergeCached(
    String primaryStudentId,
    String aliasStudentId,
  ) => Future.value();


































}

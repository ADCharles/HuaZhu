import 'client_data.dart';
import 'package:flutter/foundation.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_models.dart';
import 'request_transport.dart';
import 'session_store.dart';
import 'http_cookie_jar.dart';
import 'network_diagnostics.dart';
import 'network_activity.dart';
import 'school_network_exception.dart';
import 'school_tls_context.dart';
import 'school_tls_diagnostics.dart';
import 'developer_api_config.dart';
import 'ios_mobile_request_signer.dart';
import 'ai_network_attribution.dart';
import 'ai_calendar_request_policy.dart';

class SchoolRequest {
  const SchoolRequest({
    required this.method,
    required this.uri,
    required this.partition,
    this.studentId,
    this.headers = const <String, String>{},
    this.body,
    this.bodyBytes,
    this.followRedirects = true,
    this.scopedCookiesOnly = false,
    this.sessionOverride,
    this.captureSession = true,
    this.timeout = const Duration(seconds: 30),
    this.idleTimeout,
  });

  final String method;
  final Uri uri;
  final SessionPartition partition;
  final String? studentId;
  final Map<String, String> headers;
  final String? body;
  final Uint8List? bodyBytes;
  final bool followRedirects;
  final bool scopedCookiesOnly;
  final SessionSnapshot? sessionOverride;
  final bool captureSession;
  final Duration timeout;
  final Duration? idleTimeout;
}

class SchoolResponse {
  SchoolResponse({
    required this.statusCode,
    required this.uri,
    required Map<String, String> headers,
    required this.bytes,
    DateTime? fetchedAt,
  }) : fetchedAt = fetchedAt ?? DateTime.now(),
       headers = Map<String, String>.unmodifiable(<String, String>{
         for (final entry in headers.entries)
           entry.key.toLowerCase(): entry.value,
       });

  final int statusCode;
  final DateTime fetchedAt;
  final Uri uri;

  /// 响应头统一按小写键保存：真实服务器对 `Set-Cookie`、`Location` 等
  /// 响应头的大小写写法并不统一，调用方需要能按小写稳定取值。
  final Map<String, String> headers;

  final Uint8List bytes;

  bool get isHttpSuccess => statusCode >= 200 && statusCode < 300;

  String get text => utf8.decode(bytes, allowMalformed: true);

  dynamic get jsonBody => jsonDecode(text);
}

class _AcademicQuery {
  _AcademicQuery(this.studentId, this.feature);

  final String? studentId;
  final String feature;
  bool allowDisk = true;
  late final Future<SchoolResponse> pending;
  DateTime? fetchedAt;

  static bool fresh(DateTime fetched, Duration lifetime) {
    final age = DateTime.now().difference(fetched);
    return !age.isNegative && age < lifetime;
  }
}

class _AcademicMemory {
  _AcademicMemory() {
    _instances.removeWhere((ref) => ref.target == null);
    _instances.add(WeakReference(this));
  }

  // 各客户端不共享响应，但失效必须同时阻止其他客户端的旧请求回写。
  static final _instances = <WeakReference<_AcademicMemory>>[];
  static Iterable<_AcademicMemory> get active =>
      _instances.map((ref) => ref.target).whereType<_AcademicMemory>();

  final queries = <String, _AcademicQuery>{};
  final archives = <(String?, String), Future<SchoolResponse>>{};
}

class _AcademicInvalidation {
  final features = <String>{};
  final dropDisk = <bool Function(String)>[];
  bool allFeatures = false;
  bool archives = false;
  late final Future<void> done;
}

class SchoolHttpClient {
  SchoolHttpClient({SessionStore? sessions, http.Client? transport, bool? ios})
    : _ios = ios ?? Platform.isIOS,
      _sessions = sessions ?? MemorySessionStore(),
      _transport = transport {
    configureNetwork();
  }

  final bool _ios;
  final SessionStore _sessions;
  final http.Client? _transport;
  final _iosMobileSigner = IosMobileRequestSigner();
  AiNetworkAttribution? aiNetwork;
  bool networkDisabled = false;
  Future<void> Function(String studentId)? recoverAcademicSession;
  void Function(String studentId, bool accepted)? onAcademicSessionRecovered;
  http.Client? _client;
  String? _networkConfiguration;
  late final _academicMemory = _AcademicMemory();
  static final _pendingInvalidations = <String?, _AcademicInvalidation>{};
  Duration academicQueryLifetime = const Duration(minutes: 5);
  bool academicQueryPersistent = false;
  Duration Function(String feature)? academicLifetimeFor;
  bool Function(String feature)? academicPersistentFor;
  String _queryFeature(SchoolRequest request) =>
      AiNetworkAttribution.featureFor(request.uri, request.partition);
  Duration _queryLifetime(String feature) =>
      academicLifetimeFor?.call(feature) ?? academicQueryLifetime;
  bool _queryPersistent(String feature) =>
      academicPersistentFor?.call(feature) ?? academicQueryPersistent;

  // 各客户端共用同一份偏好。索引只保存归属，和写入、删除共用串行队列。
  static final _academicIndexes = Expando<Map<String, (String?, String?)>>();
  static Future<void> _academicCacheMutation = Future<void>.value();
  static Future<void> _queueAcademicCacheMutation(
    Future<void> Function() operation,
  ) {
    final result = _academicCacheMutation.then((_) => operation());
    _academicCacheMutation = result.catchError((Object _) {});
    return result;
  }

  static const _academicCachePrefix = 'ecjtu.cache.academic_query.';
  static const _archivePrefix = 'ecjtu.cache.academic_archive.';
  final academicQueryRevision = ValueNotifier<int>(0);

  void clearAcademicQueryCache() {
    for (final memory in _AcademicMemory.active) {
      memory.queries.clear();
    }
    unawaited(_queueAcademicCacheMutation(_clearPersistedAcademicQueries));
    academicQueryRevision.value++;
  }

  void invalidateAcademicFeature(String feature, {required String? studentId}) {
    for (final memory in _AcademicMemory.active) {
      memory.queries.removeWhere(
        (_, query) => query.studentId == studentId && query.feature == feature,
      );
    }
    _invalidateAcademicQueries(studentId).features.add(feature);
  }

  Future<void> updateAcademicRetention(
    String studentId, {
    required bool Function(String feature) disabled,
    required bool Function(String feature) diskDisabled,
  }) {
    for (final memory in _AcademicMemory.active) {
      memory.queries.removeWhere((_, query) {
        if (query.studentId != studentId) return false;
        if (disabled(query.feature)) return true;
        if (diskDisabled(query.feature)) query.allowDisk = false;
        return false;
      });
    }
    final batch = _invalidateAcademicQueries(studentId);
    batch.dropDisk.add((key) => disabled(key) || diskDisabled(key));
    return batch.done;
  }

  Future<void> clearAcademicQueryCacheForAccount(String studentId) {
    return invalidateAccountQueries(studentId, includeArchives: true);
  }

  Future<void> invalidateAccountQueries(
    String studentId, {
    bool includeArchives = false,
    bool notify = false,
  }) {
    final target = studentId.trim();
    if (target.isEmpty) return Future<void>.value();
    for (final memory in _AcademicMemory.active) {
      memory.queries.removeWhere((_, query) => query.studentId == target);
    }
    final batch = _invalidateAcademicQueries(target)..allFeatures = true;
    if (notify) academicQueryRevision.value++;
    return includeArchives ? clearArchivedAcademicQueries(target) : batch.done;
  }

  Future<void> clearArchivedAcademicQueries(String studentId) {
    for (final memory in _AcademicMemory.active) {
      memory.archives.removeWhere((key, _) => key.$1 == studentId);
    }
    final batch = _invalidateAcademicQueries(studentId)..archives = true;
    return batch.done;
  }

  _AcademicInvalidation _invalidateAcademicQueries(String? studentId) {
    return _pendingInvalidations.putIfAbsent(studentId, () {
      final batch = _AcademicInvalidation();
      batch.done = _queueAcademicCacheMutation(() {
        _pendingInvalidations.remove(studentId);
        return _removeAcademicQueries(studentId, batch);
      });
      return batch;
    });
  }

  Uri _stableAcademicUri(SchoolRequest request) => request.uri.replace(
      queryParameters: {
        for (final e in request.uri.queryParameters.entries)
          if (e.key != 'rm' && e.key != '_') e.key: e.value,
      },
    );

  String _academicQueryKey(SchoolRequest request) {
    // 教务考试接口每次请求都会附加随机数和毫秒时间戳。
    final uri = request.uri.path == '/sample/23e8eccbfa'
        ? _stableAcademicUri(request)
        : request.uri;
    return jsonEncode([
      request.studentId,
      request.partition.name,
      request.method,
      DeveloperApiConfig.rewrite(uri).toString(),
      request.body,
      request.headers,
      if (request.timeout != const Duration(seconds: 30))
        request.timeout.inMilliseconds,
    ]);
  }

  // 传输层只能检查响应外形。业务解析失败时，按原请求只丢弃这一条。
  void discardAcademicQuery(SchoolRequest request, {String? archiveBeforeTerm}) {
    if (_isArchivedTerm(request, archiveBeforeTerm)) {
      final diskKey = _academicArchiveKey(request);
      _academicMemory.archives.remove((request.studentId, diskKey));
      unawaited(_queueAcademicCacheMutation(() async {
        final prefs = await SharedPreferences.getInstance();
        await prefs.remove(diskKey);
      }));
      return;
    }
    final key = _academicQueryKey(request);
    if (_academicMemory.queries.remove(key) == null) return;
    final diskKey = _persistedAcademicKey(key);
    unawaited(_queueAcademicCacheMutation(() async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(diskKey);
      _academicIndexes[prefs]?.remove(diskKey);
    }));
  }

  bool _isArchivedTerm(SchoolRequest request, String? archiveBeforeTerm) {
    final term = archiveBeforeTerm == null
        ? null
        : request.uri.queryParameters['term'] ??
              (request.body == null
                  ? null
                  : Uri.splitQueryString(request.body!)['term']);
    final validTerm = RegExp(r'^20\d{2}\.[12]$');
    return term != null &&
        archiveBeforeTerm != null &&
        validTerm.hasMatch(term) &&
        validTerm.hasMatch(archiveBeforeTerm) &&
        term.compareTo(archiveBeforeTerm) < 0;
  }

  Future<SchoolResponse> sendAcademicQuery(
    SchoolRequest request, {
    String? archiveBeforeTerm,
  }) {
    if (_isArchivedTerm(request, archiveBeforeTerm)) {
      return _archivedAcademicQuery(request);
    }
    final key = _academicQueryKey(request);
    final existing = _academicMemory.queries[key];
    if (existing != null) {
      final fetched = existing.fetchedAt;
      if (fetched == null ||
          _AcademicQuery.fresh(fetched, _queryLifetime(existing.feature))) {
        return existing.pending;
      }
    }
    final query = _AcademicQuery(request.studentId, _queryFeature(request));
    _academicMemory.queries[key] = query;
    query.pending = _readAcademicQuery(key, request, query);
    return query.pending;
  }

  String _academicArchiveKey(SchoolRequest request) {
    final stableUri = _stableAcademicUri(request);
    final identity = jsonEncode([
      request.studentId,
      request.partition.name,
      request.method,
      stableUri.toString(),
      request.body,
      if (request.timeout != const Duration(seconds: 30))
        request.timeout.inMilliseconds,
    ]);
    return '$_archivePrefix${sha256.convert(utf8.encode(identity))}';
  }

  Future<SchoolResponse> _archivedAcademicQuery(SchoolRequest request) {
    final diskKey = _academicArchiveKey(request);
    final key = (request.studentId, diskKey);
    late final Future<SchoolResponse> pending;
    final archives = _academicMemory.archives;
    bool current() => identical(archives[key], pending);
    pending = archives.putIfAbsent(key, () async {
      var retained = false;
      try {
        await _academicCacheMutation;
        try {
          final prefs = await SharedPreferences.getInstance();
          final saved = prefs.getString(diskKey);
          if (saved != null && current()) {
            final row = jsonDecode(saved) as Map;
            if (row['studentId'] == request.studentId) {
              final cached = _cachedAcademicResponse(row);
              if (_canArchive(cached)) {
                retained = true;
                return cached;
              }
            }
          }
        } catch (_) {}
        final response = await _sendAcademicWithRecovery(request);
        if (current() && _canArchive(response)) {
          retained = true;
          await _persistAcademicResponse(diskKey, request, response, current);
        }
        return response;
      } finally {
        if (!retained && current()) archives.remove(key);
      }
    });
    return pending;
  }

  bool _canArchive(SchoolResponse response) =>
      response.isHttpSuccess &&
      !_academicLoginResponse(response) &&
      RegExp(
        r'<(?:table|select)\b|暂无(?:安排|考试|补考|实验|课程)|没有(?:安排|考试|补考|实验|课程)',
        caseSensitive: false,
      ).hasMatch(response.text);

  Future<void> _removeAcademicQueries(
    String? studentId,
    _AcademicInvalidation batch,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final regular = batch.allFeatures || batch.features.isNotEmpty || batch.dropDisk.isNotEmpty;
    final buildIndex = regular && _academicIndexes[prefs] == null;
    final obsolete = <String>[];
    if (buildIndex || batch.archives) {
      final candidates = <String, String>{};
      for (final key in prefs.getKeys()) {
        if ((buildIndex && key.startsWith(_academicCachePrefix)) ||
            (batch.archives && key.startsWith(_archivePrefix))) {
          final raw = prefs.get(key);
          if (raw is String) candidates[key] = raw;
        }
      }
      final index = candidates.isEmpty
          ? <String, (String?, String?)>{}
          : await compute(_academicEntryOwners, candidates);
      if (batch.archives) {
        index.removeWhere((key, owner) {
          if (!key.startsWith(_archivePrefix)) return false;
          if (owner.$1 == studentId) obsolete.add(key);
          return true;
        });
      }
      if (buildIndex) _academicIndexes[prefs] = index;
    }
    final index = _academicIndexes[prefs];
    if (regular && index != null) {
      for (final entry in index.entries) {
        final (account, feature) = entry.value;
        if (account == studentId &&
            (batch.allFeatures ||
                feature == null ||
                batch.features.contains(feature) ||
                batch.dropDisk.any((matches) => matches(feature)))) {
          obsolete.add(entry.key);
        }
      }
    }
    for (final key in obsolete) {
      await prefs.remove(key);
      index?.remove(key);
    }
  }

  String _persistedAcademicKey(String key) =>
      '$_academicCachePrefix${sha256.convert(utf8.encode(key))}';

  Future<void> _clearPersistedAcademicQueries() async {
    final prefs = await SharedPreferences.getInstance();
    _academicIndexes[prefs] = null;
    for (final key in prefs.getKeys().where(
      (k) => k.startsWith(_academicCachePrefix),
    )) {
      await prefs.remove(key);
    }
  }

  SchoolResponse _cachedAcademicResponse(Map row) => SchoolResponse(
    fetchedAt: row['fetchedAt'] is int
        ? DateTime.fromMillisecondsSinceEpoch(row['fetchedAt'] as int)
        : null,
    statusCode: row['status'] as int,
    uri: Uri.parse(row['uri'] as String),
    headers: Map<String, String>.from(row['headers'] as Map),
    bytes: base64Decode(row['bytes'] as String),
  );

  Future<void> _persistAcademicResponse(
    String diskKey,
    SchoolRequest request,
    SchoolResponse response,
    bool Function() current, {
    String? feature,
    DateTime? fetchedAt,
  }) async {
    try {
      await _queueAcademicCacheMutation(() async {
        final prefs = await SharedPreferences.getInstance();
        if (!current()) return;
        if (feature != null) {
          _academicIndexes[prefs]?[diskKey] = (request.studentId, feature);
        }
        await prefs.setString(
          diskKey,
          jsonEncode({
            'studentId': request.studentId,
            if (feature != null) 'feature': feature,
            if (fetchedAt != null) 'fetchedAt': fetchedAt.millisecondsSinceEpoch,
            'status': response.statusCode,
            'uri': response.uri.toString(),
            'headers': {
              for (final e in response.headers.entries)
                if (!{'set-cookie', 'authorization', 'cookie'}.contains(e.key))
                  e.key: e.value,
            },
            'bytes': base64Encode(response.bytes),
          }),
        );
      });
    } catch (_) {}
  }

  Future<SchoolResponse> _readAcademicQuery(
    String key,
    SchoolRequest request,
    _AcademicQuery query,
  ) async {
    bool current() => identical(_academicMemory.queries[key], query);
    bool persistent() =>
        query.allowDisk &&
        _queryPersistent(query.feature) &&
        _queryLifetime(query.feature) > Duration.zero;
    try {
      final persist = persistent();
      late final diskKey = _persistedAcademicKey(key);
      if (persist) {
        await _academicCacheMutation;
        try {
          final prefs = await SharedPreferences.getInstance();
          final raw = prefs.getString(diskKey);
          if (raw != null && current() && persistent()) {
            final data = jsonDecode(raw) as Map;
            final fetched = DateTime.fromMillisecondsSinceEpoch(
              data['fetchedAt'] as int,
            );
            if (data['studentId'] == query.studentId &&
                data['feature'] == query.feature &&
                _AcademicQuery.fresh(fetched, _queryLifetime(query.feature))) {
              final cached = _cachedAcademicResponse(data);
              if (cached.isHttpSuccess && !_academicLoginResponse(cached)) {
                query.fetchedAt = fetched;
                return cached;
              }
            }
          }
        } catch (_) {}
      }
      final response = await _sendAcademicWithRecovery(request);
      if (current() &&
          response.isHttpSuccess &&
          !_academicLoginResponse(response)) {
        final fetched = response.fetchedAt;
        if (persist && persistent()) {
          await _persistAcademicResponse(
            diskKey,
            request,
            response,
            () => current() && persistent(),
            feature: query.feature,
            fetchedAt: fetched,
          );
        }
        if (current() &&
            _AcademicQuery.fresh(fetched, _queryLifetime(query.feature))) {
          query.fetchedAt = fetched;
        }
      }
      return response;
    } finally {
      if (query.fetchedAt == null && current()) {
        _academicMemory.queries.remove(key);
      }
    }
  }

  bool _academicLoginResponse(SchoolResponse response) {
    final text = response.text.toLowerCase();
    return response.statusCode == 401 ||
        response.statusCode == 403 ||
        response.uri.path.toLowerCase().contains('login') ||
        text.contains('login_login') ||
        text.contains('name="password"') ||
        text.contains('id="password"') ||
        text.contains("name='password'") ||
        text.contains("id='password'");
  }

  Future<SchoolResponse> _sendAcademicWithRecovery(
    SchoolRequest request,
  ) async {
    final response = await send(request);
    final restore = recoverAcademicSession;
    final studentId = request.studentId;
    if (request.partition != SessionPartition.jwxt ||
        studentId == null ||
        restore == null ||
        !_academicLoginResponse(response))
      return response;
    await restore(studentId);
    final retried = await send(request);
    if (retried.isHttpSuccess || _academicLoginResponse(retried)) {
      onAcademicSessionRecovered?.call(
        studentId,
        !_academicLoginResponse(retried),
      );
    }
    return retried;
  }

  void configureNetwork({bool useSystemProxy = true, String httpProxy = ''}) {
    if (_transport != null) {
      _client = _transport;
      return;
    }
    final configuration = '$useSystemProxy:$httpProxy';
    if (_client != null && configuration == _networkConfiguration) return;
    _networkConfiguration = configuration;
    final previous = _client;
    final io = HttpClient(context: SchoolTlsContext.platformContext);
    _client = RequestTransport.connect(
      io,
      useSystemProxy: useSystemProxy,
      httpProxy: httpProxy,
    );
    previous?.close();
  }

  Future<SchoolResponse> send(SchoolRequest request) async {
    if (useLocalCatalog || networkDisabled) throw StateError('本地数据不可访问网络');
    NetworkActivity.begin();
    final target =
        '${request.partition.name} ${request.method} ${request.uri.host}';
    NetworkDiagnostics.record('START $target');
    try {
      final attribution = aiNetwork;
      final response = attribution == null
          ? await _send(request)
          : await attribution.protect(
              () => _send(request),
              feature: AiCalendarRequestPolicy.currentDate != null
                  ? 'calendar'
                  : AiNetworkAttribution.featureFor(
                      request.uri,
                      request.partition,
                    ),
            );
      NetworkDiagnostics.record(
        'END $target HTTP ${response.statusCode} ${response.uri.host}',
      );
      return response;
    } catch (error) {
      NetworkDiagnostics.record('ERROR $target ${error.runtimeType}');
      final safeError = SchoolNetworkException.from(error);
      if (safeError != null) throw safeError;
      rethrow;
    } finally {
      NetworkActivity.end();
    }
  }

  Future<SchoolResponse> _send(SchoolRequest request) async {
    final elapsed = Stopwatch()..start();
    Duration remaining() {
      final value = request.timeout - elapsed.elapsed;
      if (value <= Duration.zero)
        throw TimeoutException('连接学校服务超时', request.timeout);
      return value;
    }

    final abort = Completer<void>();
    Future<T> withinDeadline<T>(Future<T> operation, [Duration? cap]) => operation.timeout(
      cap != null && cap < remaining() ? cap : remaining(),
      onTimeout: () {
        if (!abort.isCompleted) abort.complete();
        throw TimeoutException('连接学校服务超时', request.timeout);
      },
    );
    try {
      var method = request.method.toUpperCase();
      var uri = DeveloperApiConfig.rewrite(request.uri);
      var body = request.body;
      var bodyBytes = request.bodyBytes;
      for (var redirect = 0; redirect <= 8; redirect++) {
        final outgoingHeaders = <String, String>{...request.headers};
        final studentId = request.studentId;
        if (studentId != null && !outgoingHeaders.containsKey('Cookie')) {
          final session =
              request.sessionOverride ??
              _sessions.read(studentId, request.partition);
          final cookie = request.scopedCookiesOnly
              ? HttpCookieJar(
                  session.values[HttpCookieJar.storageKey],
                ).header(uri)
              : HttpCookieJar.headerForSession(session, uri);
          if (cookie.isNotEmpty) outgoingHeaders['Cookie'] = cookie;
        }
        outgoingHeaders.putIfAbsent('Accept', () => '*/*');
        final httpRequest = RequestTransport.prepare(
          method,
          uri,
          abortTrigger: abort.future,
          outgoingHeaders: outgoingHeaders,
          body: body,
          bodyBytes: bodyBytes,
        );

        if (_ios && IosMobileRequestSigner.supports(uri)) {
          httpRequest.headers.addAll(
            _iosMobileSigner.headers(
              method: method,
              uri: uri,
              body: httpRequest.body,
            ),
          );
        }
        DeveloperApiConfig.recordRequest(
          uri,
          method: method,
          campus: DeveloperApiConfig.isCampusPortalUri(request.uri),
        );
        final attribution = aiNetwork;
        if (attribution != null) {
          await withinDeadline(
            attribution.beforeRequest(
              AiNetworkAttribution.featureFor(uri, request.partition),
              uri: uri,
              partition: request.partition,
              method: method,
            ),
          );
        }
        late final http.StreamedResponse streamed;
        try {
          streamed = await withinDeadline(_client!.send(httpRequest), request.idleTimeout);
        } on TlsException catch (error) {
          await SchoolTlsDiagnostics.record(error, uri.host);
          rethrow;
        }
        final idle = request.idleTimeout;
        final stream = idle == null ? streamed.stream : http.ByteStream(
          streamed.stream.timeout(idle, onTimeout: (sink) {
            if (!abort.isCompleted) abort.complete();
            sink.addError(TimeoutException('读取学校服务超时', idle));
            sink.close();
          }),
        );
        final bytes = await withinDeadline(stream.toBytes());
        remaining();
        final headers = Map<String, String>.unmodifiable(streamed.headers);
        if (studentId != null && request.captureSession) {
          _captureCookies(
            studentId,
            request.partition,
            uri,
            _headerValue(headers, 'set-cookie'),
          );
        }
        final status = streamed.statusCode;
        NetworkDiagnostics.record(
          'HOP ${request.partition.name} $method ${uri.host} HTTP $status',
        );
        NetworkDiagnostics.portalHop(
          'request',
          uri.toString(),
          status: status,
          headers: headers,
        );
        final location = _headerValue(headers, 'location');
        if (!request.followRedirects ||
            status < 300 ||
            status >= 400 ||
            location == null ||
            location.isEmpty ||
            redirect == 8) {
          return SchoolResponse(
            statusCode: status,
            uri: streamed.request?.url ?? uri,
            headers: headers,
            bytes: bytes,
          );
        }

        uri = DeveloperApiConfig.rewrite(uri.resolve(location));
        if (status == 301 || status == 302 || status == 303) {
          if (method != 'HEAD') method = 'GET';
          body = null;
          bodyBytes = null;
        }
      }
      throw StateError('请求重定向次数超出限制');
    } finally {
      elapsed.stop();
    }
  }

  /// 按 HTTP 语义大小写不敏感地读取响应头。真实服务器对 `Set-Cookie`、
  /// `Location` 等响应头的大小写写法并不统一，按小写键直接取值会漏掉会话 Cookie。
  String? _headerValue(Map<String, String> headers, String name) {
    final direct = headers[name];
    if (direct != null) return direct;
    final target = name.toLowerCase();
    for (final entry in headers.entries) {
      if (entry.key.toLowerCase() == target) return entry.value;
    }
    return null;
  }

  void _captureCookies(
    String studentId,
    SessionPartition partition,
    Uri uri,
    String? setCookieHeader,
  ) {
    if (setCookieHeader == null || setCookieHeader.isEmpty) return;
    final current = _sessions.read(studentId, partition);
    final jar = HttpCookieJar(current.values[HttpCookieJar.storageKey])
      ..capture(uri, setCookieHeader);
    final cookies = <String, String>{...current.cookies};
    for (final name in jar.scopedNames) {
      cookies.remove(name);
    }
    for (final cookie in jar.records) {
      cookies[cookie.name] = cookie.value;
    }
    _sessions.write(
      studentId,
      partition,
      current.copyWith(
        cookies: cookies,
        values: {...current.values, HttpCookieJar.storageKey: jar.encode()},
      ),
    );
  }

  void dispose() => _client?.close();
}

Map<String, (String?, String?)> _academicEntryOwners(
  Map<String, String> entries,
) {
  final owners = <String, (String?, String?)>{};
  for (final entry in entries.entries) {
    try {
      final row = jsonDecode(entry.value) as Map;
      if (!row.containsKey('studentId')) continue;
      owners[entry.key] = (row['studentId'] as String?, row['feature'] as String?);
    } catch (_) {
      // 无法确定所属账号时，不能随其他账号的缓存一起删除。
    }
  }
  return owners;
}

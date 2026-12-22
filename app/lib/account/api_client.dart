import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// 서버 주소. 빌드할 때 `--dart-define=API_BASE_URL=https://...`로 바꾼다.
/// 기본값은 에뮬레이터에서 본 개발 PC의 8080 포트다.
const String _defaultBaseUrl = String.fromEnvironment(
  'API_BASE_URL',
  defaultValue: 'http://10.0.2.2:8080',
);

/// 서버가 명세서 7-2 모양으로 돌려준 오류.
final class ApiException implements Exception {
  const ApiException({
    required this.status,
    required this.code,
    required this.message,
    this.fields = const <String, String>{},
    this.retryAfterSeconds,
  });

  final int status;
  final String code;
  final String message;
  final Map<String, String> fields;
  final int? retryAfterSeconds;

  @override
  String toString() => 'ApiException($status $code)';
}

/// 네트워크가 없거나, 서버가 꺼졌거나, 우리 서버가 아닌 응답이 왔을 때.
final class ServerUnreachableException implements Exception {
  const ServerUnreachableException();
}

/// 로그인하지 않았거나 재발급도 거절돼 다시 로그인해야 할 때.
final class LoginRequiredException implements Exception {
  const LoginRequiredException();
}

typedef AccountSession = ({
  String accessToken,
  String refreshToken,
  String loginId,
});

/// 명세서 7-4 백업 목록 항목.
typedef BackupInfo = ({
  String id,
  DateTime createdAt,
  int sizeBytes,
  String platform,
  int visitedCells,
  int pins,
});

/// 서버 API(명세서 7장) 클라이언트. 토큰 보관(ACC-3)과 재발급(7-5)까지 맡는다.
class ApiClient {
  ApiClient({
    Uri? baseUrl,
    this.timeout = const Duration(seconds: 15),
    this._storage = const FlutterSecureStorage(),
  }) : _baseUrl = baseUrl ?? Uri.parse(_defaultBaseUrl);

  static const String _sessionKey = 'account_session';

  /// 요청 하나의 제한 시간(상태·예외 화면 설계 시나리오 I).
  // shortcut: 업로드·내려받기도 15초다. 백업이 수 MB로 커지면 파일 요청만 따로 늘린다
  final Duration timeout;

  final Uri _baseUrl;
  final FlutterSecureStorage _storage;

  AccountSession? _session;
  bool _loaded = false;
  Future<AccountSession>? _refreshing;

  /// 기기에 저장된 로그인 상태. 로그인하지 않았으면 null.
  Future<AccountSession?> currentSession() async {
    if (_loaded) return _session;
    String? raw;
    try {
      raw = await _storage.read(key: _sessionKey);
    } on PlatformException {
      raw = null; // 키 저장소를 읽지 못하면 다시 로그인하게 한다
    }
    if (_loaded) return _session;
    _loaded = true;
    if (raw != null) {
      final Map<String, Object?> json = jsonDecode(raw) as Map<String, Object?>;
      _session = (
        accessToken: json['accessToken']! as String,
        refreshToken: json['refreshToken']! as String,
        loginId: json['loginId']! as String,
      );
    }
    return _session;
  }

  Future<void> signup(String loginId, String password) async {
    await _send(
      'POST',
      '/api/auth/signup',
      json: {'loginId': loginId, 'password': password},
    );
  }

  Future<void> login(String loginId, String password) async {
    final Uint8List res = await _send(
      'POST',
      '/api/auth/login',
      json: {'loginId': loginId, 'password': password},
    );
    await _save(
      _parse(
        res,
        (json) => (
          accessToken: json['accessToken']! as String,
          refreshToken: json['refreshToken']! as String,
          loginId:
              (json['user']! as Map<String, Object?>)['loginId']! as String,
        ),
      ),
    );
  }

  /// 서버 응답과 관계없이 기기의 토큰을 지운다(7-3).
  Future<void> logout() async {
    final AccountSession? session = await currentSession();
    if (session == null) return;
    await _save(null);
    try {
      await _send(
        'POST',
        '/api/auth/logout',
        json: {'refreshToken': session.refreshToken},
      );
    } on Exception catch (e) {
      debugPrint('로그아웃 요청 실패: $e');
    }
  }

  Future<void> deleteAccount() async {
    await _authorized('DELETE', '/api/me');
    await _save(null);
  }

  Future<BackupInfo> uploadBackup(List<int> gzip) async =>
      _parse(await _authorized('POST', '/api/backups', file: gzip), _backup);

  /// 최신순 백업 목록.
  Future<List<BackupInfo>> listBackups() async => _parse(
    await _authorized('GET', '/api/backups'),
    (json) => [
      for (final Object? item in json['items']! as List<Object?>)
        _backup(item! as Map<String, Object?>),
    ],
  );

  Future<Uint8List> downloadBackup(String id) =>
      _authorized('GET', '/api/backups/$id');

  Future<void> deleteBackups() => _authorized('DELETE', '/api/backups');

  /// access token이 거절되면 한 번 재발급하고 원래 요청을 다시 보낸다(7-5).
  Future<Uint8List> _authorized(
    String method,
    String path, {
    List<int>? file,
  }) async {
    final AccountSession? session = await currentSession();
    if (session == null) throw const LoginRequiredException();
    try {
      return await _send(
        method,
        path,
        accessToken: session.accessToken,
        file: file,
      );
    } on ApiException catch (e) {
      if (e.status != HttpStatus.unauthorized) rethrow;
    }
    final AccountSession renewed = await _refresh(session);
    return _send(method, path, accessToken: renewed.accessToken, file: file);
  }

  /// 이미 쓴 refresh token이 또 오면 서버가 탈취로 보고 모두 폐기하므로(7-3),
  /// 동시에 만료된 요청들은 재발급 한 번을 함께 기다린다.
  Future<AccountSession> _refresh(AccountSession used) async {
    final AccountSession? current = _session;
    if (current?.loginId != used.loginId) throw const LoginRequiredException();
    if (current != used) return current!; // 다른 요청이 먼저 재발급했다
    return _refreshing ??= _requestRefresh(used)
        .whenComplete(() => _refreshing = null);
  }

  Future<AccountSession> _requestRefresh(AccountSession used) async {
    final Uint8List res;
    try {
      res = await _send(
        'POST',
        '/api/auth/refresh',
        json: {'refreshToken': used.refreshToken},
      );
    } on ApiException catch (e) {
      if (e.status != HttpStatus.unauthorized) rethrow;
      if (_session == used) await _save(null);
      throw const LoginRequiredException();
    }
    final AccountSession renewed = _parse(
      res,
      (json) => (
        accessToken: json['accessToken']! as String,
        refreshToken: json['refreshToken']! as String,
        loginId: used.loginId,
      ),
    );
    // 기다리는 동안 로그아웃했으면 로그인 상태를 되살리지 않는다
    if (_session != used) throw const LoginRequiredException();
    await _save(renewed);
    return renewed;
  }

  Future<void> _save(AccountSession? session) async {
    _session = session;
    _loaded = true;
    if (session == null) {
      await _storage.delete(key: _sessionKey);
    } else {
      await _storage.write(
        key: _sessionKey,
        value: jsonEncode({
          'accessToken': session.accessToken,
          'refreshToken': session.refreshToken,
          'loginId': session.loginId,
        }),
      );
    }
  }

  Future<Uint8List> _send(
    String method,
    String path, {
    String? accessToken,
    Object? json,
    List<int>? file,
  }) async {
    // NF-6. Dart의 HttpClient는 Android의 평문 통신 차단 설정을 따르지 않아 여기서 막는다
    if (!kDebugMode && !_baseUrl.isScheme('https')) {
      throw const ServerUnreachableException();
    }
    final HttpClient http = HttpClient();
    try {
      return await () async {
        final HttpClientRequest req = await http.openUrl(
          method,
          _baseUrl.resolve(path),
        );
        req.followRedirects = false;
        if (accessToken != null) {
          req.headers.set(
            HttpHeaders.authorizationHeader,
            'Bearer $accessToken',
          );
        }
        final List<int>? body = json == null
            ? file
            : utf8.encode(jsonEncode(json));
        if (body != null) {
          req.headers.contentType = json == null
              ? ContentType('application', 'gzip')
              : ContentType.json;
          req.contentLength = body.length;
          req.add(body);
        }
        final HttpClientResponse res = await req.close();
        final Uint8List bytes = await consolidateHttpClientResponseBytes(res);
        if (res.statusCode < 200 || res.statusCode >= 300) {
          throw _error(res, bytes);
        }
        return bytes;
      }().timeout(timeout);
    } on IOException {
      throw const ServerUnreachableException();
    } on TimeoutException {
      throw const ServerUnreachableException();
    } finally {
      http.close(force: true);
    }
  }

  static Exception _error(HttpClientResponse res, Uint8List bytes) {
    try {
      final Map<String, Object?> json =
          jsonDecode(utf8.decode(bytes)) as Map<String, Object?>;
      return ApiException(
        status: res.statusCode,
        code: json['code']! as String,
        message: json['message']! as String,
        fields: (json['fields'] as Map<String, Object?>? ?? const {})
            .cast<String, String>(),
        retryAfterSeconds: int.tryParse(
          res.headers.value(HttpHeaders.retryAfterHeader) ?? '',
        ),
      );
    } catch (_) {
      // 터널이나 공유기가 대신 돌려준 HTML 오류 화면
      return const ServerUnreachableException();
    }
  }

  static T _parse<T>(Uint8List res, T Function(Map<String, Object?>) read) {
    try {
      return read(jsonDecode(utf8.decode(res)) as Map<String, Object?>);
    } catch (_) {
      // 공용 와이파이 로그인 화면처럼 200으로 온 남의 응답
      throw const ServerUnreachableException();
    }
  }

  static BackupInfo _backup(Map<String, Object?> json) {
    final Map<String, Object?> summary =
        json['summary']! as Map<String, Object?>;
    return (
      id: json['id']! as String,
      createdAt: DateTime.parse(json['createdAt']! as String),
      sizeBytes: json['sizeBytes']! as int,
      platform: json['platform']! as String,
      visitedCells: summary['visitedCells']! as int,
      pins: summary['pins']! as int,
    );
  }
}

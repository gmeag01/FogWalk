import 'dart:convert';
import 'dart:io';

/// 명세서 7장 중 앱이 쓰는 부분만 흉내 낸 서버. 업로드는 합치지 않고 받은 그대로 둔다.
class FakeServer {
  FakeServer._(this._http);

  static Future<FakeServer> start() async {
    final FakeServer server = FakeServer._(
      await HttpServer.bind(InternetAddress.loopbackIPv4, 0),
    );
    server._http.listen(server._handle);
    return server;
  }

  final HttpServer _http;
  final List<List<int>> uploads = <List<int>>[];
  final Set<String> _validAccess = <String>{};
  final Set<String> _validRefresh = <String>{};
  int refreshCalls = 0;
  int _issued = 0;

  /// 값이 있으면 모든 요청에 이 상태와 HTML을 돌려준다(터널 오류 화면 흉내).
  int? htmlStatus;

  Uri get url => Uri.parse('http://127.0.0.1:${_http.port}');

  Future<void> stop() => _http.close(force: true);

  void expireAccessTokens() => _validAccess.clear();
  void revokeRefreshTokens() => _validRefresh.clear();

  Map<String, Object?> _tokens() {
    final int n = ++_issued;
    _validAccess.add('access$n');
    _validRefresh.add('refresh$n');
    return {'accessToken': 'access$n', 'refreshToken': 'refresh$n'};
  }

  Future<void> _handle(HttpRequest req) async {
    final List<int> body = [await for (final chunk in req) ...chunk];
    final HttpResponse res = req.response;
    void json(int status, Object? value) {
      res.statusCode = status;
      res.headers.contentType = ContentType.json;
      res.write(jsonEncode(value));
    }

    void error(int status, String code) =>
        json(status, {'code': code, 'message': code});

    Map<String, Object?> payload() =>
        jsonDecode(utf8.decode(body)) as Map<String, Object?>;

    final String route = '${req.method} ${req.uri.path}';
    if (htmlStatus != null) {
      res.statusCode = htmlStatus!;
      res.headers.contentType = ContentType.html;
      res.write('<html>tunnel</html>');
    } else if (route == 'POST /api/auth/login') {
      json(200, {
        ..._tokens(),
        'user': {'userId': 1, 'loginId': payload()['loginId']},
      });
    } else if (route == 'POST /api/auth/refresh') {
      refreshCalls++;
      _validRefresh.remove(payload()['refreshToken'])
          ? json(200, _tokens())
          : error(401, 'INVALID_REFRESH_TOKEN');
    } else if (route == 'POST /api/auth/logout') {
      _validRefresh.remove(payload()['refreshToken']);
      res.statusCode = 204;
    } else if (!_validAccess.contains(
      req.headers.value('authorization')?.replaceFirst('Bearer ', ''),
    )) {
      error(401, 'TOKEN_EXPIRED');
    } else if (route == 'POST /api/backups') {
      uploads.add(body);
      json(201, _item(uploads.length - 1));
    } else if (route == 'GET /api/backups') {
      json(200, {
        'items': [for (int i = uploads.length - 1; i >= 0; i--) _item(i)],
      });
    } else if (route.startsWith('GET /api/backups/')) {
      res.add(uploads[int.parse(req.uri.pathSegments.last)]);
    } else {
      error(404, 'NOT_FOUND');
    }
    await res.close();
  }

  Map<String, Object?> _item(int i) => {
    'id': '$i',
    'createdAt': '2026-12-30T05:20:11Z',
    'sizeBytes': uploads[i].length,
    'formatVersion': 1,
    'platform': 'android',
    'summary': {'visitedCells': 1, 'passedCells': 0, 'pins': 0, 'sessions': 1},
  };
}

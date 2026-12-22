import 'package:app/account/api_client.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_server.dart';

void main() {
  late FakeServer server;
  late ApiClient api;

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    server = await FakeServer.start();
    api = ApiClient(baseUrl: server.url);
  });
  tearDown(() => server.stop());

  test('로그인 상태는 보안 저장소에 남아 앱을 다시 켜도 이어진다', () async {
    expect(await api.currentSession(), isNull);
    await expectLater(
      api.listBackups(),
      throwsA(isA<LoginRequiredException>()),
    );

    await api.login('fogwalker', 'walk2027!');
    final ApiClient restarted = ApiClient(baseUrl: server.url);
    expect((await restarted.currentSession())?.loginId, 'fogwalker');
    expect(await restarted.listBackups(), isEmpty);
  });

  test('access token이 만료되면 겹친 요청도 재발급은 한 번만 하고 다시 보낸다', () async {
    await api.login('fogwalker', 'walk2027!');
    server.expireAccessTokens();
    final List<List<BackupInfo>> results = await Future.wait([
      api.listBackups(),
      api.listBackups(),
      api.listBackups(),
    ]);
    expect(results, hasLength(3));
    expect(server.refreshCalls, 1);

    // 바뀐 토큰이 저장돼 다음 만료에도 재발급된다
    server.expireAccessTokens();
    await ApiClient(baseUrl: server.url).listBackups();
    expect(server.refreshCalls, 2);
  });

  test('재발급이 거절되면 토큰을 지우고 다시 로그인하게 한다', () async {
    await api.login('fogwalker', 'walk2027!');
    server
      ..expireAccessTokens()
      ..revokeRefreshTokens();
    await expectLater(
      api.listBackups(),
      throwsA(isA<LoginRequiredException>()),
    );
    expect(await api.currentSession(), isNull);
    expect(await const FlutterSecureStorage().readAll(), isEmpty);
  });

  test('재발급 중 서버에 닿지 못하면 로그인 상태를 지우지 않는다', () async {
    await api.login('fogwalker', 'walk2027!');
    await server.stop();
    await expectLater(
      api.listBackups(),
      throwsA(isA<ServerUnreachableException>()),
    );
    expect(await api.currentSession(), isNotNull);
  });

  test('로그아웃하면 서버의 refresh token도 폐기된다', () async {
    await api.login('fogwalker', 'walk2027!');
    final AccountSession old = (await api.currentSession())!;
    await api.logout();
    expect(await api.currentSession(), isNull);

    FlutterSecureStorage.setMockInitialValues({
      'account_session':
          '{"accessToken":"x","refreshToken":"${old.refreshToken}","loginId":"fogwalker"}',
    });
    await expectLater(
      ApiClient(baseUrl: server.url).listBackups(),
      throwsA(isA<LoginRequiredException>()),
    );
  });

  test('서버 대신 온 HTML 응답은 상태 코드와 관계없이 연결 실패로 본다', () async {
    await api.login('fogwalker', 'walk2027!');
    for (final int status in [200, 302, 502]) {
      server.htmlStatus = status;
      await expectLater(
        api.uploadBackup([1, 2, 3]),
        throwsA(isA<ServerUnreachableException>()),
        reason: '$status',
      );
    }
  });
}

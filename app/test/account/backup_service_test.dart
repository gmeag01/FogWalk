import 'dart:convert';
import 'dart:io';

import 'package:app/account/api_client.dart';
import 'package:app/account/backup_service.dart';
import 'package:app/app_dependencies.dart';
import 'package:app/data/models/data_source_mode.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_server.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late FakeServer server;
  late AppDependencies deps;
  late BackupService service;

  AppDependencies newDevice() {
    final AppDependencies d = AppDependencies.inMemory(
      apiClient: ApiClient(baseUrl: server.url),
    );
    addTearDown(d.dispose);
    return d;
  }

  Future<void> explore(AppDependencies d, {int startedAtMs = 1000}) async {
    await d.conquestService.recordUnlockedCell(
      cellRes10: d.cellResolver.cellAt(37.5446, 127.0557, 10),
      firstAtMs: startedAtMs + 1,
      source: DataSourceMode.real,
      centerLat: 37.5446,
      centerLng: 127.0557,
    );
    d.sessionRecorder.start(
      source: DataSourceMode.real,
      startedAtMs: startedAtMs,
    );
    await d.sessionRecorder.finish(endedAtMs: startedAtMs + 1000);
  }

  List<Object?> uploadedSessions(int i) =>
      (jsonDecode(utf8.decode(gzip.decode(server.uploads[i])))
              as Map<String, Object?>)['sessions']!
          as List<Object?>;

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    server = await FakeServer.start();
    deps = newDevice();
    service = deps.backupService;
  });
  tearDown(() => server.stop());

  test('appVersion은 pubspec.yaml의 version과 같다', () {
    expect(
      File('pubspec.yaml').readAsStringSync(),
      contains('\nversion: $appVersion+'),
    );
  });

  test('동의하기 전과 끈 뒤에는 자동으로 올리지 않는다', () async {
    await service.api.login('fogwalker', 'walk2027!');
    await explore(deps);
    await service.autoBackup();
    expect(server.uploads, isEmpty);

    await service.setAutoBackup(true);
    await service.autoBackup();
    expect(uploadedSessions(0), hasLength(1));

    await service.setAutoBackup(false);
    await service.autoBackup();
    expect(server.uploads, hasLength(1));
    expect(service.needsBackup.value, isFalse);
  });

  test('실패하면 백업 필요 표시를 남기고 다음 앱 실행 때 다시 올린다', () async {
    await service.api.login('fogwalker', 'walk2027!');
    await service.setAutoBackup(true);
    await explore(deps);
    server.htmlStatus = 502;
    await service.autoBackup();
    expect(service.needsBackup.value, isTrue);

    // 앱을 다시 켠 것처럼 같은 DB로 서비스를 새로 만든다
    server.htmlStatus = null;
    final BackupService restarted = BackupService(
      api: ApiClient(baseUrl: server.url),
      data: deps.backupDataRepository,
      settings: deps.settingsRepository,
    );
    await restarted.retryPending();
    expect(server.uploads, hasLength(1));
    expect(restarted.needsBackup.value, isFalse);
    await restarted.retryPending();
    expect(server.uploads, hasLength(1));
  });

  test('로그인이 만료되면 표시를 남기고, 같은 계정으로 다시 로그인하면 올린다', () async {
    await service.api.login('fogwalker', 'walk2027!');
    await service.setAutoBackup(true);
    server
      ..expireAccessTokens()
      ..revokeRefreshTokens();
    await service.autoBackup();
    expect(service.needsBackup.value, isTrue);
    expect(server.uploads, isEmpty);

    await service.api.login('fogwalker', 'walk2027!');
    await service.onLoggedIn();
    expect(server.uploads, hasLength(1));
    expect(await service.isAutoBackupOn(), isTrue);
  });

  test('다른 계정으로 로그인하면 동의를 다시 받기 전까지 올리지 않는다', () async {
    await service.api.login('fogwalker', 'walk2027!');
    await service.setAutoBackup(true);
    server.htmlStatus = 502;
    await service.autoBackup();
    server.htmlStatus = null;

    await service.api.login('another', 'walk2027!');
    await service.onLoggedIn();
    await service.autoBackup();
    expect(server.uploads, isEmpty);
    expect(service.needsBackup.value, isFalse);
  });

  test('올린 백업을 다른 기기에서 복원하면 칸과 탐험 기록이 보인다', () async {
    await service.api.login('fogwalker', 'walk2027!');
    await explore(deps);
    await service.backupNow();

    final AppDependencies other = newDevice();
    final RestoreMergeResult merged = await other.backupService.restore(
      (await other.backupService.api.listBackups()).single,
    );
    expect(merged.mergedVisitedCells, 1);
    expect(merged.mergedSessions, 1);
    expect(
      await other.cellRepository.getAllUnlockedCellIds(DataSourceMode.real),
      await deps.cellRepository.getAllUnlockedCellIds(DataSourceMode.real),
    );
  });

  test('복원할 칸이 기기에 DEMO로 있으면 REAL로 바꾼다', () async {
    await service.api.login('fogwalker', 'walk2027!');
    await explore(deps);
    await service.backupNow();

    final AppDependencies other = newDevice();
    await other.conquestService.recordUnlockedCell(
      cellRes10: other.cellResolver.cellAt(37.5446, 127.0557, 10),
      firstAtMs: 1, // 백업보다 이른 데모 시각은 남기지 않는다
      source: DataSourceMode.demo,
      centerLat: 37.5446,
      centerLng: 127.0557,
    );
    await other.backupService.restore(
      (await other.backupService.api.listBackups()).single,
    );
    final cells = await other.cellRepository.getAllUnlockedCells(
      DataSourceMode.real,
    );
    expect(cells.single.firstAt, 1001);
  });
}

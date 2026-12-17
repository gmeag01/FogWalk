import 'dart:convert';

import 'package:app/data/database/app_database.dart';
import 'package:app/data/models/data_source_mode.dart';
import 'package:app/data/repositories/backup_data_repository.dart';
import 'package:app/data/repositories/cell_repository.dart';
import 'package:app/data/repositories/demo_data_manager.dart';
import 'package:app/data/repositories/pin_repository.dart';
import 'package:app/data/repositories/session_repository.dart';
import 'package:app/data/repositories/settings_repository.dart';
import 'package:app/data/repositories/track_point_repository.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  late AppDatabase db;
  late CellRepository cellRepo;
  late PinRepository pinRepo;
  late SessionRepository sessionRepo;
  late TrackPointRepository trackRepo;
  late SettingsRepository settingsRepo;
  late DemoDataManager demoManager;
  late BackupDataRepository backupRepo;

  setUp(() {
    db = AppDatabase.inMemory();
    cellRepo = CellRepository(db);
    pinRepo = PinRepository(db);
    sessionRepo = SessionRepository(db);
    trackRepo = TrackPointRepository(db);
    settingsRepo = SettingsRepository(db);
    demoManager = DemoDataManager(db);
    backupRepo = BackupDataRepository(
      db,
      resolveCell: (_) =>
          (centerLat: 0.0, centerLng: 0.0, dongCode: null, reachable: true),
      resolvePin: (_, _) => (cellRes10: 0, dongCode: null),
    );
  });

  tearDown(() async {
    await db.close();
  });

  test('visited_cell bbox 조회와 중복 insert 무시(최초 시각 유지)', () async {
    final bool first = await cellRepo.recordUnlockedCell(
      cellId: 1001,
      firstAtMs: 1000,
      source: DataSourceMode.real,
      centerLat: 37.5450,
      centerLng: 127.0550,
      dongCode: '1120069000',
      reachable: true,
    );
    final bool duplicate = await cellRepo.recordUnlockedCell(
      cellId: 1001,
      firstAtMs: 9999,
      source: DataSourceMode.real,
      centerLat: 37.5450,
      centerLng: 127.0550,
      dongCode: '1120069000',
      reachable: true,
    );
    await cellRepo.recordUnlockedCell(
      cellId: 1002,
      firstAtMs: 2000,
      source: DataSourceMode.real,
      centerLat: 35.1595, // 부산 (bbox 밖)
      centerLng: 129.0756,
      dongCode: '2600000000',
      reachable: true,
    );

    expect(first, isTrue);
    expect(duplicate, isFalse);

    final List<VisitedCell> inSeoul = await cellRepo.getUnlockedCellsInBbox(
      source: DataSourceMode.real,
      bbox: const GeoBbox(
        minLat: 37.50,
        maxLat: 37.60,
        minLng: 127.00,
        maxLng: 127.10,
      ),
    );
    expect(inSeoul.length, 1);
    expect(inSeoul.first.cellId, 1001);
    expect(inSeoul.first.firstAt, 1000);
  });

  test('REAL/DEMO 완전 격리 및 DemoDataManager 일괄 초기화', () async {
    await cellRepo.recordUnlockedCell(
      cellId: 500,
      firstAtMs: 1000,
      source: DataSourceMode.real,
      centerLat: 37.545,
      centerLng: 127.055,
      dongCode: '1120069000',
    );
    await cellRepo.recordUnlockedCell(
      cellId: 500, // 같은 칸을 데모에서도 해금 가능해야 함
      firstAtMs: 2000,
      source: DataSourceMode.demo,
      centerLat: 37.545,
      centerLng: 127.055,
      dongCode: '1120069000',
    );
    await cellRepo.recordPassedCell(
      cellId: 900,
      firstAtMs: 2000,
      source: DataSourceMode.demo,
    );
    await pinRepo.insertPin(
      id: 'pin-real-1',
      source: DataSourceMode.real,
      createdAtMs: 1000,
      pickMethod: PinPickMethod.longPress,
      lat: 37.545,
      lng: 127.055,
      cellId: 500,
    );
    await pinRepo.insertPin(
      id: 'pin-demo-1',
      source: DataSourceMode.demo,
      createdAtMs: 2000,
      pickMethod: PinPickMethod.myLocation,
      lat: 37.545,
      lng: 127.055,
      cellId: 500,
    );
    await sessionRepo.upsertSession(
      id: 'sess-demo-1',
      source: DataSourceMode.demo,
      startedAtMs: 2000,
      endedAtMs: 3000,
      newCells: 1,
    );
    await sessionRepo.saveSessionRoute(
      sessionId: 'sess-demo-1',
      points: const [(lat: 37.545, lng: 127.055)],
    );
    await trackRepo.insertTrackPoint(
      source: DataSourceMode.demo,
      recordedAtMs: 2500,
      lat: 37.545,
      lng: 127.055,
      accuracyM: 6.0,
    );

    await demoManager.resetAllDemoData();

    // DEMO는 모두 삭제됨
    expect(await cellRepo.getAllUnlockedCellIds(DataSourceMode.demo), isEmpty);
    expect(await cellRepo.getAllPassedCellIds(DataSourceMode.demo), isEmpty);
    expect(await pinRepo.getActivePins(DataSourceMode.demo), isEmpty);
    expect(await sessionRepo.getSessions(DataSourceMode.demo), isEmpty);
    expect(await sessionRepo.getSessionWithRoute('sess-demo-1'), isNull);
    expect(
      await trackRepo.getRecentTrackPoints(source: DataSourceMode.demo),
      isEmpty,
    );

    // REAL은 손상 없이 유지됨
    expect(await cellRepo.getAllUnlockedCellIds(DataSourceMode.real), {500});
    expect((await pinRepo.getActivePins(DataSourceMode.real)).length, 1);
  });

  test('track_point 보관 기간 초과 행 정리 및 settings 저장', () async {
    await trackRepo.insertTrackPoint(
      source: DataSourceMode.real,
      recordedAtMs: 1000,
      lat: 37.5,
      lng: 127.0,
      accuracyM: 5,
    );
    await trackRepo.insertTrackPoint(
      source: DataSourceMode.real,
      recordedAtMs: 90000000,
      lat: 37.501,
      lng: 127.001,
      accuracyM: 6,
    );

    final int deleted = await trackRepo.pruneExpired(
      nowMs: 90000000,
      retention: const Duration(hours: 1),
    );
    expect(deleted, 1);
    final remaining = await trackRepo.getRecentTrackPoints(
      source: DataSourceMode.real,
    );
    expect(remaining.length, 1);
    expect(remaining.first.recordedAt, 90000000);

    await settingsRepo.setOnboardingCompleted(true);
    await settingsRepo.setDemoModeEnabled(true);
    expect(await settingsRepo.isOnboardingCompleted(), isTrue);
    expect(await settingsRepo.isDemoModeEnabled(), isTrue);
  });

  group('백업 형식 v1 (명세 8장)', () {
    ({double centerLat, double centerLng, String? dongCode, bool reachable})
    resolveCell(int cell) => (
      centerLat: 37.5,
      centerLng: 127.0,
      dongCode: 'D-$cell',
      reachable: true,
    );
    ({int cellRes10, String? dongCode}) resolvePin(double lat, double lng) =>
        (cellRes10: 42, dongCode: 'PIN-DONG');

    BackupDataRepository backupFor(AppDatabase target) => BackupDataRepository(
      target,
      resolveCell: resolveCell,
      resolvePin: resolvePin,
    );

    // 명세 8-2·8-3 예시를 그대로 옮긴 픽스처. iOS가 만든 파일도 이 꼴이다.
    Map<String, Object?> specFixture({int formatVersion = 1}) => jsonDecode('''
{
  "formatVersion": $formatVersion,
  "createdAt": 1767072011000,
  "app": { "platform": "ios", "version": "0.1.0" },
  "conquestDbVersion": "20261001+2026-12-20",
  "visitedCells": [ ["8a30e1ca8b47fff", 1766889120000] ],
  "passedCells":  [ ["8930e1ca8b7ffff", 1766889300000] ],
  "pins": [ {
    "id": "0b8f3c1e-5a2d-4f7e-9c11-3e2a7b6d9f00",
    "createdAt": 1766889400000,
    "updatedAt": 1766889455000,
    "deleted": false,
    "pickMethod": "SYMBOL",
    "lat": 37.544612,
    "lng": 127.055734,
    "accuracyM": null,
    "fixedAt": null,
    "adjusted": null,
    "placeName": "성수동 카페",
    "memo": "창가 자리"
  } ],
  "sessions": [ {
    "id": "c41d2b7a-8f6e-4a3b-9d2c-1e0f5a6b7c8d",
    "startedAt": 1766887200000,
    "endedAt": 1766891400000,
    "walkDistanceM": 3820.5,
    "walkDurationS": 3010,
    "steps": 5120,
    "newCells": 41,
    "dongGains": { "1120067000": 3.2, "1120069000": 0.8 },
    "pinCount": 2,
    "route": "_p~iF~ps|U_ulLnnqC"
  } ]
}
''') as Map<String, Object?>;

    final int visitedId = int.parse('8a30e1ca8b47fff', radix: 16);
    const String pinId = '0b8f3c1e-5a2d-4f7e-9c11-3e2a7b6d9f00';
    const String sessionId = 'c41d2b7a-8f6e-4a3b-9d2c-1e0f5a6b7c8d';

    test('명세 예시 파일을 복원하고 8-4 규칙으로 합친다', () async {
      // 같은 칸이 더 늦은 first_at으로 이미 있음 → 이른 쪽(백업)이 남아야 한다.
      await cellRepo.recordUnlockedCell(
        cellId: visitedId,
        firstAtMs: 1766889999999,
        source: DataSourceMode.real,
        centerLat: 37.5,
        centerLng: 127.0,
      );
      // 같은 id의 더 오래된 핀 → 백업 값으로 바뀐다.
      await pinRepo.insertPin(
        id: pinId,
        source: DataSourceMode.real,
        createdAtMs: 1766889400000,
        pickMethod: PinPickMethod.symbol,
        lat: 37.544612,
        lng: 127.055734,
        cellId: 1,
        placeName: '옛 이름',
        photoPath: 'pin_photos/keep.jpg',
      );
      // 같은 id의 탐험 기록이 이미 있음 → 건드리지 않는다.
      await sessionRepo.upsertSession(
        id: sessionId,
        source: DataSourceMode.real,
        startedAtMs: 1,
        endedAtMs: 2,
        steps: 7,
      );

      final RestoreMergeResult result = await backupFor(db)
          .restoreRealBackupPayload(specFixture());

      expect(result.mergedVisitedCells, 0);
      expect(result.mergedPassedCells, 1);
      expect(result.mergedPins, 1);
      expect(result.mergedSessions, 0);

      final VisitedCell cell = (await cellRepo.getAllUnlockedCells(
        DataSourceMode.real,
      )).single;
      expect(cell.firstAt, 1766889120000);
      expect(await cellRepo.getAllPassedCellIds(DataSourceMode.real), {
        int.parse('8930e1ca8b7ffff', radix: 16),
      });

      final Pin pin = (await pinRepo.getPinById(pinId))!;
      expect(pin.placeName, '성수동 카페');
      expect(pin.memo, '창가 자리');
      expect(pin.cellId, 42);
      expect(pin.dongCode, 'PIN-DONG');
      expect(pin.photoPath, 'pin_photos/keep.jpg');

      final session = (await sessionRepo.getSessionWithRoute(sessionId))!;
      expect(session.session.steps, 7);
    });

    test('빈 기기에 복원하면 칸 메타데이터를 다시 구하고 경로를 읽는다', () async {
      final RestoreMergeResult result = await backupFor(db)
          .restoreRealBackupPayload(specFixture());
      expect(result.mergedVisitedCells, 1);
      expect(result.mergedSessions, 1);

      final VisitedCell cell = (await cellRepo.getAllUnlockedCells(
        DataSourceMode.real,
      )).single;
      expect(cell.dongCode, 'D-$visitedId');

      final session = (await sessionRepo.getSessionWithRoute(sessionId))!;
      expect(session.routePoints, const [
        (lat: 38.5, lng: -120.2),
        (lat: 40.7, lng: -120.95),
      ]);
      expect(SessionRepository.decodeDongGains(session.session.dongGains), {
        '1120067000': 3.2,
        '1120069000': 0.8,
      });
    });

    test('더 새 형식은 거절하고, 형식이 틀리면 아무것도 쓰지 않는다', () async {
      await expectLater(
        backupFor(db).restoreRealBackupPayload(specFixture(formatVersion: 2)),
        throwsA(isA<BackupTooNewException>()),
      );

      final Map<String, Object?> broken = specFixture();
      (broken['pins'] as List).add(<String, Object?>{'id': 'no-fields'});
      await expectLater(
        backupFor(db).restoreRealBackupPayload(broken),
        throwsFormatException,
      );
      // 트랜잭션이 되돌려져 앞서 넣은 칸도 남지 않는다.
      expect(
        await cellRepo.getAllUnlockedCellIds(DataSourceMode.real),
        isEmpty,
      );
    });

    test('내보낸 파일은 명세 구조이고 다른 기기에서 그대로 복원된다', () async {
      await cellRepo.recordUnlockedCell(
        cellId: visitedId,
        firstAtMs: 1000,
        source: DataSourceMode.real,
        centerLat: 37.5,
        centerLng: 127.0,
        dongCode: '1120069000',
      );
      await cellRepo.recordUnlockedCell(
        cellId: 999, // DEMO는 백업에 넣지 않는다
        firstAtMs: 1000,
        source: DataSourceMode.demo,
        centerLat: 37.5,
        centerLng: 127.0,
      );
      await pinRepo.insertPin(
        id: 'pin-1',
        source: DataSourceMode.real,
        createdAtMs: 1000,
        pickMethod: PinPickMethod.longPress,
        lat: 37.1234567,
        lng: 127.7654321,
        cellId: 5,
      );
      await sessionRepo.upsertSession(
        id: 'sess-1',
        source: DataSourceMode.real,
        startedAtMs: 1000,
        endedAtMs: 4000,
        dongGains: const {'1120069000': 12.5},
      );
      await sessionRepo.upsertSession(
        id: 'sess-open', // 끝나지 않은 기록은 넣지 않는다
        source: DataSourceMode.real,
        startedAtMs: 5000,
      );
      await sessionRepo.saveSessionRoute(
        sessionId: 'sess-1',
        points: const [
          (lat: 37.545, lng: 127.055),
          (lat: 37.546, lng: 127.056),
        ],
      );

      final Map<String, Object?> payload = await backupRepo
          .exportRealBackupPayload(
            appVersion: '1.0.0',
            conquestDbVersion: 'v1',
            createdAtMs: 6000,
          );
      expect(payload['formatVersion'], 1);
      expect(payload['createdAt'], 6000);
      expect(payload['app'], {'platform': 'android', 'version': '1.0.0'});
      expect(payload['visitedCells'], [
        ['8a30e1ca8b47fff', 1000],
      ]);
      final Map<String, Object?> pin =
          (payload['pins'] as List).single as Map<String, Object?>;
      expect(pin.containsKey('cellId'), isFalse);
      expect(pin.containsKey('dongCode'), isFalse);
      expect(pin['lat'], 37.123457);
      final Map<String, Object?> sess =
          (payload['sessions'] as List).single as Map<String, Object?>;
      expect(sess['dongGains'], {'1120069000': 12.5});
      expect(sess['route'], isA<String>());

      final List<int> file = await backupRepo.exportRealBackupFile(
        appVersion: '1.0.0',
        conquestDbVersion: 'v1',
      );
      final AppDatabase dbB = AppDatabase.inMemory();
      addTearDown(dbB.close);
      final RestoreMergeResult result = await backupFor(dbB)
          .restoreRealBackupFile(file);
      expect(result.mergedVisitedCells, 1);
      expect(result.mergedPins, 1);
      expect(result.mergedSessions, 1);
      final restored = await SessionRepository(dbB)
          .getSessionWithRoute('sess-1');
      expect(restored!.routePoints, const [
        (lat: 37.545, lng: 127.055),
        (lat: 37.546, lng: 127.056),
      ]);
    });
  });
}

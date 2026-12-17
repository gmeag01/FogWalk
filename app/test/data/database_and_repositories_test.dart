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
    backupRepo = BackupDataRepository(db);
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

  test(
    '수동 백업(REAL 전용, track_point 제외) 및 복원 병합(합집합 + 최신 updated_at 우선)',
    () async {
      // 기기 A 데이터 준비
      await cellRepo.recordUnlockedCell(
        cellId: 101,
        firstAtMs: 1000,
        source: DataSourceMode.real,
        centerLat: 37.545,
        centerLng: 127.055,
        dongCode: '1120069000',
      );
      await cellRepo.recordUnlockedCell(
        cellId: 999, // DEMO는 백업에 포함되면 안 됨
        firstAtMs: 1000,
        source: DataSourceMode.demo,
        centerLat: 37.545,
        centerLng: 127.055,
      );
      await cellRepo.recordPassedCell(
        cellId: 201,
        firstAtMs: 1500,
        source: DataSourceMode.real,
      );
      await pinRepo.insertPin(
        id: 'pin-shared',
        source: DataSourceMode.real,
        createdAtMs: 1000,
        pickMethod: PinPickMethod.symbol,
        lat: 37.545,
        lng: 127.055,
        cellId: 101,
        placeName: '구버전 이름',
        memo: '구버전 메모',
      );
      await pinRepo.updatePin(
        id: 'pin-shared',
        updatedAtMs: 5000,
        placeName: '최신 이름',
        memo: '최신 메모',
      );
      await sessionRepo.upsertSession(
        id: 'sess-1',
        source: DataSourceMode.real,
        startedAtMs: 1000,
        endedAtMs: 4000,
        walkDistanceM: 820.5,
        steps: 1120,
        newCells: 6,
        dongGains: const {'1120069000': 12.5},
        updatedAtMs: 4000,
      );
      await sessionRepo.saveSessionRoute(
        sessionId: 'sess-1',
        points: const [
          (lat: 37.545, lng: 127.055),
          (lat: 37.546, lng: 127.056),
        ],
      );

      final Map<String, Object?> payload = await backupRepo
          .exportRealBackupPayload(exportedAtMs: 6000);
      expect(payload.containsKey('trackPoints'), isFalse);
      expect((payload['visitedCells'] as List).length, 1);

      // 기기 B(별도 인메모리 DB)에서 충돌 포함 복원 검증
      final AppDatabase dbB = AppDatabase.inMemory();
      addTearDown(dbB.close);
      final CellRepository cellRepoB = CellRepository(dbB);
      final PinRepository pinRepoB = PinRepository(dbB);
      final SessionRepository sessionRepoB = SessionRepository(dbB);
      final BackupDataRepository backupRepoB = BackupDataRepository(dbB);

      await cellRepoB.recordUnlockedCell(
        cellId: 102,
        firstAtMs: 2000,
        source: DataSourceMode.real,
        centerLat: 37.546,
        centerLng: 127.056,
      );
      await pinRepoB.insertPin(
        id: 'pin-shared',
        source: DataSourceMode.real,
        createdAtMs: 1000,
        pickMethod: PinPickMethod.symbol,
        lat: 37.545,
        lng: 127.055,
        cellId: 101,
        placeName: '더 오래된 이름',
      );

      final RestoreMergeResult result = await backupRepoB
          .restoreRealBackupPayload(payload);
      expect(result.mergedVisitedCells, 1);
      expect(result.mergedPassedCells, 1);
      expect(result.mergedPins, 1);
      expect(result.mergedSessions, 1);

      // 합집합 확인
      expect(await cellRepoB.getAllUnlockedCellIds(DataSourceMode.real), {
        101,
        102,
      });
      // 핀은 updated_at(5000 > 1000)이 최신인 백업 값으로 갱신됨
      final Pin? mergedPin = await pinRepoB.getPinById('pin-shared');
      expect(mergedPin?.placeName, '최신 이름');
      expect(mergedPin?.memo, '최신 메모');

      // 더 최신 로컬 핀(updatedAt 9000)이 있을 때 구버전 백업(5000)은 덮어쓰지 않음
      await pinRepoB.updatePin(
        id: 'pin-shared',
        updatedAtMs: 9000,
        placeName: '기기B 최신 이름',
      );
      final RestoreMergeResult secondMerge = await backupRepoB
          .restoreRealBackupPayload(payload);
      expect(secondMerge.mergedPins, 0);
      expect((await pinRepoB.getPinById('pin-shared'))?.placeName, '기기B 최신 이름');

      final ExplorationSessionWithRoute? restoredSess = await sessionRepoB
          .getSessionWithRoute('sess-1');
      expect(restoredSess, isNotNull);
      expect(restoredSess!.routePoints.length, 2);
      expect(
        SessionRepository.decodeDongGains(restoredSess.session.dongGains),
        {'1120069000': 12.5},
      );
    },
  );
}

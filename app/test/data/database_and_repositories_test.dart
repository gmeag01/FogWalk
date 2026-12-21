import 'package:app/conquest/cell_hierarchy_resolver.dart';
import 'package:app/conquest/conquest_asset_db.dart';
import 'package:app/conquest/conquest_service.dart';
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
  late ConquestAssetDb conquestDb;

  setUp(() {
    db = AppDatabase.inMemory();
    cellRepo = CellRepository(db);
    pinRepo = PinRepository(db);
    sessionRepo = SessionRepository(db);
    trackRepo = TrackPointRepository(db);
    settingsRepo = SettingsRepository(db);
    demoManager = DemoDataManager(db);
    conquestDb = ConquestAssetDb.createSampleInMemory(
      cellResolver: const GridCellHierarchyResolver(),
    );
    backupRepo = BackupDataRepository(
      db,
      ConquestService(cellRepository: cellRepo, assetDb: conquestDb),
      const GridCellHierarchyResolver(),
    );
  });

  tearDown(() async {
    await db.close();
    conquestDb.close();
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

  test('백업은 명세 8장 형식으로 내보내고 8-4 규칙으로 복원한다', () async {
    const GridCellHierarchyResolver resolver = GridCellHierarchyResolver();
    final int cellA = resolver.cellAt(37.545, 127.055, 10);
    final int cellB = resolver.cellAt(37.546, 127.056, 10);
    final int passed = resolver.cellAt(37.545, 127.055, 9);

    // 기기 A 데이터 준비
    await cellRepo.recordUnlockedCell(
      cellId: cellA,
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
      cellId: passed,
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
      cellId: cellA,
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
      points: const [(lat: 37.545, lng: 127.055), (lat: 37.546, lng: 127.056)],
    );

    final Map<String, Object?> payload = await backupRepo
        .exportRealBackupPayload(appVersion: '1.0.0', createdAtMs: 6000);
    expect(payload['createdAt'], 6000);
    expect(payload['app'], {'platform': 'android', 'version': '1.0.0'});
    expect(payload['conquestDbVersion'], 'sample-20261216+dev');
    final String hexA = cellA.toRadixString(16).padLeft(15, '0');
    expect(payload['visitedCells'], [
      [hexA, 1000],
    ]);
    expect((payload['passedCells'] as List).single, [
      passed.toRadixString(16).padLeft(15, '0'),
      1500,
    ]);
    final Map<String, Object?> pinJson =
        (payload['pins'] as List).single as Map<String, Object?>;
    expect(pinJson.containsKey('cellId'), isFalse);
    expect(pinJson.containsKey('dongCode'), isFalse);
    final Map<String, Object?> sessJson =
        (payload['sessions'] as List).single as Map<String, Object?>;
    expect(sessJson['dongGains'], {'1120069000': 12.5});
    expect(sessJson.containsKey('updatedAt'), isFalse);

    // 기기 B(별도 인메모리 DB): 같은 칸을 더 늦게, 다른 칸도 하나 해금
    final AppDatabase dbB = AppDatabase.inMemory();
    addTearDown(dbB.close);
    final CellRepository cellRepoB = CellRepository(dbB);
    final PinRepository pinRepoB = PinRepository(dbB);
    final SessionRepository sessionRepoB = SessionRepository(dbB);
    final BackupDataRepository backupRepoB = BackupDataRepository(
      dbB,
      ConquestService(cellRepository: cellRepoB, assetDb: conquestDb),
      resolver,
    );
    await cellRepoB.recordUnlockedCell(
      cellId: cellA,
      firstAtMs: 3000,
      source: DataSourceMode.real,
      centerLat: 37.545,
      centerLng: 127.055,
    );
    await cellRepoB.recordUnlockedCell(
      cellId: cellB,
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
      cellId: cellA,
      placeName: '더 오래된 이름',
    );
    // 기기 B에서 같은 탐험 기록이 이미 있으면 백업 값으로 덮어쓰지 않는다
    await sessionRepoB.upsertSession(
      id: 'sess-1',
      source: DataSourceMode.real,
      startedAtMs: 1000,
      endedAtMs: 4000,
      steps: 7,
      updatedAtMs: 1,
    );

    final List<int> file = await backupRepo.exportRealBackupGzip(
      appVersion: '1.0.0',
      createdAtMs: 6000,
    );
    final RestoreMergeResult result = await backupRepoB.restoreRealBackupGzip(
      file,
    );
    expect(result.mergedVisitedCells, 1); // cellA의 first_at만 앞당겨짐
    expect(result.mergedPassedCells, 1);
    expect(result.mergedPins, 1);
    expect(result.mergedSessions, 0);

    // 합집합, 같은 칸은 이른 first_at, 행정동은 conquest.db로 다시 계산
    final List<VisitedCell> cellsB = await dbB.select(dbB.visitedCells).get();
    expect(
      {for (final c in cellsB) c.cellId: c.firstAt},
      {cellA: 1000, cellB: 2000},
    );
    // 핀은 updated_at(5000 > 1000)이 최신인 백업 값, 칸·행정동은 위경도로 다시 계산
    final Pin? mergedPin = await pinRepoB.getPinById('pin-shared');
    expect(mergedPin?.placeName, '최신 이름');
    expect(mergedPin?.cellId, cellA);
    expect(mergedPin?.dongCode, '1120069000');
    expect(
      (await sessionRepoB.getSessionWithRoute('sess-1'))!.session.steps,
      7,
    );

    // 기록이 없는 새 기기에는 탐험 기록과 경로가 들어간다
    final AppDatabase dbC = AppDatabase.inMemory();
    addTearDown(dbC.close);
    final BackupDataRepository backupRepoC = BackupDataRepository(
      dbC,
      ConquestService(cellRepository: CellRepository(dbC), assetDb: conquestDb),
      resolver,
    );
    await backupRepoC.restoreRealBackupGzip(file);
    final ExplorationSessionWithRoute? restoredSess = await SessionRepository(
      dbC,
    ).getSessionWithRoute('sess-1');
    expect(restoredSess!.routePoints.length, 2);
    expect(SessionRepository.decodeDongGains(restoredSess.session.dongGains), {
      '1120069000': 12.5,
    });
    final VisitedCell restoredCell =
        (await dbC.select(dbC.visitedCells).get()).single;
    expect(restoredCell.dongCode, '1120069000');
    expect(restoredCell.reachable, isTrue);
  });

  test('formatVersion이 앱보다 크면 복원하지 않는다', () async {
    await expectLater(
      backupRepo.restoreRealBackupPayload(<String, Object?>{
        'formatVersion': 2,
      }),
      throwsA(isA<BackupTooNewException>()),
    );
  });
}

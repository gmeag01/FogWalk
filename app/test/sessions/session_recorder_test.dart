import 'package:app/conquest/cell_hierarchy_resolver.dart';
import 'package:app/conquest/conquest_asset_db.dart';
import 'package:app/data/database/app_database.dart';
import 'package:app/data/models/data_source_mode.dart';
import 'package:app/data/repositories/cell_repository.dart';
import 'package:app/data/repositories/pin_repository.dart';
import 'package:app/data/repositories/session_repository.dart';
import 'package:app/sessions/session_recorder.dart';
import 'package:app/unlock/model.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  late AppDatabase db;
  late ConquestAssetDb assetDb;
  late SessionRepository sessions;
  late SessionRecorder recorder;

  setUp(() {
    db = AppDatabase.inMemory();
    assetDb = ConquestAssetDb.createSampleInMemory(
      cellResolver: const GridCellHierarchyResolver(),
    );
    sessions = SessionRepository(db);
    recorder = SessionRecorder(
      database: db,
      sessionRepository: sessions,
      conquestAssetDb: assetDb,
    );
  });

  tearDown(() async {
    assetDb.close();
    await db.close();
  });

  Future<void> cell(
    int id,
    int firstAt, {
    bool reachable = true,
    DataSourceMode source = DataSourceMode.real,
  }) => CellRepository(db).recordUnlockedCell(
    cellId: id,
    firstAtMs: firstAt,
    source: source,
    centerLat: 37.545,
    centerLng: 127.055,
    dongCode: '1120069000', // 샘플 DB에서 갈 수 있는 칸 10개
    reachable: reachable,
  );

  test('탐험 ON~OFF가 기록 한 건과 단순화한 경로로 저장된다', () async {
    await cell(1, 500); // 탐험 전에 연 칸은 새 칸이 아니다
    recorder.start(source: DataSourceMode.real, startedAtMs: 1000);
    await cell(2, 1500);
    await cell(3, 1600);
    await cell(4, 1700, reachable: false);
    await cell(5, 1800, source: DataSourceMode.demo);
    await PinRepository(db).insertPin(
      id: 'p1',
      source: DataSourceMode.real,
      createdAtMs: 2000,
      pickMethod: PinPickMethod.longPress,
      lat: 37.545,
      lng: 127.055,
      cellId: 2,
    );

    recorder.onUnlockEvent(const ModeChanged(MotionMode.walking, 10));
    // 동쪽으로 곧게 걸으며 1m 안쪽으로 흔들린 점 11개
    for (int i = 0; i <= 10; i++) {
      recorder.onLocation(
        LocationSample(
          tMs: 10 + i,
          lat: 37.5 + (i.isEven ? 0.000005 : 0),
          lng: 127.0 + i * 0.0001,
          accuracyM: 5,
        ),
      );
    }
    recorder.onUnlockEvent(const ModeChanged(MotionMode.vehicle, 30));
    recorder.onLocation(
      const LocationSample(tMs: 31, lat: 37.6, lng: 127.1, accuracyM: 5),
    );
    recorder.onUnlockEvent(const WalkProgress(1200.5, 900400, 1500, 40));

    final String? id = await recorder.finish(endedAtMs: 5000);
    final ExplorationSessionWithRoute? saved = await sessions
        .getSessionWithRoute(id!);
    final ExplorationSession s = saved!.session;

    expect(s.startedAt, 1000);
    expect(s.endedAt, 5000);
    expect(s.newCells, 3);
    expect(SessionRepository.decodeDongGains(s.dongGains), {
      '1120069000': 20.0,
    });
    expect(s.pinCount, 1);
    expect(s.walkDistanceM, 1200.5);
    expect(s.walkDurationS, 900);
    expect(s.steps, 1500);
    // Encoded Polyline 정밀도 5라 소수 다섯째 자리로 반올림된다
    expect(saved.routePoints, [
      (lat: 37.50001, lng: 127.0),
      (lat: 37.50001, lng: 127.001),
    ]);
    expect(recorder.isRecording, isFalse);
  });

  test('정복률 증가폭은 100%에서 막는다', () async {
    for (int i = 1; i <= 3; i++) {
      await cell(i, 500);
    }
    recorder.start(source: DataSourceMode.real, startedAtMs: 1000);
    for (int i = 4; i <= 19; i++) {
      await cell(i, 1500);
    }
    final String? id = await recorder.finish(endedAtMs: 2000);
    final ExplorationSession s = (await sessions.getSessionWithRoute(id!))!
        .session;

    // 10칸 중 3칸을 연 동에서 16칸을 더 열어도 30% → 100%
    expect(s.newCells, 16);
    expect(SessionRepository.decodeDongGains(s.dongGains), {
      '1120069000': 70.0,
    });
  });

  test('기록 중이 아니면 저장하지 않는다', () async {
    expect(await recorder.finish(endedAtMs: 1), isNull);
    expect(await sessions.getSessions(DataSourceMode.real), isEmpty);
  });

  test('경로 단순화는 허용 오차보다 크게 꺾인 점을 남긴다', () {
    const List<LatLng> l = [
      (lat: 37.5, lng: 127.0),
      (lat: 37.5005, lng: 127.0005), // 직선에서 약 55m 벗어남
      (lat: 37.5, lng: 127.001),
    ];
    expect(simplifyRoute(l, 5), l);
  });

  test('차량 이동 후 다른 지역 도보 시 경로가 직선으로 이어지지 않고 구간별로 분리된다', () async {
    recorder.start(source: DataSourceMode.real, startedAtMs: 1000);

    // 1구간: 성수동에서 500m 직선 도보
    recorder.onUnlockEvent(const ModeChanged(MotionMode.walking, 10));
    for (int i = 0; i <= 5; i++) {
      recorder.onLocation(
        LocationSample(
          tMs: 10 + i * 1000,
          lat: 37.5446 + i * 0.0009,
          lng: 127.0557,
          accuracyM: 5,
        ),
      );
    }

    // 차량으로 약 1.8km 이동 후 2구간 도보 시작
    recorder.onUnlockEvent(const ModeChanged(MotionMode.vehicle, 10000));
    recorder.onUnlockEvent(const ModeChanged(MotionMode.walking, 20000));
    for (int i = 0; i <= 3; i++) {
      recorder.onLocation(
        LocationSample(
          tMs: 20000 + i * 1000,
          lat: 37.5600 + i * 0.0004,
          lng: 127.0600,
          accuracyM: 5,
        ),
      );
    }

    expect(recorder.routeSegments, hasLength(2));

    // 단순화 저장 후 재분할해도 2개 구간이 그대로 유지된다
    final List<LatLng> saved = simplifyRouteSegments(
      recorder.routeSegments,
      SessionRecorder.routeToleranceM,
    );
    final List<List<LatLng>> restored = splitRouteSegments(saved);
    expect(restored, hasLength(2));
    expect(restored.first.length, greaterThanOrEqualTo(2));
    expect(restored.last.length, greaterThanOrEqualTo(2));

    // 단일 500m 직선 도보만 저장해도 보강 덕분에 1개 구간으로 유지된다
    final List<LatLng> straightSaved = simplifyRouteSegments(
      const <List<LatLng>>[
        <LatLng>[(lat: 37.5446, lng: 127.0557), (lat: 37.5491, lng: 127.0557)],
      ],
      SessionRecorder.routeToleranceM,
    );
    expect(splitRouteSegments(straightSaved), hasLength(1));
  });
}

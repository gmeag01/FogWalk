import 'dart:typed_data';

import 'package:app/conquest/cell_hierarchy_resolver.dart';
import 'package:app/conquest/conquest_asset_db.dart';
import 'package:app/conquest/conquest_models.dart';
import 'package:app/conquest/conquest_service.dart';
import 'package:app/conquest/wkb_geometry.dart';
import 'package:app/data/database/app_database.dart';
import 'package:app/data/models/data_source_mode.dart';
import 'package:app/data/repositories/cell_repository.dart';
import 'package:app/theme/app_tokens.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;

void main() {
  late AppDatabase appDb;
  late CellRepository cellRepo;
  late GridCellHierarchyResolver resolver;
  late sqlite.Database rawConquestDb;
  late ConquestAssetDb conquestDb;
  late ConquestService conquestService;

  setUp(() {
    appDb = AppDatabase.inMemory();
    cellRepo = CellRepository(appDb);
    resolver = const GridCellHierarchyResolver();
    rawConquestDb = sqlite.sqlite3.openInMemory();
    ConquestAssetDb.createSchema(rawConquestDb);

    rawConquestDb.execute(
      "INSERT INTO meta (key, value) VALUES ('version', 'admdongkor-20261001+osm-20261216')",
    );

    // 행정동 A (성수2가3동, 갈 수 있는 칸 4개)
    final Uint8List dongABoundary = WkbCodec.encodePolygon(const <GeoPoint>[
      (lat: 37.540, lng: 127.050),
      (lat: 37.540, lng: 127.060),
      (lat: 37.550, lng: 127.060),
      (lat: 37.550, lng: 127.050),
      (lat: 37.540, lng: 127.050),
    ]);
    rawConquestDb.execute(
      '''
      INSERT INTO dong (dong_code, name, sigungu_code, sido_code, reachable_cells, boundary)
      VALUES ('1120069000', '성수2가3동', '11200', '11', 4, ?)
      ''',
      <Object?>[dongABoundary],
    );

    // 행정동 B (역삼1동, 갈 수 있는 칸 10개)
    final Uint8List dongBBoundary = WkbCodec.encodePolygon(const <GeoPoint>[
      (lat: 37.495, lng: 127.030),
      (lat: 37.495, lng: 127.040),
      (lat: 37.505, lng: 127.040),
      (lat: 37.505, lng: 127.030),
      (lat: 37.495, lng: 127.030),
    ]);
    rawConquestDb.execute(
      '''
      INSERT INTO dong (dong_code, name, sigungu_code, sido_code, reachable_cells, boundary)
      VALUES ('1168064000', '역삼1동', '11680', '11', 10, ?)
      ''',
      <Object?>[dongBBoundary],
    );

    // 후보 표 등록 (res 7 부모)
    void registerCandidates(
      double minLat,
      double maxLat,
      double minLng,
      double maxLng,
      String dongCode,
    ) {
      final Set<int> parents = <int>{};
      for (double lat = minLat; lat <= maxLat; lat += 0.002) {
        for (double lng = minLng; lng <= maxLng; lng += 0.002) {
          final int c10 = resolver.cellAt(lat, lng, 10);
          parents.add(resolver.parent(c10, 7));
        }
      }
      for (final int p7 in parents) {
        rawConquestDb.execute(
          'INSERT INTO dong_candidate (cell_res7, dong_code) VALUES (?, ?)',
          <Object?>[p7, dongCode],
        );
      }
    }

    registerCandidates(37.540, 37.550, 127.050, 127.060, '1120069000');
    registerCandidates(37.495, 37.505, 127.030, 127.040, '1168064000');

    // 제외 칸 등록: (37.548, 127.058)의 res 8 부모를 압축 제외 칸으로 등록
    final int excludedSample10 = resolver.cellAt(37.548, 127.058, 10);
    final int excludedParent8 = resolver.parent(excludedSample10, 8);
    rawConquestDb.execute(
      'INSERT INTO excluded_cell (cell) VALUES (?)',
      <Object?>[excludedParent8],
    );

    // 시군구·시도 지역 표
    rawConquestDb.execute(
      "INSERT INTO region (code, level, name, reachable_cells, boundary) VALUES ('11200', 'sigungu', '성동구', 4, ?)",
      <Object?>[dongABoundary],
    );
    rawConquestDb.execute(
      "INSERT INTO region (code, level, name, reachable_cells, boundary) VALUES ('11680', 'sigungu', '강남구', 10, ?)",
      <Object?>[dongBBoundary],
    );
    rawConquestDb.execute(
      "INSERT INTO region (code, level, name, reachable_cells, boundary) VALUES ('11', 'sido', '서울특별시', 14, ?)",
      <Object?>[dongABoundary],
    );

    conquestDb = ConquestAssetDb.fromDatabase(
      database: rawConquestDb,
      cellResolver: resolver,
    );
    conquestService = ConquestService(
      cellRepository: cellRepo,
      assetDb: conquestDb,
    );
  });

  tearDown(() async {
    conquestDb.close();
    await appDb.close();
  });

  test(
    'excluded_cell(res 8 부모 압축) 포함 칸은 reachable=false로 판정되어 정복률 분자에서 제외된다',
    () async {
      final int excluded10 = resolver.cellAt(37.548, 127.058, 10);
      final res = await conquestService.recordUnlockedCell(
        cellRes10: excluded10,
        firstAtMs: 1000,
        source: DataSourceMode.real,
        centerLat: 37.548,
        centerLng: 127.058,
      );

      expect(res.isNewlyUnlocked, isTrue);
      expect(res.resolution.dongCode, '1120069000');
      expect(res.resolution.reachable, isFalse);

      // 안개는 걷혀 visited_cell에 저장되었으나 정복률은 0% 유지
      expect(
        (await cellRepo.getAllUnlockedCellIds(DataSourceMode.real)).length,
        1,
      );
      final DongConquestProgress? progress = await conquestService
          .getDongProgress(dongCode: '1120069000', source: DataSourceMode.real);
      expect(progress?.unlockedReachableCells, 0);
      expect(progress?.ratePercent, 0.0);
    },
  );

  test('갈 수 있는 칸 해금 시 25/50/75/100%(정복) 배지, 방문 시·군·구 수, 지나친 칸 제외 검증', () async {
    // 지나친 칸은 정복률에 영향 없어야 함
    await cellRepo.recordPassedCell(
      cellId: resolver.cellAt(37.542, 127.052, 9),
      firstAtMs: 500,
      source: DataSourceMode.real,
    );

    // 성수2가3동 갈 수 있는 칸 4개 중 1~4개 순차 해금
    final List<GeoPoint> walkPoints = const [
      (lat: 37.541, lng: 127.051),
      (lat: 37.541, lng: 127.053),
      (lat: 37.543, lng: 127.051),
      (lat: 37.543, lng: 127.053),
    ];

    final List<ConquestBadgeTier> observedTiers = <ConquestBadgeTier>[];
    for (int i = 0; i < walkPoints.length; i++) {
      final pt = walkPoints[i];
      final int cell10 = resolver.cellAt(pt.lat, pt.lng, 10);
      await conquestService.recordUnlockedCell(
        cellRes10: cell10,
        firstAtMs: 1000 + i * 1000,
        source: DataSourceMode.real,
        centerLat: pt.lat,
        centerLng: pt.lng,
      );
      final DongConquestProgress? p = await conquestService.getDongProgress(
        dongCode: '1120069000',
        source: DataSourceMode.real,
      );
      observedTiers.add(p!.badgeTier);
    }

    expect(observedTiers, const [
      ConquestBadgeTier.tier25,
      ConquestBadgeTier.tier50,
      ConquestBadgeTier.tier75,
      ConquestBadgeTier.conquered,
    ]);

    // 역삼1동 1개 추가 해금 -> 방문 시군구 2곳(성동구, 강남구)
    final int gangnamCell = resolver.cellAt(37.500, 127.035, 10);
    await conquestService.recordUnlockedCell(
      cellRes10: gangnamCell,
      firstAtMs: 9000,
      source: DataSourceMode.real,
      centerLat: 37.500,
      centerLng: 127.035,
    );

    final ConquestSummary realSummary = await conquestService
        .getConquestSummary(DataSourceMode.real);
    expect(realSummary.visitedSigunguCount, 2);
    expect(realSummary.conqueredDongs.length, 1);
    expect(realSummary.conqueredDongs.first.dongName, '성수2가3동');
    expect(realSummary.totalUnlockedReachableCells, 5);

    // DEMO 모드는 별개 집계 (0%)
    final ConquestSummary demoSummary = await conquestService
        .getConquestSummary(DataSourceMode.demo);
    expect(demoSummary.visitedSigunguCount, 0);
    expect(demoSummary.totalUnlockedReachableCells, 0);

    // 성동구(100%)는 가장 밝은 안개 불투명도 0.15, 강남구(10%)는 0.55
    final Map<String, double> sigunguFog = realSummary.fogOpacityMapFor(
      RegionLevel.sigungu,
    );
    expect(sigunguFog['11200'], AppFogTokens.opacityFrom90Percent);
    expect(sigunguFog['11680'], AppFogTokens.opacityFrom5Percent);
  });

  test('설계 5-5 7단계 안개 불투명도 경계값 검증 (0.93 -> 0.15)', () {
    expect(AppFogTokens.opacityForRatePercent(0.0), 0.93);
    expect(AppFogTokens.opacityForRatePercent(0.2), 0.80);
    expect(AppFogTokens.opacityForRatePercent(1.0), 0.68);
    expect(AppFogTokens.opacityForRatePercent(5.0), 0.55);
    expect(AppFogTokens.opacityForRatePercent(20.0), 0.42);
    expect(AppFogTokens.opacityForRatePercent(50.0), 0.28);
    expect(AppFogTokens.opacityForRatePercent(90.0), 0.15);
    expect(AppFogTokens.opacityForRatePercent(100.0), 0.15);
  });

  test('탐험 전·후 행정동 정복률 증가폭(dong_gains) 계산', () {
    final Map<String, double> gains = conquestService.computeDongGainsPercent(
      beforeCountsByDong: const {'1120069000': 1},
      afterCountsByDong: const {'1120069000': 3, '1168064000': 2},
    );
    expect(gains['1120069000'], 50.0); // 25% -> 75%
    expect(gains['1168064000'], 20.0); // 0% -> 20%
  });

  test('conquest.db가 바뀌면 저장된 해금 칸의 행정동과 갈 수 있는 칸 여부를 다시 구한다', () async {
    // 옛 에셋 기준으로 행정동 없음·제외 칸으로 저장된 칸
    final int cell = resolver.cellAt(37.542, 127.052, 10);
    await cellRepo.recordUnlockedCell(
      cellId: cell,
      firstAtMs: 1000,
      source: DataSourceMode.real,
      centerLat: 37.542,
      centerLng: 127.052,
      reachable: false,
    );

    await conquestService.recomputeVisitedCells();

    final VisitedCell row = (await cellRepo.getAllUnlockedCells(
      DataSourceMode.real,
    )).single;
    expect(row.dongCode, '1120069000');
    expect(row.reachable, isTrue);
  });

  test('후보 행정동이 하나면 단순화한 경계 밖에 있어도 그 동으로 본다', () {
    // 성수2가3동의 res 7 후보 칸 안이지만 경계(127.050~127.060) 밖인 점
    const double lat = 37.5449;
    const double lng = 127.0499;
    final int cell = resolver.cellAt(lat, lng, 10);
    final int parent7 = resolver.parent(cell, 7);
    final candidates = rawConquestDb.select(
      'SELECT dong_code FROM dong_candidate WHERE cell_res7 = ?',
      [parent7],
    );
    expect(candidates.map((r) => r['dong_code']), ['1120069000']);

    final DongInfo? dong = conquestDb.findDongForCell(
      cellRes10: cell,
      centerLat: lat,
      centerLng: lng,
    );
    expect(dong?.dongCode, '1120069000');
  });
}

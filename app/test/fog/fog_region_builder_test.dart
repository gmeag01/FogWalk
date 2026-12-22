import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:app/conquest/cell_hierarchy_resolver.dart';
import 'package:app/conquest/conquest_asset_db.dart';
import 'package:app/conquest/conquest_models.dart';
import 'package:app/conquest/conquest_service.dart';
import 'package:app/conquest/wkb_geometry.dart' as wkb;
import 'package:app/data/database/app_database.dart';
import 'package:app/data/models/data_source_mode.dart';
import 'package:app/data/repositories/cell_repository.dart';
import 'package:app/fog/fog.dart';
import 'package:app/theme/app_tokens.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;

void main() {
  group('FogRegionBuilder (시·군·구 / 시·도 정복률 7단계 밝기)', () {
    late AppDatabase db;
    late ConquestAssetDb assetDb;
    late ConquestService conquestService;
    const GridCellHierarchyResolver resolver = GridCellHierarchyResolver();

    setUp(() {
      db = AppDatabase.inMemory();
      assetDb = ConquestAssetDb.createSampleInMemory(cellResolver: resolver);
      conquestService = ConquestService(
        cellRepository: CellRepository(db),
        assetDb: assetDb,
      );
    });

    tearDown(() async {
      assetDb.close();
      await db.close();
    });

    test('시·군·구 및 시·도 경계를 시계 방향(CW) 닫힌 폴리곤과 7단계 알파로 생성한다', () async {
      // 성수2가3동(성동구, 10칸) 중 3칸 해금 -> 성동구 30% (0.42), 나머지 0% (0.93)
      for (int i = 0; i < 3; i++) {
        final double lat = 37.5446 + i * 0.0012;
        final double lng = 127.0557;
        await conquestService.recordUnlockedCell(
          cellRes10: resolver.cellAt(lat, lng, 10),
          firstAtMs: 1000 + i,
          source: DataSourceMode.real,
          centerLat: lat,
          centerLng: lng,
        );
      }

      final ConquestSummary summary = await conquestService.getConquestSummary(
        DataSourceMode.real,
      );

      final List<FogPolygonSpec> sigunguSpecs = FogRegionBuilder.build(
        assetDb: assetDb,
        summary: summary,
        level: RegionLevel.sigungu,
      );
      expect(sigunguSpecs.length, 3);
      for (final FogPolygonSpec spec in sigunguSpecs) {
        expect(spec.coords.first, spec.coords.last);
        expect(FogMerger.signedArea(spec.coords), lessThan(0));
      }

      const FogRenderConfig config = FogRenderConfig();
      final FogPolygonSpec seongdong = sigunguSpecs.firstWhere(
        (s) => s.id.contains('_11200_'),
      );
      expect(
        seongdong.color.a,
        closeTo(
          config.effectiveRegionalOpacity(
            AppFogTokens.opacityFrom20Percent,
            RegionLevel.sigungu,
          ),
          0.01,
        ),
      );

      final FogPolygonSpec gangnam = sigunguSpecs.firstWhere(
        (s) => s.id.contains('_11680_'),
      );
      expect(
        gangnam.color.a,
        closeTo(
          config.effectiveRegionalOpacity(
            AppFogTokens.opacityZero,
            RegionLevel.sigungu,
          ),
          0.01,
        ),
      );

      final List<FogPolygonSpec> sidoSpecs = FogRegionBuilder.build(
        assetDb: assetDb,
        summary: summary,
        level: RegionLevel.sido,
      );
      expect(sidoSpecs.length, 1);
      // 서울 전체 46칸 중 3칸 해금 -> 6.52% -> opacityFrom5Percent (0.55) 매핑값
      expect(
        sidoSpecs.single.color.a,
        closeTo(
          config.effectiveRegionalOpacity(
            AppFogTokens.opacityFrom5Percent,
            RegionLevel.sido,
          ),
          0.01,
        ),
      );
      expect(
        config.effectiveRegionalOpacity(
          AppFogTokens.opacityZero,
          RegionLevel.sigungu,
        ),
        lessThan(
          config.effectiveRegionalOpacity(
            AppFogTokens.opacityZero,
            RegionLevel.sido,
          ),
        ),
      );
    });

    test('화면 BBox 밖 지역 폴리곤은 컬링한다', () async {
      final ConquestSummary summary = await conquestService.getConquestSummary(
        DataSourceMode.real,
      );
      const FogBounds jejuBounds = FogBounds(
        south: 33.1,
        west: 126.1,
        north: 33.6,
        east: 127.0,
      );

      final List<FogPolygonSpec> specs = FogRegionBuilder.build(
        assetDb: assetDb,
        summary: summary,
        level: RegionLevel.sigungu,
        viewportBounds: jejuBounds,
      );
      expect(specs, isEmpty);
    });

    test('단순화·초소형 섬 필터·캐시·불투명도 오버라이드가 정상 동작한다', () {
      final sqlite.Database rawDb = sqlite.sqlite3.openInMemory();
      ConquestAssetDb.createSchema(rawDb);
      rawDb.execute("INSERT INTO meta VALUES ('version', 'unit-test')");

      // 조밀한 원형 본토(120개 꼭짓점) + 아주 작은 부속 섬(span 0.0005 < 0.002)
      final List<wkb.GeoPoint> denseMainRing = List<wkb.GeoPoint>.generate(
        120,
        (int i) {
          final double angle = (2 * math.pi * i) / 120;
          return (
            lat: 37.50 + 0.05 * math.sin(angle),
            lng: 127.00 + 0.05 * math.cos(angle),
          );
        },
      );
      final List<wkb.GeoPoint> tinyIslet = <wkb.GeoPoint>[
        (lat: 37.5000, lng: 127.1000),
        (lat: 37.5005, lng: 127.1000),
        (lat: 37.5005, lng: 127.1005),
        (lat: 37.5000, lng: 127.1005),
      ];
      final List<wkb.GeoPoint> closedDenseMain = <wkb.GeoPoint>[
        ...denseMainRing,
        denseMainRing.first,
      ];
      final List<wkb.GeoPoint> closedTinyIslet = <wkb.GeoPoint>[
        ...tinyIslet,
        tinyIslet.first,
      ];
      rawDb.execute('INSERT INTO region VALUES (?, ?, ?, ?, ?)', <Object?>[
        '99001',
        'sigungu',
        '테스트구',
        100,
        wkb.WkbCodec.encodeMultiPolygon(<Uint8List>[
          wkb.WkbCodec.encodePolygon(closedDenseMain),
          wkb.WkbCodec.encodePolygon(closedTinyIslet),
        ]),
      ]);

      final ConquestAssetDb customDb = ConquestAssetDb.fromDatabase(
        database: rawDb,
        cellResolver: resolver,
      );
      final FogRegionGeometryCache cache = FogRegionGeometryCache();

      try {
        final List<FogPolygonSpec> rawSpecs = FogRegionBuilder.build(
          assetDb: customDb,
          level: RegionLevel.sigungu,
          simplify: false,
        );
        final List<FogPolygonSpec> simplifiedSpecs = FogRegionBuilder.build(
          assetDb: customDb,
          level: RegionLevel.sigungu,
          cache: cache,
          opacityOverrides: const <String, double>{'99001': 0.28},
        );
        final List<FogPolygonSpec> cachedSpecs = FogRegionBuilder.build(
          assetDb: customDb,
          level: RegionLevel.sigungu,
          cache: cache,
          opacityOverrides: const <String, double>{'99001': 0.55},
        );

        expect(rawSpecs.length, 2);
        expect(simplifiedSpecs.length, 1);
        expect(
          simplifiedSpecs.single.coords.length,
          lessThan(rawSpecs.first.coords.length),
        );
        expect(
          simplifiedSpecs.single.coords.first,
          simplifiedSpecs.single.coords.last,
        );
        expect(
          FogMerger.signedArea(simplifiedSpecs.single.coords),
          lessThan(0),
        );
        const FogRenderConfig config = FogRenderConfig();
        expect(
          simplifiedSpecs.single.color.a,
          closeTo(
            config.effectiveRegionalOpacity(0.28, RegionLevel.sigungu),
            0.01,
          ),
        );
        expect(
          cachedSpecs.single.color.a,
          closeTo(
            config.effectiveRegionalOpacity(0.55, RegionLevel.sigungu),
            0.01,
          ),
        );
        expect(cachedSpecs.single.coords, simplifiedSpecs.single.coords);
        expect(
          identical(
            simplifiedSpecs.single.coords.first,
            cachedSpecs.single.coords.first,
          ),
          isTrue,
        );
      } finally {
        cache.clear();
        customDb.close();
      }
    });

    test('전국 conquest.db 시·군·구/시·도 경계가 CW 닫힌 고리이고 서울 뷰포트가 빠르게 빌드된다', () {
      final File assetFile = File('assets/conquest/conquest.db');
      if (!assetFile.existsSync()) {
        return;
      }

      final sqlite.Database rawDb = sqlite.sqlite3.open(
        assetFile.path,
        mode: sqlite.OpenMode.readOnly,
      );
      final ConquestAssetDb realDb = ConquestAssetDb.fromDatabase(
        database: rawDb,
        cellResolver: resolver,
      );
      final FogRegionGeometryCache cache = FogRegionGeometryCache();

      try {
        expect(realDb.getRegions(RegionLevel.sigungu).length, 256);
        expect(realDb.getRegions(RegionLevel.sido).length, 16);

        final List<FogPolygonSpec> rawSigungu = FogRegionBuilder.build(
          assetDb: realDb,
          level: RegionLevel.sigungu,
          simplify: false,
        );
        final List<FogPolygonSpec> simpSigungu = FogRegionBuilder.build(
          assetDb: realDb,
          level: RegionLevel.sigungu,
          cache: cache,
          opacityOverrides: FogDevPreview.showcaseRegionalOpacities(
            RegionLevel.sigungu,
          ),
        );
        final List<FogPolygonSpec> simpSido = FogRegionBuilder.build(
          assetDb: realDb,
          level: RegionLevel.sido,
          cache: cache,
          opacityOverrides: FogDevPreview.showcaseRegionalOpacities(
            RegionLevel.sido,
          ),
        );

        final int rawVerts = rawSigungu.fold<int>(
          0,
          (int sum, FogPolygonSpec s) => sum + s.coords.length,
        );
        final int simpVerts = simpSigungu.fold<int>(
          0,
          (int sum, FogPolygonSpec s) => sum + s.coords.length,
        );
        expect(simpSigungu, isNotEmpty);
        expect(simpSido, isNotEmpty);
        expect(simpVerts, lessThan(rawVerts));
        expect(simpSigungu.length, lessThanOrEqualTo(rawSigungu.length));

        final Set<String> sigunguCodes = simpSigungu
            .map((FogPolygonSpec s) => s.id.split('_')[3])
            .toSet();
        final Set<String> sidoCodes = simpSido
            .map((FogPolygonSpec s) => s.id.split('_')[3])
            .toSet();
        expect(sigunguCodes.length, 256);
        expect(sidoCodes.length, 16);

        for (final FogPolygonSpec spec in <FogPolygonSpec>[
          ...simpSigungu,
          ...simpSido,
        ]) {
          expect(spec.coords.first, spec.coords.last);
          expect(FogMerger.signedArea(spec.coords), lessThan(0));
        }

        const FogBounds seoulBounds = FogBounds(
          south: 37.35,
          west: 126.70,
          north: 37.75,
          east: 127.25,
        );
        final Stopwatch sw = Stopwatch()..start();
        final List<FogPolygonSpec> seoulSpecs = FogRegionBuilder.build(
          assetDb: realDb,
          level: RegionLevel.sigungu,
          viewportBounds: seoulBounds,
          cache: cache,
          opacityOverrides: FogDevPreview.showcaseRegionalOpacities(
            RegionLevel.sigungu,
          ),
        );
        sw.stop();

        expect(seoulSpecs, isNotEmpty);
        expect(sw.elapsedMilliseconds, lessThan(50));
      } finally {
        cache.clear();
        realDb.close();
      }
    });

    test('안 B(전체 0.93 배경 + 구멍 뚫기)는 방문 지역만 구멍을 뚫고 미방문은 외곽선만 남긴다', () {
      final File assetFile = File('assets/conquest/conquest.db');
      if (!assetFile.existsSync()) {
        return;
      }

      final sqlite.Database rawDb = sqlite.sqlite3.open(
        assetFile.path,
        mode: sqlite.OpenMode.readOnly,
      );
      final ConquestAssetDb realDb = ConquestAssetDb.fromDatabase(
        database: rawDb,
        cellResolver: resolver,
      );
      final FogRegionGeometryCache cache = FogRegionGeometryCache();
      const HexFogCellGeometry geometry = HexFogCellGeometry();

      try {
        final List<FogPolygonSpec> specs = FogRegionBuilder.build(
          assetDb: realDb,
          level: RegionLevel.sido,
          cache: cache,
          opacityOverrides: FogDevPreview.showcaseRegionalOpacities(
            RegionLevel.sido,
          ),
          backgroundOuterRectCw: geometry.koreaOuterRectCw(),
        );

        final FogPolygonSpec fogMain = specs.firstWhere(
          (FogPolygonSpec s) => s.id == 'fog_main',
        );
        const FogRenderConfig config = FogRenderConfig();
        final double expectedSidoZero = config.effectiveRegionalOpacity(
          AppFogTokens.opacityZero,
          RegionLevel.sido,
        );
        expect(fogMain.color.a, closeTo(expectedSidoZero, 0.01));
        expect(FogMerger.signedArea(fogMain.coords), lessThan(0));
        expect(fogMain.holes, isNotEmpty);
        for (final List<FogGeoPoint> hole in fogMain.holes) {
          expect(hole.first, hole.last);
          expect(FogMerger.signedArea(hole), greaterThan(0));
        }

        final List<FogPolygonSpec> visitedSpecs = specs
            .where((FogPolygonSpec s) => s.id.startsWith('fog_region_sido_'))
            .toList();
        final List<FogPolygonSpec> unvisitedOutlines = specs
            .where((FogPolygonSpec s) => s.id.startsWith('fog_region_outline_'))
            .toList();
        expect(visitedSpecs, isNotEmpty);
        expect(unvisitedOutlines, isNotEmpty);
        for (final FogPolygonSpec v in visitedSpecs) {
          expect(v.color.a, lessThan(expectedSidoZero));
          expect(FogMerger.signedArea(v.coords), lessThan(0));
        }
        for (final FogPolygonSpec u in unvisitedOutlines) {
          expect(u.color.a, equals(0.0));
        }

        // 서울특별시(11)는 경기도(41) 외곽 안에 포함되므로 fog_main 구멍 수가
        // 방문 전체 서브 폴리곤 수보다 작아야 한다(중첩 구멍 방지).
        expect(fogMain.holes.length, lessThan(visitedSpecs.length));
      } finally {
        cache.clear();
        realDb.close();
      }
    });
  });
}

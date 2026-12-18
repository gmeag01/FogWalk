import 'package:app/conquest/cell_hierarchy_resolver.dart';
import 'package:app/conquest/conquest_asset_db.dart';
import 'package:app/conquest/conquest_models.dart';
import 'package:app/conquest/conquest_service.dart';
import 'package:app/data/database/app_database.dart';
import 'package:app/data/models/data_source_mode.dart';
import 'package:app/data/repositories/cell_repository.dart';
import 'package:app/fog/fog.dart';
import 'package:app/theme/app_tokens.dart';
import 'package:flutter_test/flutter_test.dart';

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

      final FogPolygonSpec seongdong = sigunguSpecs.firstWhere(
        (s) => s.id.contains('_11200_'),
      );
      expect(
        seongdong.color.a,
        closeTo(AppFogTokens.opacityFrom20Percent, 0.01),
      );

      final FogPolygonSpec gangnam = sigunguSpecs.firstWhere(
        (s) => s.id.contains('_11680_'),
      );
      expect(gangnam.color.a, closeTo(AppFogTokens.opacityZero, 0.01));

      final List<FogPolygonSpec> sidoSpecs = FogRegionBuilder.build(
        assetDb: assetDb,
        summary: summary,
        level: RegionLevel.sido,
      );
      expect(sidoSpecs.length, 1);
      // 서울 전체 46칸 중 3칸 해금 -> 6.52% -> opacityFrom5Percent (0.55)
      expect(
        sidoSpecs.single.color.a,
        closeTo(AppFogTokens.opacityFrom5Percent, 0.01),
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
  });
}

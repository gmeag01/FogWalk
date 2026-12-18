import 'package:app/fog/fog.dart';
import 'package:app/theme/app_tokens.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const HexFogCellGeometry geometry = HexFogCellGeometry();
  const FogRenderConfig config = FogRenderConfig();

  group('FogDevPreview (전체체험 프리뷰 데이터 검증)', () {
    test('체험 해금 좌표가 도넛 빈틈과 내부 해금 섬으로 정상 병합된다', () {
      final List<FogGeoPoint> unlocked = FogDevPreview.sampleUnlockedPoints(
        geometry: geometry,
      );
      final List<FogGeoPoint> passed = FogDevPreview.samplePassedPoints(
        geometry: geometry,
      );
      final Set<({double lat, double lng})> pending =
          FogDevPreview.samplePendingPoints(geometry: geometry);

      expect(unlocked.length, greaterThan(100));
      expect(passed.length, greaterThan(5));
      expect(pending.length, 2);

      final Set<FogHexCoord> coords = unlocked
          .map((p) => geometry.hexCoordAt(p.lat, p.lng, resolution: 10))
          .toSet();
      final FogMergeResult result = FogMerger.mergeCellRings(
        coords.map((c) => geometry.hexRingCcw(c, resolution: 10)),
      );

      expect(result.outerHoles.length, 1);
      expect(result.voidPolygons.length, 1);
      expect(result.voidPolygons.first.islandHoles.length, 1);
    });

    test('시·군·구 및 시·도 프리뷰 폴리곤이 CW 닫힌 고리와 7단계 불투명도를 모두 포함한다', () {
      for (final List<FogPolygonSpec> specs in <List<FogPolygonSpec>>[
        FogDevPreview.buildSigunguPreviewSpecs(
          geometry: geometry,
          config: config,
        ),
        FogDevPreview.buildSidoPreviewSpecs(geometry: geometry, config: config),
      ]) {
        final FogPolygonSpec mainBackdrop = specs.first;
        expect(mainBackdrop.id, 'fog_main');
        expect(mainBackdrop.coords.first, mainBackdrop.coords.last);
        expect(FogMerger.signedArea(mainBackdrop.coords), lessThan(0));
        expect(mainBackdrop.holes.length, 1);
        expect(FogMerger.signedArea(mainBackdrop.holes.first), greaterThan(0));

        final Set<int> alphas = <int>{};
        for (final FogPolygonSpec tile in specs.skip(1)) {
          expect(tile.coords.first, tile.coords.last);
          expect(FogMerger.signedArea(tile.coords), lessThan(0));
          alphas.add((tile.color.a * 100).round());
        }

        expect(
          alphas,
          containsAll(<int>[
            (AppFogTokens.opacityZero * 100).round(),
            (AppFogTokens.opacityAboveZero * 100).round(),
            (AppFogTokens.opacityFrom1Percent * 100).round(),
            (AppFogTokens.opacityFrom5Percent * 100).round(),
            (AppFogTokens.opacityFrom20Percent * 100).round(),
            (AppFogTokens.opacityFrom50Percent * 100).round(),
            (AppFogTokens.opacityFrom90Percent * 100).round(),
          ]),
        );
      }
    });
  });
}

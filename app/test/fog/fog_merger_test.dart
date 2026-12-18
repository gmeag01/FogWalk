import 'dart:math' as math;

import 'package:app/fog/fog.dart';
import 'package:flutter_test/flutter_test.dart';

Set<FogHexCoord> _generate1000Cells() {
  final Set<FogHexCoord> result = <FogHexCoord>{};
  const int radius = 19;
  for (int r = -radius; r <= radius; r++) {
    for (int q = -radius; q <= radius; q++) {
      final int s = -q - r;
      if (q.abs() <= radius && r.abs() <= radius && s.abs() <= radius) {
        final bool isIntentionalHole =
            (q >= 3 && q <= 5 && r >= -2 && r <= 0) ||
            (q >= -6 && q <= -4 && r >= 2 && r <= 4);
        if (!isIntentionalHole) {
          result.add(FogHexCoord(q, r));
          if (result.length == 1000) return result;
        }
      }
    }
  }
  return result;
}

Set<FogHexCoord> _generateDonutWithIsland() {
  final Set<FogHexCoord> result = <FogHexCoord>{};
  for (int q = -4; q <= 4; q++) {
    for (int r = -4; r <= 4; r++) {
      final int dist = <int>[q.abs(), r.abs(), (-q - r).abs()].reduce(math.max);
      if (dist == 3 || dist == 4) {
        result.add(FogHexCoord(q, r));
      }
    }
  }
  result.add(const FogHexCoord(0, 0));
  result.add(const FogHexCoord(1, 0));
  return result;
}

void main() {
  const HexFogCellGeometry geometry = HexFogCellGeometry();

  group('FogMerger (공유 변 상쇄 및 도넛/섬 처리)', () {
    test('단일 육각 칸은 1개의 반시계(CCW) 구멍과 0개의 빈틈을 만든다', () {
      final List<FogGeoPoint> ring = geometry.hexRingCcw(
        const FogHexCoord(0, 0),
        resolution: 10,
      );
      final FogMergeResult result = FogMerger.mergeCellRings(
        <List<FogGeoPoint>>[ring],
      );

      expect(result.mergedCellCount, 1);
      expect(result.outerHoles.length, 1);
      expect(result.outerHoles.first.length, 7);
      expect(FogMerger.signedArea(result.outerHoles.first), greaterThan(0));
      expect(result.voidPolygons, isEmpty);
    });

    test('인접한 두 육각 칸은 공유 변이 상쇄되어 1개의 10각형 구멍으로 합쳐진다', () {
      final List<List<FogGeoPoint>> rings = <List<FogGeoPoint>>[
        geometry.hexRingCcw(const FogHexCoord(0, 0), resolution: 10),
        geometry.hexRingCcw(const FogHexCoord(1, 0), resolution: 10),
      ];
      final FogMergeResult result = FogMerger.mergeCellRings(rings);

      expect(result.outerHoles.length, 1);
      expect(result.outerHoles.first.length, 11);
      expect(result.voidPolygons, isEmpty);
    });

    test('도넛 고리(중앙 미방문)는 외곽 구멍 1개와 시계 방향(CW) 빈틈 1개를 만든다', () {
      const List<FogHexCoord> ringCells = <FogHexCoord>[
        FogHexCoord(1, 0),
        FogHexCoord(1, -1),
        FogHexCoord(0, -1),
        FogHexCoord(-1, 0),
        FogHexCoord(-1, 1),
        FogHexCoord(0, 1),
      ];
      final FogMergeResult result = FogMerger.mergeCellRings(
        ringCells.map((c) => geometry.hexRingCcw(c, resolution: 10)),
      );

      expect(result.outerHoles.length, 1);
      expect(FogMerger.signedArea(result.outerHoles.first), greaterThan(0));
      expect(result.voidPolygons.length, 1);
      expect(
        FogMerger.signedArea(result.voidPolygons.first.coords),
        lessThan(0),
      );
      expect(result.voidPolygons.first.islandHoles, isEmpty);
    });

    test('도넛 빈틈 내부에 다시 해금된 섬이 있으면 빈틈 폴리곤의 islandHoles로 들어간다', () {
      final Set<FogHexCoord> cells = _generateDonutWithIsland();
      final FogMergeResult result = FogMerger.mergeCellRings(
        cells.map((c) => geometry.hexRingCcw(c, resolution: 10)),
      );

      expect(result.outerHoles.length, 1);
      expect(result.voidPolygons.length, 1);
      expect(result.voidPolygons.first.islandHoles.length, 1);
      expect(
        FogMerger.signedArea(result.voidPolygons.first.islandHoles.first),
        greaterThan(0),
      );
    });

    test('res 10 해금 칸 1,000개 병합이 200ms 이내에 완료된다', () {
      final Set<FogHexCoord> cells = _generate1000Cells();
      expect(cells.length, 1000);

      final FogMergeResult result = FogMerger.mergeCellRings(
        cells.map((c) => geometry.hexRingCcw(c, resolution: 10)),
      );

      expect(result.mergedCellCount, 1000);
      expect(result.outerHoles.length, 1);
      expect(result.voidPolygons.length, 2);
      expect(result.elapsedMillis, lessThan(200.0));
    });

    test('화면 BBox 컬링 시 화면 밖 칸을 건너뛰어 병합 칸 수를 줄인다', () {
      final Set<FogHexCoord> cells = _generate1000Cells();
      const FogBounds tinyCenterBounds = FogBounds(
        south: 37.5440,
        west: 127.0550,
        north: 37.5452,
        east: 127.0564,
      );

      final FogMergeResult result = FogMerger.mergeCellRings(
        cells.map((c) => geometry.hexRingCcw(c, resolution: 10)),
        viewportBounds: tinyCenterBounds,
      );

      expect(result.mergedCellCount, lessThan(30));
      expect(result.mergedCellCount, greaterThan(0));
    });

    test('toFilledPolygons는 도넛 외곽(CW)+빈틈 구멍(CCW)과 내부 섬(CW)을 분리 생성한다', () {
      final Set<FogHexCoord> cells = _generateDonutWithIsland();
      final FogMergeResult result = FogMerger.mergeCellRings(
        cells.map((c) => geometry.hexRingCcw(c, resolution: 10)),
      );

      final List<FogFilledPolygon> filled = FogMerger.toFilledPolygons(result);
      expect(filled.length, 2);

      // 첫 번째 폴리곤: 도넛 바깥 고리(CW) + 중앙 빈틈 구멍 1개(CCW)
      expect(FogMerger.signedArea(filled.first.coordsCw), lessThan(0));
      expect(filled.first.holesCcw.length, 1);
      expect(FogMerger.signedArea(filled.first.holesCcw.first), greaterThan(0));

      // 두 번째 폴리곤: 빈틈 안의 해금 섬(CW), 구멍 없음
      expect(FogMerger.signedArea(filled[1].coordsCw), lessThan(0));
      expect(filled[1].holesCcw, isEmpty);
    });
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:fog_poc/fog/fog_merger.dart';
import 'package:fog_poc/fog/hex_grid.dart';

void main() {
  group('FogMerger (공유 변 상쇄 및 도넛/섬 처리)', () {
    test('단일 육각 칸은 1개의 반시계(CCW) 구멍과 0개의 빈틈을 만든다', () {
      final ring = HexGrid.cellRingCcw(const HexCell(0, 0));
      final result = FogMerger.mergeCellRings([ring]);

      expect(result.mergedCellCount, 1);
      expect(result.outerHoles.length, 1);
      expect(result.outerHoles.first.length, 7); // 닫힌 6각형(7점)
      expect(FogMerger.signedArea(result.outerHoles.first), greaterThan(0));
      expect(result.voidPolygons, isEmpty);
    });

    test('인접한 두 육각 칸은 공유 변이 상쇄되어 1개의 10각형 구멍으로 합쳐진다', () {
      final rings = [
        HexGrid.cellRingCcw(const HexCell(0, 0)),
        HexGrid.cellRingCcw(const HexCell(1, 0)),
      ];
      final result = FogMerger.mergeCellRings(rings);

      expect(result.outerHoles.length, 1);
      // 닫힌 고리이므로 꼭짓점 10개 + 마지막 닫힘점 1개 = 11
      expect(result.outerHoles.first.length, 11);
      expect(result.voidPolygons, isEmpty);
    });

    test('도넛 고리(중앙 미방문)는 외곽 구멍 1개와 시계 방향(CW) 빈틈 1개를 만든다', () {
      const ringCells = [
        HexCell(1, 0),
        HexCell(1, -1),
        HexCell(0, -1),
        HexCell(-1, 0),
        HexCell(-1, 1),
        HexCell(0, 1),
      ];
      final result = FogMerger.mergeCellRings(
        ringCells.map(HexGrid.cellRingCcw),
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

    test('PoC #10: 도넛 빈틈 내부에 다시 해금된 섬이 있으면 빈틈 폴리곤의 islandHoles로 들어간다', () {
      final cells = HexGrid.generateDonutWithIsland();
      final result = FogMerger.mergeCellRings(cells.map(HexGrid.cellRingCcw));

      expect(result.outerHoles.length, 1);
      expect(result.voidPolygons.length, 1);
      expect(result.voidPolygons.first.islandHoles.length, 1);
      expect(
        FogMerger.signedArea(result.voidPolygons.first.islandHoles.first),
        greaterThan(0),
      );
    });

    test('PoC #1 성능: res 10 해금 칸 1,000개 병합이 수십 ms 이내에 완료된다', () {
      final cells = HexGrid.generate1000Cells();
      expect(cells.length, 1000);

      final result = FogMerger.mergeCellRings(cells.map(HexGrid.cellRingCcw));

      // ignore: avoid_print
      print(
        '1,000칸 병합 결과: outerHoles=${result.outerHoles.length}, '
        'voids=${result.voidPolygons.length}, '
        'elapsed=${result.elapsedMillis.toStringAsFixed(2)}ms',
      );

      expect(result.mergedCellCount, 1000);
      expect(result.outerHoles.length, 1);
      expect(result.voidPolygons.length, 2); // 의도적 빈틈 2개
      expect(result.elapsedMillis, lessThan(200.0));
    });

    test('화면 BBox 컬링 시 화면 밖 칸을 건너뛰어 저사양 기기 부하를 줄인다', () {
      final cells = HexGrid.generate1000Cells();
      const tinyCenterBounds = GeoBounds(
        south: 37.5440,
        west: 127.0550,
        north: 37.5452,
        east: 127.0564,
      );

      final result = FogMerger.mergeCellRings(
        cells.map(HexGrid.cellRingCcw),
        viewportBounds: tinyCenterBounds,
      );

      expect(result.mergedCellCount, lessThan(30));
      expect(result.mergedCellCount, greaterThan(0));
    });
  });
}

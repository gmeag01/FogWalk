import 'package:app/fog/fog.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const HexFogCellGeometry geometry = HexFogCellGeometry();

  group('FogZoomLevel.fromZoom', () {
    test('설계 5-5 확대 단계 경계값(Z15/13.5/12/9.5)에 따라 표시 단위가 전환된다', () {
      expect(FogZoomLevel.fromZoom(15.0), FogZoomLevel.res10);
      expect(FogZoomLevel.fromZoom(17.5), FogZoomLevel.res10);
      expect(FogZoomLevel.fromZoom(14.9), FogZoomLevel.res9);
      expect(FogZoomLevel.fromZoom(13.5), FogZoomLevel.res9);
      expect(FogZoomLevel.fromZoom(13.4), FogZoomLevel.res8);
      expect(FogZoomLevel.fromZoom(12.0), FogZoomLevel.res8);
      expect(FogZoomLevel.fromZoom(11.9), FogZoomLevel.sigungu);
      expect(FogZoomLevel.fromZoom(9.5), FogZoomLevel.sigungu);
      expect(FogZoomLevel.fromZoom(9.4), FogZoomLevel.sido);
      expect(FogZoomLevel.fromZoom(6.0), FogZoomLevel.sido);
    });

    test('각 확대 단계의 디버그 HUD 라벨과 줌 구간 문자열이 일치한다', () {
      expect(FogZoomLevel.res10.label, 'res10 (76m)');
      expect(FogZoomLevel.res10.zoomRangeLabel, 'Z15+');
      expect(FogZoomLevel.res9.label, 'res9 (152m)');
      expect(FogZoomLevel.res9.zoomRangeLabel, 'Z13.5~14.9');
      expect(FogZoomLevel.res8.label, 'res8 (456m)');
      expect(FogZoomLevel.res8.zoomRangeLabel, 'Z12~13.4');
      expect(FogZoomLevel.sigungu.label, '시·군·구');
      expect(FogZoomLevel.sigungu.zoomRangeLabel, 'Z9.5~11.9');
      expect(FogZoomLevel.sido.label, '시·도');
      expect(FogZoomLevel.sido.zoomRangeLabel, 'Z<9.5');
    });
  });

  group('HexFogCellGeometry', () {
    test('hexCenter와 hexCoordAt이 res 10/9/8에서 왕복 일치한다', () {
      const List<FogHexCoord> samples = <FogHexCoord>[
        FogHexCoord(0, 0),
        FogHexCoord(3, -2),
        FogHexCoord(-5, 4),
      ];
      for (final int res in <int>[10, 9, 8]) {
        for (final FogHexCoord expected in samples) {
          final FogGeoPoint center = geometry.hexCenter(
            expected,
            resolution: res,
          );
          final FogHexCoord actual = geometry.hexCoordAt(
            center.lat,
            center.lng,
            resolution: res,
          );
          expect(actual, expected, reason: 'res=$res center=$center');
        }
      }
    });

    test('인접 칸의 공유 변 꼭짓점이 마이크로도 단위로 정확히 일치한다', () {
      for (final int res in <int>[10, 9, 8]) {
        final List<FogGeoPoint> a = geometry.hexRingCcw(
          const FogHexCoord(0, 0),
          resolution: res,
        );
        final List<FogGeoPoint> b = geometry.hexRingCcw(
          const FogHexCoord(1, 0),
          resolution: res,
        );
        expect(a.first, a.last);
        expect(b.first, b.last);

        final FogMergeResult merged = FogMerger.mergeCellRings(
          <List<FogGeoPoint>>[a, b],
        );
        expect(merged.outerHoles.length, 1);
        expect(merged.outerHoles.first.length, 11);
      }
    });

    test('한반도 외곽 사각형은 시계 방향(CW) 닫힌 고리다', () {
      final List<FogGeoPoint> outer = geometry.koreaOuterRectCw();
      expect(outer.length, 5);
      expect(outer.first, outer.last);
      expect(FogMerger.signedArea(outer), lessThan(0));
    });

    test('expectedChildrenPerCell은 res 10/9/8 기준 자식 칸 수를 반환한다', () {
      expect(geometry.expectedChildrenPerCell(10), 1);
      expect(geometry.expectedChildrenPerCell(9), 4);
      expect(geometry.expectedChildrenPerCell(8), 36);
    });
  });
}

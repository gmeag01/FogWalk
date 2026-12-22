import 'package:app/fog/fog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:h3_flutter/h3_flutter.dart';

class _StubH3 implements H3 {
  static final BigInt cellA = BigInt.parse('8a30e1d80007fff', radix: 16);
  static final BigInt cellB = BigInt.parse('8a30e1d8000ffff', radix: 16);
  static final BigInt parentRes9 = BigInt.parse('8930e1d8003ffff', radix: 16);

  // 인접한 두 육각형(공유 변 1개) — cellA는 시계 방향(CW)으로 내려줘 정규화까지 검증한다.
  static const List<GeoCoord> _ringACw = <GeoCoord>[
    GeoCoord(lat: 37.5450, lon: 127.0550),
    GeoCoord(lat: 37.5458, lon: 127.0550),
    GeoCoord(lat: 37.5462, lon: 127.0557),
    GeoCoord(lat: 37.5458, lon: 127.0564),
    GeoCoord(lat: 37.5450, lon: 127.0564),
    GeoCoord(lat: 37.5446, lon: 127.0557),
  ];

  // cellA와 (37.5458, 127.0564) ~ (37.5450, 127.0564) 변을 공유하는 인접 육각형(CCW).
  static const List<GeoCoord> _ringBCcw = <GeoCoord>[
    GeoCoord(lat: 37.5450, lon: 127.0564),
    GeoCoord(lat: 37.5446, lon: 127.0571),
    GeoCoord(lat: 37.5450, lon: 127.0578),
    GeoCoord(lat: 37.5458, lon: 127.0578),
    GeoCoord(lat: 37.5462, lon: 127.0571),
    GeoCoord(lat: 37.5458, lon: 127.0564),
  ];

  @override
  BigInt geoToCell(GeoCoord geoCoord, int res) {
    if (res == 9) return parentRes9;
    return geoCoord.lon < 127.0564 ? cellA : cellB;
  }

  @override
  int getResolution(BigInt h3Index) => h3Index == parentRes9 ? 9 : 10;

  @override
  BigInt cellToParent(BigInt h3Index, int resolution) {
    if (resolution == 9) return parentRes9;
    return h3Index;
  }

  @override
  List<BigInt> cellToChildren(BigInt h3Index, int resolution) {
    if (h3Index == parentRes9 && resolution == 10) {
      return <BigInt>[cellA, cellB];
    }
    return <BigInt>[h3Index];
  }

  @override
  GeoCoord cellToGeo(BigInt h3Index) {
    if (h3Index == cellA) {
      return const GeoCoord(lat: 37.5454, lon: 127.0557);
    }
    return const GeoCoord(lat: 37.5454, lon: 127.0571);
  }

  @override
  List<GeoCoord> cellToBoundary(BigInt h3Index) {
    return h3Index == cellA ? _ringACw : _ringBCcw;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('H3FogCellGeometry (노션 #2 H3 v4 기하 교체)', () {
    final H3FogCellGeometry geometry = H3FogCellGeometry(_StubH3());

    test('cellAt·parentCell·childCells·cellCenter·자식 칸 수가 H3 계층을 따른다', () {
      final int res10A = geometry.cellAt(37.5454, 127.0557, resolution: 10);
      final int res10B = geometry.cellAt(37.5454, 127.0571, resolution: 10);
      final int res9 = geometry.parentCell(res10A, targetResolution: 9);

      expect(res10A, _StubH3.cellA.toInt());
      expect(res10B, _StubH3.cellB.toInt());
      expect(res9, _StubH3.parentRes9.toInt());
      expect(geometry.childCells(res9, childResolution: 10), <int>[
        res10A,
        res10B,
      ]);

      final FogGeoPoint center = geometry.cellCenter(res10A, resolution: 10);
      expect(center.lat, closeTo(37.5454, 1e-6));
      expect(center.lng, closeTo(127.0557, 1e-6));

      expect(geometry.expectedChildrenPerCell(10), 1);
      expect(geometry.expectedChildrenPerCell(9), 7);
      expect(geometry.expectedChildrenPerCell(8), 49);
    });

    test('cellRingCcw는 열린 CW/CCW 경계를 닫힌 CCW 고리로 정규화하고 인접 칸을 병합한다', () {
      final int res10A = _StubH3.cellA.toInt();
      final int res10B = _StubH3.cellB.toInt();

      final List<FogGeoPoint> ringA = geometry.cellRingCcw(
        res10A,
        resolution: 10,
      );
      final List<FogGeoPoint> ringB = geometry.cellRingCcw(
        res10B,
        resolution: 10,
      );

      expect(ringA.length, 7);
      expect(ringA.first, ringA.last);
      expect(FogMerger.signedArea(ringA), greaterThan(0));
      expect(ringB.length, 7);
      expect(ringB.first, ringB.last);
      expect(FogMerger.signedArea(ringB), greaterThan(0));

      final FogMergeResult merged = FogMerger.mergeCellRings(
        <List<FogGeoPoint>>[ringA, ringB],
      );
      expect(merged.outerHoles.length, 1);
      expect(merged.outerHoles.first.length, 11);
      expect(merged.voidPolygons, isEmpty);
    });
  });
}

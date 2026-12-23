import 'dart:math' as math;

import 'package:h3_flutter/h3_flutter.dart';

import 'fog_merger.dart';
import 'fog_models.dart';

/// 축 좌표(Axial) 기반 육각 칸 좌표 (`HexFogCellGeometry` 테스트·프리뷰용).
final class FogHexCoord {
  const FogHexCoord(this.q, this.r);

  final int q;
  final int r;

  @override
  bool operator ==(Object other) =>
      other is FogHexCoord && q == other.q && r == other.r;

  @override
  int get hashCode => Object.hash(q, r);

  @override
  String toString() => 'FogHexCoord($q, $r)';
}

/// 안개 렌더러가 사용하는 육각 칸 경계 및 한반도 외곽 좌표 추상화.
abstract interface class FogCellGeometry {
  /// 한반도 전체를 덮는 고정 외곽 사각형 (시계 방향 CW, 닫힌 고리).
  List<FogGeoPoint> koreaOuterRectCw();

  /// 위경도를 지정 해상도(res 10/9/8)의 int64 칸 ID로 변환한다.
  int cellAt(double lat, double lng, {required int resolution});

  /// [cellId]를 상위 [targetResolution] 해상도 부모 칸 ID로 변환한다.
  int parentCell(int cellId, {required int targetResolution});

  /// [cellId]에 속한 하위 [childResolution] 자식 칸 ID 목록을 반환한다.
  List<int> childCells(int cellId, {required int childResolution});

  /// 칸의 반시계 방향(CCW) 닫힌 꼭짓점 고리를 반환한다.
  List<FogGeoPoint> cellRingCcw(int cellId, {required int resolution});

  /// 칸 중심 위경도를 반환한다.
  FogGeoPoint cellCenter(int cellId, {required int resolution});

  /// 해당 해상도 1칸에 포함되는 기준 `res 10` 자식 칸 수 (부분 해금 비율 계산용).
  int expectedChildrenPerCell(int resolution);
}

/// 요약 그림과 동네 그림이 쓰는 칸 모양. 지도 안개와 같은 H3 칸을 써야 연 칸의 자리가 맞는다.
///
/// 앱을 시작할 때 H3로 바꾼다. 네이티브 라이브러리가 없는 테스트에서는 육각 격자가 남는다.
FogCellGeometry appCellGeometry = const HexFogCellGeometry();

/// 한반도·주변 바다·북한까지 덮어 네이버 타일 경계와 간척지 이음새를 가리는 외곽 사각형 (CW, 닫힌 고리).
const List<FogGeoPoint> _koreaOuterRectCw = <FogGeoPoint>[
  FogGeoPoint(28.0, 118.0),
  FogGeoPoint(44.0, 118.0),
  FogGeoPoint(44.0, 138.0),
  FogGeoPoint(28.0, 138.0),
  FogGeoPoint(28.0, 118.0),
];

/// 실제 `h3_flutter` v4 네이티브 바인딩 기반 육각 칸 기하 구현 (노션 #2).
///
/// 앱 전역의 `H3CellIndex`(`AppDependencies.cellResolver`)가 이미 로드한 [H3] 인스턴스를
/// 재사용하므로 해금 엔진·로컬 DB·정복률(`conquest.db`)과 칸 ID가 100% 일치한다.
final class H3FogCellGeometry implements FogCellGeometry {
  const H3FogCellGeometry(this._h3);

  final H3 _h3;

  @override
  List<FogGeoPoint> koreaOuterRectCw() => _koreaOuterRectCw;

  @override
  int cellAt(double lat, double lng, {required int resolution}) {
    return _h3.geoToCell(GeoCoord(lat: lat, lon: lng), resolution).toInt();
  }

  @override
  int parentCell(int cellId, {required int targetResolution}) {
    final BigInt index = BigInt.from(cellId);
    final int currentRes = _h3.getResolution(index);
    if (currentRes == targetResolution) {
      return cellId;
    }
    return _h3.cellToParent(index, targetResolution).toInt();
  }

  @override
  List<int> childCells(int cellId, {required int childResolution}) {
    final BigInt index = BigInt.from(cellId);
    final int currentRes = _h3.getResolution(index);
    if (currentRes == childResolution) {
      return <int>[cellId];
    }
    return _h3
        .cellToChildren(index, childResolution)
        .map((BigInt child) => child.toInt())
        .toList(growable: false);
  }

  @override
  FogGeoPoint cellCenter(int cellId, {required int resolution}) {
    final GeoCoord coord = _h3.cellToGeo(BigInt.from(cellId));
    return FogGeoPoint(coord.lat, coord.lon);
  }

  @override
  List<FogGeoPoint> cellRingCcw(int cellId, {required int resolution}) {
    final List<GeoCoord> boundary = _h3.cellToBoundary(BigInt.from(cellId));
    if (boundary.isEmpty) {
      return const <FogGeoPoint>[];
    }

    final List<FogGeoPoint> ring = boundary
        .map((GeoCoord c) => FogGeoPoint(c.lat, c.lon))
        .toList();
    if (ring.first != ring.last) {
      ring.add(ring.first);
    }

    // 네이버 역안개 구멍 및 FogMerger 공유 변 상쇄는 CCW 방향(양수 면적)을 전제로 한다.
    if (FogMerger.signedArea(ring) < 0) {
      return ring.reversed.toList(growable: false);
    }
    return ring;
  }

  @override
  int expectedChildrenPerCell(int resolution) {
    return switch (resolution) {
      10 => 1,
      9 => 7,
      8 => 49,
      _ => throw ArgumentError.value(
        resolution,
        'resolution',
        '지원하는 안개 육각 해상도는 8, 9, 10입니다.',
      ),
    };
  }
}

/// 네이티브 H3 라이브러리가 없는 위젯 테스트·프리뷰 환경에서 사용하는 순수 Dart 육각 격자 폴백.
///
/// 정수 격자 좌표(`_latticeToGeo`)를 사용해 인접 칸의 공유 변이 부동소수점 오차 없이
/// 마이크로도 단위까지 정확히 일치하므로 공유 변 상쇄 병합이 깨지지 않는다.
final class HexFogCellGeometry implements FogCellGeometry {
  const HexFogCellGeometry();

  static const double anchorLat = 37.5446;
  static const double anchorLng = 127.0557;
  static const double hexEdgeMeters = 76.0;
  static const int _coordBias = 1 << 19;

  static const double _metersPerDegLat = 110990.0;
  static final double _metersPerDegLng =
      111320.0 * math.cos(anchorLat * math.pi / 180.0);

  static final double _unitX = (math.sqrt(3) / 2.0) * hexEdgeMeters;
  static const double _unitY = hexEdgeMeters / 2.0;

  static int _pack(int resolution, FogHexCoord coord) {
    final int uq = (coord.q + _coordBias) & 0xFFFFF;
    final int ur = (coord.r + _coordBias) & 0xFFFFF;
    return (resolution << 40) | (uq << 20) | ur;
  }

  static ({int resolution, FogHexCoord coord}) _unpack(int cellId) {
    final int resolution = (cellId >> 40) & 0xF;
    final int q = ((cellId >> 20) & 0xFFFFF) - _coordBias;
    final int r = (cellId & 0xFFFFF) - _coordBias;
    return (resolution: resolution, coord: FogHexCoord(q, r));
  }

  @override
  List<FogGeoPoint> koreaOuterRectCw() => _koreaOuterRectCw;

  @override
  int cellAt(double lat, double lng, {required int resolution}) {
    return _pack(resolution, hexCoordAt(lat, lng, resolution: resolution));
  }

  @override
  int parentCell(int cellId, {required int targetResolution}) {
    final ({int resolution, FogHexCoord coord}) decoded = _unpack(cellId);
    if (decoded.resolution == targetResolution) {
      return cellId;
    }
    final FogGeoPoint center = hexCenter(
      decoded.coord,
      resolution: decoded.resolution,
    );
    return cellAt(center.lat, center.lng, resolution: targetResolution);
  }

  @override
  List<int> childCells(int cellId, {required int childResolution}) {
    final ({int resolution, FogHexCoord coord}) decoded = _unpack(cellId);
    if (decoded.resolution == childResolution) {
      return <int>[cellId];
    }
    final FogGeoPoint center = hexCenter(
      decoded.coord,
      resolution: decoded.resolution,
    );
    final FogHexCoord centerChild = hexCoordAt(
      center.lat,
      center.lng,
      resolution: childResolution,
    );
    final List<int> result = <int>[];
    for (int dq = -1; dq <= 1; dq++) {
      for (int dr = -1; dr <= 1; dr++) {
        if ((dq + dr).abs() <= 1) {
          result.add(
            _pack(
              childResolution,
              FogHexCoord(centerChild.q + dq, centerChild.r + dr),
            ),
          );
        }
      }
    }
    return result;
  }

  @override
  FogGeoPoint cellCenter(int cellId, {required int resolution}) {
    final ({int resolution, FogHexCoord coord}) decoded = _unpack(cellId);
    return hexCenter(decoded.coord, resolution: resolution);
  }

  @override
  List<FogGeoPoint> cellRingCcw(int cellId, {required int resolution}) {
    final ({int resolution, FogHexCoord coord}) decoded = _unpack(cellId);
    return hexRingCcw(decoded.coord, resolution: resolution);
  }

  @override
  int expectedChildrenPerCell(int resolution) {
    return switch (resolution) {
      10 => 1,
      9 => 4,
      8 => 36,
      _ => throw ArgumentError.value(
        resolution,
        'resolution',
        '지원하는 안개 육각 해상도는 8, 9, 10입니다.',
      ),
    };
  }

  int _scaleForResolution(int resolution) {
    return switch (resolution) {
      10 => 1,
      9 => 2,
      8 => 6,
      _ => throw ArgumentError.value(
        resolution,
        'resolution',
        '지원하는 안개 육각 해상도는 8, 9, 10입니다.',
      ),
    };
  }

  FogGeoPoint _latticeToGeo(int gx, int gy) {
    final double metersEast = gx * _unitX;
    final double metersNorth = gy * _unitY;
    final double lat =
        ((anchorLat + metersNorth / _metersPerDegLat) * 1000000).round() /
        1000000.0;
    final double lng =
        ((anchorLng + metersEast / _metersPerDegLng) * 1000000).round() /
        1000000.0;
    return FogGeoPoint(lat, lng);
  }

  FogHexCoord hexCoordAt(double lat, double lng, {required int resolution}) {
    final int scale = _scaleForResolution(resolution);
    final double metersEast = (lng - anchorLng) * _metersPerDegLng;
    final double metersNorth = (lat - anchorLat) * _metersPerDegLat;

    final double fx = metersEast / (_unitX * scale);
    final double fy = metersNorth / (_unitY * scale);

    final double rFrac = fy / 3.0;
    final double qFrac = (fx - rFrac) / 2.0;
    final double sFrac = -qFrac - rFrac;

    int rq = qFrac.round();
    int rr = rFrac.round();
    final int rs = sFrac.round();

    final double qDiff = (rq - qFrac).abs();
    final double rDiff = (rr - rFrac).abs();
    final double sDiff = (rs - sFrac).abs();

    if (qDiff > rDiff && qDiff > sDiff) {
      rq = -rr - rs;
    } else if (rDiff > sDiff) {
      rr = -rq - rs;
    }
    return FogHexCoord(rq, rr);
  }

  FogGeoPoint hexCenter(FogHexCoord coord, {required int resolution}) {
    final int scale = _scaleForResolution(resolution);
    final int gx = (2 * coord.q + coord.r) * scale;
    final int gy = (3 * coord.r) * scale;
    return _latticeToGeo(gx, gy);
  }

  List<FogGeoPoint> hexRingCcw(FogHexCoord coord, {required int resolution}) {
    final int scale = _scaleForResolution(resolution);
    final int cx = (2 * coord.q + coord.r) * scale;
    final int cy = (3 * coord.r) * scale;

    final FogGeoPoint v0 = _latticeToGeo(cx + scale, cy + scale);
    final FogGeoPoint v1 = _latticeToGeo(cx, cy + 2 * scale);
    final FogGeoPoint v2 = _latticeToGeo(cx - scale, cy + scale);
    final FogGeoPoint v3 = _latticeToGeo(cx - scale, cy - scale);
    final FogGeoPoint v4 = _latticeToGeo(cx, cy - 2 * scale);
    final FogGeoPoint v5 = _latticeToGeo(cx + scale, cy - scale);
    return <FogGeoPoint>[v0, v1, v2, v3, v4, v5, v0];
  }
}

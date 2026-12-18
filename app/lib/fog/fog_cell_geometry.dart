import 'dart:math' as math;

import 'fog_models.dart';

/// 축 좌표(Axial) 기반 육각 칸 좌표.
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

  /// 위경도를 지정 해상도(res 10/9/8) 육각 격자 좌표로 변환한다.
  FogHexCoord hexCoordAt(double lat, double lng, {required int resolution});

  /// 육각 칸의 반시계 방향(CCW) 닫힌 꼭짓점 고리(7개 점)를 반환한다.
  List<FogGeoPoint> hexRingCcw(FogHexCoord coord, {required int resolution});

  /// 육각 칸 중심 위경도를 반환한다.
  FogGeoPoint hexCenter(FogHexCoord coord, {required int resolution});

  /// 해당 해상도 1칸에 포함되는 기준 `res 10` 자식 칸 수 (부분 해금 비율 계산용).
  int expectedChildrenPerCell(int resolution);
}

// shortcut: H3 바인딩(h3_flutter 또는 Java h3-java) 도입 전까지 H3 res 10/9/8 크기에 맞춘 축좌표 육각 격자(HexFogCellGeometry)로 경계를 생성한다. H3 확정 후 H3FogCellGeometry로 교체
/// H3 res 10 크기(한 변 약 76m)에 맞춘 순수 Dart 육각 격자 기하 구현.
///
/// 정수 격자 좌표(`_latticeToGeo`)를 사용해 인접 칸의 공유 변이 부동소수점 오차 없이
/// 마이크로도 단위까지 정확히 일치하므로 공유 변 상쇄 병합이 깨지지 않는다.
final class HexFogCellGeometry implements FogCellGeometry {
  const HexFogCellGeometry();

  static const double anchorLat = 37.5446;
  static const double anchorLng = 127.0557;
  static const double hexEdgeMeters = 76.0;

  static const double _metersPerDegLat = 110990.0;
  static final double _metersPerDegLng =
      111320.0 * math.cos(anchorLat * math.pi / 180.0);

  static final double _unitX = (math.sqrt(3) / 2.0) * hexEdgeMeters;
  static const double _unitY = hexEdgeMeters / 2.0;

  static const List<FogGeoPoint> _koreaOuterRect = <FogGeoPoint>[
    FogGeoPoint(32.5, 124.0),
    FogGeoPoint(39.0, 124.0),
    FogGeoPoint(39.0, 132.5),
    FogGeoPoint(32.5, 132.5),
    FogGeoPoint(32.5, 124.0),
  ];

  @override
  List<FogGeoPoint> koreaOuterRectCw() => _koreaOuterRect;

  @override
  int expectedChildrenPerCell(int resolution) {
    // shortcut: 실제 H3에서는 res 9=7개, res 8=49개이며 현재 scale 2/6 격자에서는 면적비(4/36)를 사용한다.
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

  @override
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

  @override
  FogGeoPoint hexCenter(FogHexCoord coord, {required int resolution}) {
    final int scale = _scaleForResolution(resolution);
    final int gx = (2 * coord.q + coord.r) * scale;
    final int gy = (3 * coord.r) * scale;
    return _latticeToGeo(gx, gy);
  }

  @override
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

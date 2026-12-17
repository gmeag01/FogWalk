import 'dart:math' as math;

/// 위경도 좌표 (순수 Dart 모델 — Flutter/NaverMap 비의존, Isolate 실행 가능).
class GeoPoint {
  final double lat;
  final double lng;

  const GeoPoint(this.lat, this.lng);

  /// 1e-6도(약 0.11m) 단위 정수 키로 변환해 부동소수점 오차 없는 변 상쇄에 사용한다.
  int get latMicro => (lat * 1000000).round();
  int get lngMicro => (lng * 1000000).round();

  @override
  bool operator ==(Object other) =>
      other is GeoPoint &&
      latMicro == other.latMicro &&
      lngMicro == other.lngMicro;

  @override
  int get hashCode => Object.hash(latMicro, lngMicro);

  @override
  String toString() => 'GeoPoint($lat, $lng)';
}

/// 축 좌표(Axial) 기반 육각 칸 ID.
class HexCell {
  final int q;
  final int r;

  const HexCell(this.q, this.r);

  @override
  bool operator ==(Object other) =>
      other is HexCell && q == other.q && r == other.r;

  @override
  int get hashCode => Object.hash(q, r);

  @override
  String toString() => 'HexCell($q, $r)';
}

/// 사각형 경계(BBox).
class GeoBounds {
  final double south;
  final double west;
  final double north;
  final double east;

  const GeoBounds({
    required this.south,
    required this.west,
    required this.north,
    required this.east,
  });

  /// 중심 기준 scale 배(예: 1.5배)로 확장한 영역.
  GeoBounds expanded(double scale) {
    final latSpan = (north - south) * scale / 2.0;
    final lngSpan = (east - west) * scale / 2.0;
    final centerLat = (north + south) / 2.0;
    final centerLng = (east + west) / 2.0;
    return GeoBounds(
      south: centerLat - latSpan,
      west: centerLng - lngSpan,
      north: centerLat + latSpan,
      east: centerLng + lngSpan,
    );
  }

  bool contains(double lat, double lng) =>
      lat >= south && lat <= north && lng >= west && lng <= east;
}

/// H3 res 10 크기(한 변 약 76m)에 맞춘 경량 육각 격자 유틸리티.
class HexGrid {
  /// 기준점: 서울숲 / 성수1가1동.
  static const double anchorLat = 37.5446;
  static const double anchorLng = 127.0557;
  static const double hexEdgeMeters = 76.0;

  static const double _metersPerDegLat = 110990.0;
  static final double _metersPerDegLng =
      111320.0 * math.cos(anchorLat * math.pi / 180.0);

  static final double _unitX = (math.sqrt(3) / 2.0) * hexEdgeMeters;
  static final double _unitY = hexEdgeMeters / 2.0;

  /// 한반도 전체를 덮는 고정 외곽 사각형 (시계 방향 CW, 닫힌 고리).
  static List<GeoPoint> koreaOuterRectCw() {
    const sw = GeoPoint(32.5, 124.0);
    const nw = GeoPoint(39.0, 124.0);
    const ne = GeoPoint(39.0, 132.5);
    const se = GeoPoint(32.5, 132.5);
    return const [sw, nw, ne, se, sw];
  }

  static GeoPoint _latticeToGeo(int gx, int gy) {
    final metersEast = gx * _unitX;
    final metersNorth = gy * _unitY;
    final lat =
        ((anchorLat + metersNorth / _metersPerDegLat) * 1000000).round() /
        1000000.0;
    final lng =
        ((anchorLng + metersEast / _metersPerDegLng) * 1000000).round() /
        1000000.0;
    return GeoPoint(lat, lng);
  }

  /// 육각 칸 중심 좌표.
  static GeoPoint cellCenter(HexCell cell) {
    final gx = 2 * cell.q + cell.r;
    final gy = 3 * cell.r;
    return _latticeToGeo(gx, gy);
  }

  /// 육각 칸의 반시계 방향(CCW) 6개 꼭짓점(닫힌 고리: 7개 점).
  /// 정수 격자 좌표를 사용하므로 인접 칸끼리 공유 변이 오차 없이 정확히 일치한다.
  static List<GeoPoint> cellRingCcw(HexCell cell) {
    final cx = 2 * cell.q + cell.r;
    final cy = 3 * cell.r;
    final v0 = _latticeToGeo(cx + 1, cy + 1);
    final v1 = _latticeToGeo(cx, cy + 2);
    final v2 = _latticeToGeo(cx - 1, cy + 1);
    final v3 = _latticeToGeo(cx - 1, cy - 1);
    final v4 = _latticeToGeo(cx, cy - 2);
    final v5 = _latticeToGeo(cx + 1, cy - 1);
    return [v0, v1, v2, v3, v4, v5, v0];
  }

  /// 더 큰 줌 단계(res 9/8 테스트용) 스케일 factor를 적용한 육각 고리.
  static List<GeoPoint> scaledCellRingCcw(HexCell cell, int scale) {
    final cx = (2 * cell.q + cell.r) * scale;
    final cy = (3 * cell.r) * scale;
    final v0 = _latticeToGeo(cx + scale, cy + scale);
    final v1 = _latticeToGeo(cx, cy + 2 * scale);
    final v2 = _latticeToGeo(cx - scale, cy + scale);
    final v3 = _latticeToGeo(cx - scale, cy - scale);
    final v4 = _latticeToGeo(cx, cy - 2 * scale);
    final v5 = _latticeToGeo(cx + scale, cy - scale);
    return [v0, v1, v2, v3, v4, v5, v0];
  }

  /// 기본 시연용 해금 칸 (서울숲 산책 뭉치).
  static Set<HexCell> generateDefaultCells() {
    final result = <HexCell>{};
    for (int q = -2; q <= 2; q++) {
      for (int r = -2; r <= 2; r++) {
        if ((q + r).abs() <= 2) {
          result.add(HexCell(q, r));
        }
      }
    }
    return result;
  }

  /// PoC #1 검증용: res 10 해금 칸 정확히 1,000개 생성 (서울숲~성수~한강 일대).
  static Set<HexCell> generate1000Cells() {
    final result = <HexCell>{};
    // 반지름 18 육각 덩어리(991칸 이상)를 BFS 순서로 정확히 1,000개 채운다.
    const radius = 19;
    for (int r = -radius; r <= radius; r++) {
      for (int q = -radius; q <= radius; q++) {
        final s = -q - r;
        if (q.abs() <= radius && r.abs() <= radius && s.abs() <= radius) {
          // 중간에 의도적 빈틈(도넛) 몇 개를 남겨 실제 보행 패턴을 모사한다.
          final isIntentionalHole =
              (q >= 3 && q <= 5 && r >= -2 && r <= 0) ||
              (q >= -6 && q <= -4 && r >= 2 && r <= 4);
          if (!isIntentionalHole) {
            result.add(HexCell(q, r));
            if (result.length == 1000) return result;
          }
        }
      }
    }
    return result;
  }

  /// PoC #2, #10 검증용: 안 가본 빈틈 안에 다시 해금된 섬이 있는 2중 도넛 모양.
  static Set<HexCell> generateDonutWithIsland() {
    final result = <HexCell>{};
    // 바깥 도넛 고리 (거리 3..4)
    for (int q = -4; q <= 4; q++) {
      for (int r = -4; r <= 4; r++) {
        final dist = [q.abs(), r.abs(), (-q - r).abs()].reduce(math.max);
        if (dist == 3 || dist == 4) {
          result.add(HexCell(q, r));
        }
      }
    }
    // 빈틈(거리 1..2는 미방문) 정중앙에 다시 해금된 섬 1개 + 인접 1개
    result.add(const HexCell(0, 0));
    result.add(const HexCell(1, 0));
    return result;
  }

  /// 차량으로 지나친 칸 샘플 (해금 칸과 일부 인접).
  static Set<HexCell> generatePassedCells() {
    return {
      const HexCell(-4, 0),
      const HexCell(-5, 0),
      const HexCell(-6, 1),
      const HexCell(-7, 1),
      const HexCell(-8, 2),
      const HexCell(4, -2),
      const HexCell(5, -2),
      const HexCell(6, -3),
    };
  }
}

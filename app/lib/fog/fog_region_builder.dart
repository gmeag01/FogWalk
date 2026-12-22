import 'dart:math' as math;

import 'package:flutter/painting.dart';

import '../conquest/conquest_asset_db.dart';
import '../conquest/conquest_models.dart';
import '../conquest/wkb_geometry.dart' as wkb;
import '../theme/app_tokens.dart';
import 'fog_merger.dart';
import 'fog_models.dart';
import 'fog_overlay_differ.dart';

final class _NormalizedRegionPolygon {
  const _NormalizedRegionPolygon({
    required this.bounds,
    required this.exteriorCw,
    required this.holesCcw,
  });

  final FogBounds bounds;
  final List<FogGeoPoint> exteriorCw;
  final List<List<FogGeoPoint>> holesCcw;
}

final class _CachedRegionGeometry {
  const _CachedRegionGeometry({required this.code, required this.polygons});

  final String code;
  final List<_NormalizedRegionPolygon> polygons;
}

/// 시·군·구 / 시·도 WKB 경계를 정규화·단순화한 뒤 메모리에서 재사용하는 캐시.
final class FogRegionGeometryCache {
  ConquestAssetDb? _cachedDb;
  final Map<RegionLevel, List<_CachedRegionGeometry>> _byLevel =
      <RegionLevel, List<_CachedRegionGeometry>>{};

  List<_CachedRegionGeometry> _resolve({
    required ConquestAssetDb assetDb,
    required RegionLevel level,
    required bool simplify,
  }) {
    if (!identical(_cachedDb, assetDb)) {
      _byLevel.clear();
      _cachedDb = assetDb;
    }
    if (!simplify) {
      return FogRegionBuilder._loadRegionGeometries(
        assetDb: assetDb,
        level: level,
        simplify: false,
      );
    }
    return _byLevel.putIfAbsent(
      level,
      () => FogRegionBuilder._loadRegionGeometries(
        assetDb: assetDb,
        level: level,
        simplify: true,
      ),
    );
  }

  /// 테스트 또는 메모리 확인용 캐시 초기화.
  void clear() {
    _byLevel.clear();
    _cachedDb = null;
  }
}

/// 설계 5-5: 시·군·구(Z9.5~11.9) 및 시·도(Z<9.5) 광역 화면용 지역 밝기 안개 폴리곤을 생성한다.
///
/// 각 지역의 정복률에 따라 7단계 불투명도(`0.93 -> 0.15`)를 적용하며,
/// 화면 밖 서브 폴리곤은 제외하고 초소형 부속 섬과 꼭짓점을 단순화해 렌더링 부하를 줄인다.
abstract final class FogRegionBuilder {
  static const double _sigunguEpsilonDeg = 0.0006;
  static const double _sidoEpsilonDeg = 0.0012;
  static const double _sigunguMinIslandSpanDeg = 0.002;
  static const double _sidoMinIslandSpanDeg = 0.006;

  static const double _defaultZeroOpacity = AppFogTokens.opacityZero;

  static List<FogPolygonSpec> build({
    required ConquestAssetDb assetDb,
    ConquestSummary? summary,
    required RegionLevel level,
    FogBounds? viewportBounds,
    FogRenderConfig config = const FogRenderConfig(),
    FogRegionGeometryCache? cache,
    Map<String, double>? opacityOverrides,
    bool simplify = true,
    List<FogGeoPoint>? backgroundOuterRectCw,
  }) {
    final Map<String, double> opacityMap =
        opacityOverrides ??
        summary?.fogOpacityMapFor(level) ??
        const <String, double>{};
    final List<_CachedRegionGeometry> regions = cache != null
        ? cache._resolve(assetDb: assetDb, level: level, simplify: simplify)
        : _loadRegionGeometries(
            assetDb: assetDb,
            level: level,
            simplify: simplify,
          );

    if (backgroundOuterRectCw == null) {
      final List<FogPolygonSpec> specs = <FogPolygonSpec>[];
      for (final _CachedRegionGeometry region in regions) {
        final double rawOpacity =
            opacityMap[region.code] ?? _defaultZeroOpacity;
        final double opacity = config.effectiveRegionalOpacity(
          rawOpacity,
          level,
        );
        for (int i = 0; i < region.polygons.length; i++) {
          final _NormalizedRegionPolygon poly = region.polygons[i];
          if (viewportBounds != null &&
              !poly.bounds.intersects(viewportBounds)) {
            continue;
          }
          specs.add(
            FogPolygonSpec(
              id: 'fog_region_${level.dbValue}_${region.code}_$i',
              coords: poly.exteriorCw,
              holes: poly.holesCcw,
              color: config.regionalFogBaseColor.withValues(alpha: opacity),
              outlineColor: config.regionOutlineColor,
              outlineWidth: config.regionOutlineWidth,
              zIndex: config.fogGlobalZIndex,
            ),
          );
        }
      }
      return specs;
    }

    // 안 B: 한반도 전체를 0.93 어두운 안개로 덮고 방문한 지역만 구멍으로 뚫어 밝기를 입힌다.
    final List<
      ({
        String code,
        int index,
        double opacity,
        double bboxArea,
        _NormalizedRegionPolygon poly,
      })
    >
    visited =
        <
          ({
            String code,
            int index,
            double opacity,
            double bboxArea,
            _NormalizedRegionPolygon poly,
          })
        >[];
    final List<({String code, int index, _NormalizedRegionPolygon poly})>
    unvisited = <({String code, int index, _NormalizedRegionPolygon poly})>[];

    for (final _CachedRegionGeometry region in regions) {
      final double opacity = opacityMap[region.code] ?? _defaultZeroOpacity;
      final bool isVisited = opacity < _defaultZeroOpacity - 1e-6;
      for (int i = 0; i < region.polygons.length; i++) {
        final _NormalizedRegionPolygon poly = region.polygons[i];
        if (viewportBounds != null && !poly.bounds.intersects(viewportBounds)) {
          continue;
        }
        if (isVisited) {
          final double area =
              (poly.bounds.north - poly.bounds.south) *
              (poly.bounds.east - poly.bounds.west);
          visited.add((
            code: region.code,
            index: i,
            opacity: opacity,
            bboxArea: area,
            poly: poly,
          ));
        } else {
          unvisited.add((code: region.code, index: i, poly: poly));
        }
      }
    }

    // 큰 외곽 지역(예: 경기도)이 월경지/둘러싸인 지역(예: 서울)보다 먼저 처리되도록 내림차순 정렬한다.
    visited.sort((a, b) => b.bboxArea.compareTo(a.bboxArea));

    final List<List<FogGeoPoint>> mainHoles = <List<FogGeoPoint>>[];
    final List<
      ({
        String code,
        int index,
        _NormalizedRegionPolygon poly,
        FogGeoPoint samplePoint,
      })
    >
    punchedOuters =
        <
          ({
            String code,
            int index,
            _NormalizedRegionPolygon poly,
            FogGeoPoint samplePoint,
          })
        >[];
    final List<FogPolygonSpec> voidSpecs = <FogPolygonSpec>[];

    for (final item in visited) {
      final FogGeoPoint samplePoint = _sampleInteriorPoint(
        item.poly.exteriorCw,
        item.poly.bounds,
      );
      bool nestedInPunchedOuter = false;
      for (final outer in punchedOuters) {
        if (outer.poly.bounds.contains(samplePoint.lat, samplePoint.lng) &&
            _ringContainsPoint(outer.poly.exteriorCw, samplePoint)) {
          nestedInPunchedOuter = true;
          break;
        }
      }
      if (nestedInPunchedOuter) {
        continue;
      }

      mainHoles.add(item.poly.exteriorCw.reversed.toList(growable: false));
      punchedOuters.add((
        code: item.code,
        index: item.index,
        poly: item.poly,
        samplePoint: samplePoint,
      ));

      // 외곽 방문 지역의 내부 구멍(예: 경기도 안 서울)이 미방문이면 다시 0.93 안개로 메운다.
      for (int h = 0; h < item.poly.holesCcw.length; h++) {
        final List<FogGeoPoint> holeCcw = item.poly.holesCcw[h];
        final FogBounds holeBounds = _computeBounds(holeCcw);
        final FogGeoPoint holeSample = _sampleInteriorPoint(
          holeCcw,
          holeBounds,
        );
        final bool coveredByVisited = visited.any(
          (v) =>
              !identical(v.poly, item.poly) &&
              v.poly.bounds.contains(holeSample.lat, holeSample.lng) &&
              _ringContainsPoint(v.poly.exteriorCw, holeSample),
        );
        if (!coveredByVisited) {
          voidSpecs.add(
            FogPolygonSpec(
              id: 'fog_region_void_${level.dbValue}_${item.code}_${item.index}_$h',
              coords: holeCcw.reversed.toList(growable: false),
              color: config.regionalFogBaseColor.withValues(
                alpha: config.effectiveRegionalOpacity(
                  _defaultZeroOpacity,
                  level,
                ),
              ),
              outlineWidth: 0,
              zIndex: config.fogGlobalZIndex,
            ),
          );
        }
      }
    }

    final double effectiveZeroOpacity = config.effectiveRegionalOpacity(
      _defaultZeroOpacity,
      level,
    );
    final List<FogPolygonSpec> specs = <FogPolygonSpec>[
      FogPolygonSpec(
        id: 'fog_main',
        coords: backgroundOuterRectCw,
        holes: mainHoles,
        color: config.regionalFogBaseColor.withValues(
          alpha: effectiveZeroOpacity,
        ),
        outlineWidth: 0,
        zIndex: config.fogGlobalZIndex,
      ),
      ...voidSpecs,
      for (final item in visited)
        FogPolygonSpec(
          id: 'fog_region_${level.dbValue}_${item.code}_${item.index}',
          coords: item.poly.exteriorCw,
          holes: item.poly.holesCcw,
          color: config.regionalFogBaseColor.withValues(
            alpha: config.effectiveRegionalOpacity(item.opacity, level),
          ),
          outlineColor: config.regionOutlineColor,
          outlineWidth: config.regionOutlineWidth,
          zIndex: config.fogGlobalZIndex + 1,
        ),
      for (final item in unvisited)
        FogPolygonSpec(
          id: 'fog_region_outline_${level.dbValue}_${item.code}_${item.index}',
          coords: item.poly.exteriorCw,
          holes: const <List<FogGeoPoint>>[],
          color: const Color(0x00000000),
          outlineColor: config.regionOutlineColor,
          outlineWidth: config.regionOutlineWidth,
          zIndex: config.fogGlobalZIndex + 1,
        ),
    ];

    return specs;
  }

  static FogBounds _computeBounds(List<FogGeoPoint> ring) {
    double south = double.infinity;
    double north = double.negativeInfinity;
    double west = double.infinity;
    double east = double.negativeInfinity;
    for (final FogGeoPoint p in ring) {
      if (p.lat < south) south = p.lat;
      if (p.lat > north) north = p.lat;
      if (p.lng < west) west = p.lng;
      if (p.lng > east) east = p.lng;
    }
    return FogBounds(south: south, west: west, north: north, east: east);
  }

  static FogGeoPoint _sampleInteriorPoint(
    List<FogGeoPoint> ring,
    FogBounds bounds,
  ) {
    final double midLat = (bounds.south + bounds.north) / 2.0;
    final FogGeoPoint center = FogGeoPoint(
      midLat,
      (bounds.west + bounds.east) / 2.0,
    );
    if (_ringContainsPoint(ring, center)) {
      return center;
    }

    // 오목한 폴리곤에서는 중앙 수평 스캔라인 교차점의 첫 내부 구간 중점을 사용한다.
    final List<double> xs = <double>[];
    final int n = ring.length;
    for (int i = 0, j = n - 1; i < n; j = i++) {
      final double y1 = ring[i].lat;
      final double y2 = ring[j].lat;
      if ((y1 > midLat) != (y2 > midLat)) {
        final double x1 = ring[i].lng;
        final double x2 = ring[j].lng;
        xs.add(x1 + (midLat - y1) * (x2 - x1) / (y2 - y1));
      }
    }
    if (xs.length >= 2) {
      xs.sort();
      return FogGeoPoint(midLat, (xs[0] + xs[1]) / 2.0);
    }
    return ring.first;
  }

  static bool _ringContainsPoint(List<FogGeoPoint> ring, FogGeoPoint point) {
    final int n = ring.length;
    if (n < 3) return false;
    bool inside = false;
    final double py = point.lat;
    final double px = point.lng;
    for (int i = 0, j = n - 1; i < n; j = i++) {
      final double yi = ring[i].lat;
      final double xi = ring[i].lng;
      final double yj = ring[j].lat;
      final double xj = ring[j].lng;
      final bool intersects =
          ((yi > py) != (yj > py)) &&
          (px < (xj - xi) * (py - yi) / (yj - yi) + xi);
      if (intersects) {
        inside = !inside;
      }
    }
    return inside;
  }

  static List<_CachedRegionGeometry> _loadRegionGeometries({
    required ConquestAssetDb assetDb,
    required RegionLevel level,
    required bool simplify,
  }) {
    final double epsilonDeg = level == RegionLevel.sido
        ? _sidoEpsilonDeg
        : _sigunguEpsilonDeg;
    final double minSpanDeg = level == RegionLevel.sido
        ? _sidoMinIslandSpanDeg
        : _sigunguMinIslandSpanDeg;
    final List<RegionInfo> regions = assetDb.getRegions(level);
    final List<_CachedRegionGeometry> result = <_CachedRegionGeometry>[];

    for (final RegionInfo region in regions) {
      final wkb.WkbBoundary? boundary = assetDb.getRegionBoundary(region.code);
      if (boundary == null || boundary.polygons.isEmpty) {
        continue;
      }

      // 각 지역에서 가장 큰 폴리곤은 반드시 유지해 지역 자체가 사라지지 않도록 한다.
      int largestIdx = 0;
      double largestSpan = -1.0;
      final List<double> spans = List<double>.filled(
        boundary.polygons.length,
        0.0,
      );
      for (int i = 0; i < boundary.polygons.length; i++) {
        final wkb.LinearRing ext = boundary.polygons[i].exterior;
        final double span = math.max(
          ext.maxLat - ext.minLat,
          ext.maxLng - ext.minLng,
        );
        spans[i] = span;
        if (span > largestSpan) {
          largestSpan = span;
          largestIdx = i;
        }
      }

      final List<_NormalizedRegionPolygon> normalizedPolys =
          <_NormalizedRegionPolygon>[];
      for (int i = 0; i < boundary.polygons.length; i++) {
        if (simplify && i != largestIdx && spans[i] < minSpanDeg) {
          continue;
        }
        final wkb.GeoPolygon poly = boundary.polygons[i];
        final double polyEpsilon = math.min(epsilonDeg, spans[i] * 0.04);
        final List<FogGeoPoint>? exterior = _normalizeClosedRing(
          poly.exterior.points,
          clockwise: true,
          epsilonDeg: simplify ? polyEpsilon : null,
        );
        if (exterior == null) {
          continue;
        }

        final List<List<FogGeoPoint>> holes = <List<FogGeoPoint>>[];
        for (final wkb.LinearRing hole in poly.holes) {
          final double holeSpan = math.max(
            hole.maxLat - hole.minLat,
            hole.maxLng - hole.minLng,
          );
          if (simplify && holeSpan < minSpanDeg) {
            continue;
          }
          final double holeEpsilon = math.min(epsilonDeg, holeSpan * 0.04);
          final List<FogGeoPoint>? normalizedHole = _normalizeClosedRing(
            hole.points,
            clockwise: false,
            epsilonDeg: simplify ? holeEpsilon : null,
          );
          if (normalizedHole != null) {
            holes.add(normalizedHole);
          }
        }

        normalizedPolys.add(
          _NormalizedRegionPolygon(
            bounds: FogBounds(
              south: poly.exterior.minLat,
              west: poly.exterior.minLng,
              north: poly.exterior.maxLat,
              east: poly.exterior.maxLng,
            ),
            exteriorCw: List<FogGeoPoint>.unmodifiable(exterior),
            holesCcw: List<List<FogGeoPoint>>.unmodifiable(
              holes.map(List<FogGeoPoint>.unmodifiable),
            ),
          ),
        );
      }

      if (normalizedPolys.isNotEmpty) {
        result.add(
          _CachedRegionGeometry(
            code: region.code,
            polygons: List<_NormalizedRegionPolygon>.unmodifiable(
              normalizedPolys,
            ),
          ),
        );
      }
    }

    return List<_CachedRegionGeometry>.unmodifiable(result);
  }

  static List<FogGeoPoint>? _normalizeClosedRing(
    List<wkb.GeoPoint> rawPoints, {
    required bool clockwise,
    double? epsilonDeg,
  }) {
    if (rawPoints.length < 3) {
      return null;
    }

    final List<FogGeoPoint> points = rawPoints
        .map((pt) => FogGeoPoint(pt.lat, pt.lng))
        .toList();
    if (points.first != points.last) {
      points.add(points.first);
    }
    if (points.length < 4) {
      return null;
    }

    List<FogGeoPoint> working = points;
    if (epsilonDeg != null && epsilonDeg > 0 && points.length > 5) {
      final List<FogGeoPoint> simplified = _simplifyClosedRing(
        points,
        epsilonDeg,
      );
      if (simplified.length >= 4 && FogMerger.signedArea(simplified) != 0.0) {
        working = simplified;
      }
    }

    final double area = FogMerger.signedArea(working);
    if (area == 0.0) {
      return null;
    }

    // 신발끈 공식 부호: 양수=CCW, 음수=CW
    final bool isCurrentlyCw = area < 0;
    if (isCurrentlyCw != clockwise) {
      return working.reversed.toList(growable: false);
    }
    return working;
  }

  /// 닫힌 고리(first == last)를 가장 먼 꼭짓점 기준으로 두 열린 체인으로 나눠 Douglas-Peucker 단순화한다.
  static List<FogGeoPoint> _simplifyClosedRing(
    List<FogGeoPoint> closedPoints,
    double epsilon,
  ) {
    final int uniqueCount = closedPoints.length - 1;
    if (uniqueCount <= 4) {
      return closedPoints;
    }

    final FogGeoPoint anchor = closedPoints[0];
    int splitIdx = 1;
    double maxDistSq = -1.0;
    for (int i = 1; i < uniqueCount; i++) {
      final double dLat = closedPoints[i].lat - anchor.lat;
      final double dLng = closedPoints[i].lng - anchor.lng;
      final double distSq = dLat * dLat + dLng * dLng;
      if (distSq > maxDistSq) {
        maxDistSq = distSq;
        splitIdx = i;
      }
    }

    final List<FogGeoPoint> chainA = closedPoints.sublist(0, splitIdx + 1);
    final List<FogGeoPoint> chainB = <FogGeoPoint>[
      ...closedPoints.sublist(splitIdx, uniqueCount),
      anchor,
    ];

    final List<FogGeoPoint> simpA = _douglasPeuckerIterative(chainA, epsilon);
    final List<FogGeoPoint> simpB = _douglasPeuckerIterative(chainB, epsilon);

    final List<FogGeoPoint> combined = <FogGeoPoint>[
      ...simpA,
      ...simpB.sublist(1),
    ];
    if (combined.first != combined.last) {
      combined.add(combined.first);
    }
    return combined;
  }

  /// 스택 오버플로를 피하기 위한 반복형(스택 기반) Douglas-Peucker 단순화.
  static List<FogGeoPoint> _douglasPeuckerIterative(
    List<FogGeoPoint> points,
    double epsilon,
  ) {
    final int count = points.length;
    if (count <= 2) {
      return points;
    }

    final double epsilonSq = epsilon * epsilon;
    final List<bool> keep = List<bool>.filled(count, false);
    keep[0] = true;
    keep[count - 1] = true;

    final List<(int, int)> stack = <(int, int)>[(0, count - 1)];
    while (stack.isNotEmpty) {
      final (int start, int end) = stack.removeLast();
      if (end - start <= 1) {
        continue;
      }

      double maxDistSq = -1.0;
      int maxIdx = start;
      final FogGeoPoint a = points[start];
      final FogGeoPoint b = points[end];
      for (int i = start + 1; i < end; i++) {
        final double distSq = _pointToSegmentDistSq(points[i], a, b);
        if (distSq > maxDistSq) {
          maxDistSq = distSq;
          maxIdx = i;
        }
      }

      if (maxDistSq > epsilonSq && maxIdx != start) {
        keep[maxIdx] = true;
        stack.add((start, maxIdx));
        stack.add((maxIdx, end));
      }
    }

    final List<FogGeoPoint> result = <FogGeoPoint>[];
    for (int i = 0; i < count; i++) {
      if (keep[i]) {
        result.add(points[i]);
      }
    }
    return result;
  }

  static double _pointToSegmentDistSq(
    FogGeoPoint p,
    FogGeoPoint a,
    FogGeoPoint b,
  ) {
    final double dx = b.lng - a.lng;
    final double dy = b.lat - a.lat;
    final double lenSq = dx * dx + dy * dy;
    if (lenSq == 0.0) {
      final double px = p.lng - a.lng;
      final double py = p.lat - a.lat;
      return px * px + py * py;
    }
    final double t = (((p.lng - a.lng) * dx) + ((p.lat - a.lat) * dy)) / lenSq;
    final double clampedT = t < 0.0 ? 0.0 : (t > 1.0 ? 1.0 : t);
    final double projLng = a.lng + clampedT * dx;
    final double projLat = a.lat + clampedT * dy;
    final double diffLng = p.lng - projLng;
    final double diffLat = p.lat - projLat;
    return diffLng * diffLng + diffLat * diffLat;
  }
}

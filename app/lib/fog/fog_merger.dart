import 'dart:math' as math;

import 'fog_models.dart';

/// 병합 결과를 채움 폴리곤(`NPolygonOverlay`)으로 그리기 위한 CW 외곽 + CCW 구멍 모델.
final class FogFilledPolygon {
  const FogFilledPolygon({required this.coordsCw, required this.holesCcw});

  final List<FogGeoPoint> coordsCw;
  final List<List<FogGeoPoint>> holesCcw;
}

/// Flutter `compute()` 백그라운드 Isolate 진입점.
FogMergeResult mergeFogRingsIsolate(FogMergeRequest request) {
  return FogMerger.mergeCellRings(
    request.rings,
    viewportBounds: request.viewportBounds,
  );
}

final class _EdgeKey {
  const _EdgeKey(this.fromLat, this.fromLng, this.toLat, this.toLng);

  final int fromLat;
  final int fromLng;
  final int toLat;
  final int toLng;

  _EdgeKey get reversed => _EdgeKey(toLat, toLng, fromLat, fromLng);

  @override
  bool operator ==(Object other) =>
      other is _EdgeKey &&
      fromLat == other.fromLat &&
      fromLng == other.fromLng &&
      toLat == other.toLat &&
      toLng == other.toLng;

  @override
  int get hashCode => Object.hash(fromLat, fromLng, toLat, toLng);
}

final class _DirectedEdge {
  const _DirectedEdge(this.from, this.to, this.key);

  final FogGeoPoint from;
  final FogGeoPoint to;
  final _EdgeKey key;
}

final class _PointKey {
  const _PointKey(this.lat, this.lng);

  final int lat;
  final int lng;

  @override
  bool operator ==(Object other) =>
      other is _PointKey && lat == other.lat && lng == other.lng;

  @override
  int get hashCode => Object.hash(lat, lng);
}

/// 공유 변 상쇄 기반 역안개 병합 엔진 (순수 Dart, Isolate 실행 가능).
abstract final class FogMerger {
  /// 닫힌 CCW 고리 목록을 공유 변 상쇄로 병합한다.
  ///
  /// [viewportBounds]가 주어지면 화면 밖 칸을 먼저 제외해 저사양 기기 성능을 유지한다.
  static FogMergeResult mergeCellRings(
    Iterable<List<FogGeoPoint>> cellRings, {
    FogBounds? viewportBounds,
  }) {
    final Stopwatch sw = Stopwatch()..start();

    final Map<_EdgeKey, _DirectedEdge> edgeMap = <_EdgeKey, _DirectedEdge>{};
    int mergedCount = 0;

    for (final List<FogGeoPoint> ring in cellRings) {
      if (ring.length < 4) continue;
      if (viewportBounds != null &&
          !_ringIntersectsBounds(ring, viewportBounds)) {
        continue;
      }
      mergedCount++;

      for (int i = 0; i < ring.length - 1; i++) {
        final FogGeoPoint a = ring[i];
        final FogGeoPoint b = ring[i + 1];
        if (a.latMicro == b.latMicro && a.lngMicro == b.lngMicro) continue;

        final _EdgeKey key = _EdgeKey(
          a.latMicro,
          a.lngMicro,
          b.latMicro,
          b.lngMicro,
        );
        final _EdgeKey rev = key.reversed;
        if (edgeMap.containsKey(rev)) {
          // 인접 칸이 공유하는 반대 방향 변을 상쇄한다.
          edgeMap.remove(rev);
        } else {
          edgeMap[key] = _DirectedEdge(a, b, key);
        }
      }
    }

    if (edgeMap.isEmpty) {
      sw.stop();
      return FogMergeResult(
        outerHoles: const <List<FogGeoPoint>>[],
        voidPolygons: const <FogVoidPolygon>[],
        mergedCellCount: mergedCount,
        elapsedMicros: sw.elapsedMicroseconds,
      );
    }

    final List<List<FogGeoPoint>> rings = _traceClosedRings(edgeMap);

    // 신발끈 공식 부호로 외곽 해금 구멍(CCW, +면적) vs 미방문 빈틈(CW, -면적)을 분리한다.
    final List<List<FogGeoPoint>> ccwHoles = <List<FogGeoPoint>>[];
    final List<List<FogGeoPoint>> cwVoids = <List<FogGeoPoint>>[];
    for (final List<FogGeoPoint> ring in rings) {
      final double area = signedArea(ring);
      if (area > 0) {
        ccwHoles.add(ring);
      } else if (area < 0) {
        cwVoids.add(ring);
      }
    }

    // 빈틈(CW) 안에 들어 있는 해금 섬(CCW)을 찾아 해당 빈틈의 구멍으로 귀속한다.
    final List<List<FogGeoPoint>> outerHoles = <List<FogGeoPoint>>[];
    final List<List<List<FogGeoPoint>>> voidIslands =
        List<List<List<FogGeoPoint>>>.generate(
          cwVoids.length,
          (_) => <List<FogGeoPoint>>[],
        );

    for (final List<FogGeoPoint> hole in ccwHoles) {
      final FogGeoPoint sample = hole.first;
      int parentVoidIndex = -1;
      double smallestAbsArea = double.infinity;

      for (int i = 0; i < cwVoids.length; i++) {
        final List<FogGeoPoint> voidRing = cwVoids[i];
        if (pointInRing(sample, voidRing)) {
          final double voidAbsArea = signedArea(voidRing).abs();
          if (voidAbsArea < smallestAbsArea) {
            smallestAbsArea = voidAbsArea;
            parentVoidIndex = i;
          }
        }
      }

      if (parentVoidIndex >= 0) {
        voidIslands[parentVoidIndex].add(hole);
      } else {
        outerHoles.add(hole);
      }
    }

    final List<FogVoidPolygon> voidPolygons = <FogVoidPolygon>[
      for (int i = 0; i < cwVoids.length; i++)
        FogVoidPolygon(coords: cwVoids[i], islandHoles: voidIslands[i]),
    ];

    sw.stop();
    return FogMergeResult(
      outerHoles: outerHoles,
      voidPolygons: voidPolygons,
      mergedCellCount: mergedCount,
      elapsedMicros: sw.elapsedMicroseconds,
    );
  }

  static List<List<FogGeoPoint>> _traceClosedRings(
    Map<_EdgeKey, _DirectedEdge> edgeMap,
  ) {
    final Map<_PointKey, List<_DirectedEdge>> outgoing =
        <_PointKey, List<_DirectedEdge>>{};
    for (final _DirectedEdge edge in edgeMap.values) {
      final _PointKey start = _PointKey(edge.key.fromLat, edge.key.fromLng);
      (outgoing[start] ??= <_DirectedEdge>[]).add(edge);
    }

    final List<List<FogGeoPoint>> rings = <List<FogGeoPoint>>[];
    while (outgoing.isNotEmpty) {
      final _PointKey firstStart = outgoing.keys.first;
      final List<_DirectedEdge> candidates = outgoing[firstStart]!;
      final _DirectedEdge startEdge = candidates.removeLast();
      if (candidates.isEmpty) outgoing.remove(firstStart);

      final List<FogGeoPoint> ring = <FogGeoPoint>[
        startEdge.from,
        startEdge.to,
      ];
      FogGeoPoint prev = startEdge.from;
      FogGeoPoint current = startEdge.to;
      final _PointKey startKey = _PointKey(
        startEdge.key.fromLat,
        startEdge.key.fromLng,
      );

      // 안전 상한으로 비정상 입력의 무한 루프를 방지한다.
      int guard = edgeMap.length + 2;
      while (guard-- > 0) {
        final _PointKey currKey = _PointKey(current.latMicro, current.lngMicro);
        if (currKey == startKey) break;

        final List<_DirectedEdge>? nextList = outgoing[currKey];
        if (nextList == null || nextList.isEmpty) break;

        final _DirectedEdge nextEdge = nextList.length == 1
            ? nextList.removeLast()
            : _pickRightMostTurn(prev, current, nextList);
        if (nextList.isEmpty) outgoing.remove(currKey);

        ring.add(nextEdge.to);
        prev = current;
        current = nextEdge.to;
      }

      if (ring.length >= 4) {
        if (ring.first != ring.last) {
          ring.add(ring.first);
        }
        rings.add(ring);
      }
    }
    return rings;
  }

  /// 꼭짓점 1개만 맞닿은 갈림길에서 자기교차를 막기 위해 최소 회전각(우회전) 변을 고른다.
  static _DirectedEdge _pickRightMostTurn(
    FogGeoPoint prev,
    FogGeoPoint curr,
    List<_DirectedEdge> candidates,
  ) {
    final double inAngle = math.atan2(curr.lat - prev.lat, curr.lng - prev.lng);
    int bestIdx = 0;
    double bestTurn = double.infinity;

    for (int i = 0; i < candidates.length; i++) {
      final FogGeoPoint next = candidates[i].to;
      final double outAngle = math.atan2(
        next.lat - curr.lat,
        next.lng - curr.lng,
      );
      double turn = outAngle - inAngle;
      while (turn <= -math.pi) {
        turn += 2 * math.pi;
      }
      while (turn > math.pi) {
        turn -= 2 * math.pi;
      }
      if (turn < bestTurn) {
        bestTurn = turn;
        bestIdx = i;
      }
    }

    return candidates.removeAt(bestIdx);
  }

  static bool _ringIntersectsBounds(List<FogGeoPoint> ring, FogBounds bounds) {
    double minLat = double.infinity;
    double maxLat = double.negativeInfinity;
    double minLng = double.infinity;
    double maxLng = double.negativeInfinity;

    for (final FogGeoPoint p in ring) {
      if (p.lat < minLat) minLat = p.lat;
      if (p.lat > maxLat) maxLat = p.lat;
      if (p.lng < minLng) minLng = p.lng;
      if (p.lng > maxLng) maxLng = p.lng;
    }

    return !(maxLat < bounds.south ||
        minLat > bounds.north ||
        maxLng < bounds.west ||
        minLng > bounds.east);
  }

  /// 신발끈 공식(Shoelace) 부호 있는 면적. 양수면 CCW(반시계), 음수면 CW(시계).
  static double signedArea(List<FogGeoPoint> ring) {
    double sum = 0.0;
    for (int i = 0; i < ring.length - 1; i++) {
      final FogGeoPoint a = ring[i];
      final FogGeoPoint b = ring[i + 1];
      sum += (a.lng * b.lat) - (b.lng * a.lat);
    }
    return sum * 0.5;
  }

  /// Ray-casting 알고리즘으로 점이 닫힌 다각형 내부에 있는지 판정한다.
  static bool pointInRing(FogGeoPoint point, List<FogGeoPoint> ring) {
    bool inside = false;
    for (int i = 0, j = ring.length - 1; i < ring.length; j = i++) {
      final double xi = ring[i].lng;
      final double yi = ring[i].lat;
      final double xj = ring[j].lng;
      final double yj = ring[j].lat;

      final bool intersect =
          ((yi > point.lat) != (yj > point.lat)) &&
          (point.lng < (xj - xi) * (point.lat - yi) / ((yj - yi) + 1e-18) + xi);
      if (intersect) inside = !inside;
    }
    return inside;
  }

  /// 병합된 외곽 구멍(CCW)·빈틈(CW)·섬(CCW)을 채움 폴리곤 목록(CW 외곽 + CCW 구멍)으로 변환한다.
  static List<FogFilledPolygon> toFilledPolygons(FogMergeResult result) {
    if (result.outerHoles.isEmpty) {
      return const <FogFilledPolygon>[];
    }

    final List<List<List<FogGeoPoint>>> holesPerOuter =
        List<List<List<FogGeoPoint>>>.generate(
          result.outerHoles.length,
          (_) => <List<FogGeoPoint>>[],
        );
    final List<FogFilledPolygon> islandPolygons = <FogFilledPolygon>[];

    for (final FogVoidPolygon voidPoly in result.voidPolygons) {
      final FogGeoPoint sample = voidPoly.coords.first;
      int ownerIndex = -1;
      for (int i = 0; i < result.outerHoles.length; i++) {
        if (pointInRing(sample, result.outerHoles[i])) {
          ownerIndex = i;
          break;
        }
      }
      if (ownerIndex >= 0) {
        holesPerOuter[ownerIndex].add(
          voidPoly.coords.reversed.toList(growable: false),
        );
      }
      for (final List<FogGeoPoint> island in voidPoly.islandHoles) {
        islandPolygons.add(
          FogFilledPolygon(
            coordsCw: island.reversed.toList(growable: false),
            holesCcw: const <List<FogGeoPoint>>[],
          ),
        );
      }
    }

    return <FogFilledPolygon>[
      for (int i = 0; i < result.outerHoles.length; i++)
        FogFilledPolygon(
          coordsCw: result.outerHoles[i].reversed.toList(growable: false),
          holesCcw: holesPerOuter[i],
        ),
      ...islandPolygons,
    ];
  }
}

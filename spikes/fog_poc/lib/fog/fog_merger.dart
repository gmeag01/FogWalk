import 'dart:math' as math;

import 'hex_grid.dart';

/// 도넛 속 미방문 빈틈 폴리곤과 그 안에 포함된 해금 섬 구멍 목록.
class VoidPolygon {
  /// 시계 방향(CW) 닫힌 고리.
  final List<GeoPoint> coords;

  /// 빈틈 내부의 해금 섬 구멍 목록 (반시계 방향 CCW, 닫힌 고리).
  final List<List<GeoPoint>> islandHoles;

  const VoidPolygon({required this.coords, required this.islandHoles});
}

/// 역안개 병합 결과.
class FogMergeResult {
  /// 메인 한반도 검은 안개의 구멍 목록 (반시계 방향 CCW, 닫힌 고리).
  final List<List<GeoPoint>> outerHoles;

  /// 해금 영역 내부의 미방문 빈틈 폴리곤 목록 (CW 외곽 + CCW 섬 구멍).
  final List<VoidPolygon> voidPolygons;

  /// 실제 병합에 포함된 칸 수 (화면 BBox 컬링 후).
  final int mergedCellCount;

  /// 병합 알고리즘 소요 시간 (마이크로초).
  final int elapsedMicros;

  const FogMergeResult({
    required this.outerHoles,
    required this.voidPolygons,
    required this.mergedCellCount,
    required this.elapsedMicros,
  });

  double get elapsedMillis => elapsedMicros / 1000.0;
}

class _EdgeKey {
  final int fromLat;
  final int fromLng;
  final int toLat;
  final int toLng;

  const _EdgeKey(this.fromLat, this.fromLng, this.toLat, this.toLng);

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

class _DirectedEdge {
  final GeoPoint from;
  final GeoPoint to;
  final _EdgeKey key;

  const _DirectedEdge(this.from, this.to, this.key);
}

class _PointKey {
  final int lat;
  final int lng;

  const _PointKey(this.lat, this.lng);

  @override
  bool operator ==(Object other) =>
      other is _PointKey && lat == other.lat && lng == other.lng;

  @override
  int get hashCode => Object.hash(lat, lng);
}

/// 공유 변 상쇄 기반 역안개 병합 엔진.
///
/// 순수 Dart로 작성되어 Flutter `compute()`(백그라운드 Isolate)에서 바로 실행할 수 있다.
class FogMerger {
  const FogMerger._();

  /// 다각형 목록(각 칸은 닫힌 CCW 고리)을 공유 변 상쇄로 병합한다.
  ///
  /// [viewportBounds]가 주어지면 화면 밖 칸을 먼저 제외해 저사양 기기 성능을 유지한다.
  static FogMergeResult mergeCellRings(
    Iterable<List<GeoPoint>> cellRings, {
    GeoBounds? viewportBounds,
  }) {
    final sw = Stopwatch()..start();

    // 1. 화면 범위(1.5배 bbox) 사전 컬링 + 방향성 변 분해 및 공유 변 상쇄
    final edgeMap = <_EdgeKey, _DirectedEdge>{};
    var mergedCount = 0;

    for (final ring in cellRings) {
      if (ring.length < 4) continue;
      if (viewportBounds != null &&
          !_ringIntersectsBounds(ring, viewportBounds)) {
        continue;
      }
      mergedCount++;

      for (var i = 0; i < ring.length - 1; i++) {
        final a = ring[i];
        final b = ring[i + 1];
        if (a.latMicro == b.latMicro && a.lngMicro == b.lngMicro) continue;

        final key = _EdgeKey(a.latMicro, a.lngMicro, b.latMicro, b.lngMicro);
        final rev = key.reversed;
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
        outerHoles: const [],
        voidPolygons: const [],
        mergedCellCount: mergedCount,
        elapsedMicros: sw.elapsedMicroseconds,
      );
    }

    // 2. 남은 경계 변을 시작점 인덱스로 묶어 닫힌 고리(Ring)로 연결
    final outgoing = <_PointKey, List<_DirectedEdge>>{};
    for (final edge in edgeMap.values) {
      final start = _PointKey(edge.key.fromLat, edge.key.fromLng);
      (outgoing[start] ??= <_DirectedEdge>[]).add(edge);
    }

    final rings = <List<GeoPoint>>[];
    while (outgoing.isNotEmpty) {
      final firstStart = outgoing.keys.first;
      final candidates = outgoing[firstStart]!;
      final startEdge = candidates.removeLast();
      if (candidates.isEmpty) outgoing.remove(firstStart);

      final ring = <GeoPoint>[startEdge.from, startEdge.to];
      var prev = startEdge.from;
      var current = startEdge.to;
      final startKey = _PointKey(startEdge.key.fromLat, startEdge.key.fromLng);

      // 안전 상한으로 무한 루프 방지
      var guard = edgeMap.length + 2;
      while (guard-- > 0) {
        final currKey = _PointKey(current.latMicro, current.lngMicro);
        if (currKey == startKey) break;

        final nextList = outgoing[currKey];
        if (nextList == null || nextList.isEmpty) break;

        final nextEdge = nextList.length == 1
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

    // 3. 신발끈 공식 부호로 외곽 해금 구멍(CCW, +면적) vs 미방문 빈틈(CW, -면적) 분리
    final ccwHoles = <List<GeoPoint>>[];
    final cwVoids = <List<GeoPoint>>[];
    for (final ring in rings) {
      final area = signedArea(ring);
      if (area > 0) {
        ccwHoles.add(ring);
      } else if (area < 0) {
        cwVoids.add(ring);
      }
    }

    // 4. 빈틈(CW) 안에 들어 있는 해금 섬(CCW)을 찾아 해당 빈틈의 구멍으로 귀속 (PoC #10)
    final outerHoles = <List<GeoPoint>>[];
    final voidIslands = List.generate(
      cwVoids.length,
      (_) => <List<GeoPoint>>[],
    );

    for (final hole in ccwHoles) {
      final sample = hole.first;
      var parentVoidIndex = -1;
      var smallestAbsArea = double.infinity;

      for (var i = 0; i < cwVoids.length; i++) {
        final voidRing = cwVoids[i];
        if (pointInRing(sample, voidRing)) {
          final voidAbsArea = signedArea(voidRing).abs();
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

    final voidPolygons = <VoidPolygon>[
      for (var i = 0; i < cwVoids.length; i++)
        VoidPolygon(coords: cwVoids[i], islandHoles: voidIslands[i]),
    ];

    sw.stop();
    return FogMergeResult(
      outerHoles: outerHoles,
      voidPolygons: voidPolygons,
      mergedCellCount: mergedCount,
      elapsedMicros: sw.elapsedMicroseconds,
    );
  }

  /// 꼭짓점 1개만 맞닿은 갈림길에서 자기교차를 막기 위해 가장 오른쪽(최소 회전각) 변을 고른다.
  static _DirectedEdge _pickRightMostTurn(
    GeoPoint prev,
    GeoPoint curr,
    List<_DirectedEdge> candidates,
  ) {
    final inAngle = math.atan2(curr.lat - prev.lat, curr.lng - prev.lng);
    var bestIdx = 0;
    var bestTurn = double.infinity;

    for (var i = 0; i < candidates.length; i++) {
      final next = candidates[i].to;
      final outAngle = math.atan2(next.lat - curr.lat, next.lng - curr.lng);
      var turn = outAngle - inAngle;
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

  static bool _ringIntersectsBounds(List<GeoPoint> ring, GeoBounds bounds) {
    var minLat = double.infinity;
    var maxLat = double.negativeInfinity;
    var minLng = double.infinity;
    var maxLng = double.negativeInfinity;

    for (final p in ring) {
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
  static double signedArea(List<GeoPoint> ring) {
    var sum = 0.0;
    for (var i = 0; i < ring.length - 1; i++) {
      final a = ring[i];
      final b = ring[i + 1];
      sum += (a.lng * b.lat) - (b.lng * a.lat);
    }
    return sum * 0.5;
  }

  /// Ray-casting 알고리즘으로 점이 닫힌 다각형 내부에 있는지 판정한다.
  static bool pointInRing(GeoPoint point, List<GeoPoint> ring) {
    var inside = false;
    for (var i = 0, j = ring.length - 1; i < ring.length; j = i++) {
      final xi = ring[i].lng;
      final yi = ring[i].lat;
      final xj = ring[j].lng;
      final yj = ring[j].lat;

      final intersect =
          ((yi > point.lat) != (yj > point.lat)) &&
          (point.lng < (xj - xi) * (point.lat - yi) / ((yj - yi) + 1e-18) + xi);
      if (intersect) inside = !inside;
    }
    return inside;
  }
}

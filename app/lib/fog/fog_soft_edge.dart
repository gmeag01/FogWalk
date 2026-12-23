import 'dart:math' as math;

import 'fog_merger.dart';
import 'fog_models.dart';
import 'fog_overlay_differ.dart';

/// 가장자리가 부드러운 안개.
///
/// 네이버 지도 폴리곤은 단색만 칠할 수 있어서, 옅은 안개를 여러 겹 겹치고
/// 안쪽 겹일수록 구멍을 좁게 뚫어 열린 곳으로 갈수록 옅어지게 한다.
abstract final class FogSoftEdge {
  /// 해금·지나친 칸을 뚫은 안개. 맨 앞은 항상 `fog_main`이다.
  static List<FogPolygonSpec> mainFog({
    required FogMergeResult merge,
    required List<FogGeoPoint> outerRectCw,
    required FogRenderConfig config,
  }) => <FogPolygonSpec>[
    for (final (int k, double inset) in config.fogEdgeInsets.indexed) ...[
      FogPolygonSpec(
        id: k == 0 ? 'fog_main' : 'fog_main_$k',
        coords: outerRectCw,
        holes: <List<FogGeoPoint>>[
          for (final List<FogGeoPoint> hole in merge.outerHoles)
            softRing(hole, inset),
        ],
        color: config.mainFogColor,
        zIndex: config.fogGlobalZIndex,
      ),
      for (final (int i, FogVoidPolygon v) in merge.voidPolygons.indexed)
        FogPolygonSpec(
          id: 'fog_void_${k}_$i',
          coords: softRing(v.coords, inset),
          holes: <List<FogGeoPoint>>[
            for (final List<FogGeoPoint> island in v.islandHoles)
              softRing(island, inset),
          ],
          color: config.mainFogColor,
          zIndex: config.fogGlobalZIndex,
        ),
    ],
  ];

  /// 구멍 안을 덮는 옅은 안개. 지나친 칸과, 축소했을 때 일부만 열린 큰 칸에 쓴다.
  ///
  /// [mainFog]와 같은 폭으로 번져서, 경계에서 한쪽이 옅어지는 만큼 다른 쪽이 짙어진다.
  static List<FogPolygonSpec> lightFog({
    required String idPrefix,
    required FogMergeResult merge,
    required double opacity,
    required int zIndex,
    required FogRenderConfig config,
  }) => <FogPolygonSpec>[
    for (final (int k, double inset) in config.fogEdgeInsets.indexed)
      for (final (int i, FogFilledPolygon p) in FogMerger.toFilledPolygons(
        FogMergeResult(
          outerHoles: <List<FogGeoPoint>>[
            for (final List<FogGeoPoint> ring in merge.outerHoles)
              softRing(ring, inset),
          ],
          voidPolygons: <FogVoidPolygon>[
            for (final FogVoidPolygon v in merge.voidPolygons)
              FogVoidPolygon(
                coords: softRing(v.coords, inset),
                islandHoles: <List<FogGeoPoint>>[
                  for (final List<FogGeoPoint> island in v.islandHoles)
                    softRing(island, inset),
                ],
              ),
          ],
          mergedCellCount: merge.mergedCellCount,
          elapsedMicros: merge.elapsedMicros,
        ),
      ).indexed)
        FogPolygonSpec(
          id: '${idPrefix}_${k}_$i',
          coords: p.coordsCw,
          holes: p.holesCcw,
          color: config.layerColor(opacity),
          zIndex: zIndex,
        ),
  ];

  /// 병합한 고리를 열린 쪽(진행 방향 왼쪽)으로 변 길이의 [inset]배만큼 옮기고 모서리를 깎는다.
  ///
  /// 구멍은 CCW, 빈틈은 CW라서 둘 다 열린 쪽이 왼쪽이다.
  /// shortcut: 0.4를 넘기면 한 칸 폭으로 좁은 곳에서 양쪽 선이 엇갈린다. 더 넓히려면 다각형 오프셋이 필요하다.
  static List<FogGeoPoint> softRing(List<FogGeoPoint> ring, double inset) {
    final int n = ring.length - 1;
    final double cosLat = math.cos(ring.first.lat * math.pi / 180);
    final List<math.Point<double>> pts = <math.Point<double>>[
      for (int i = 0; i < n; i++)
        math.Point<double>(ring[i].lng * cosLat, ring[i].lat),
    ];
    double perimeter = 0;
    for (int i = 0; i < n; i++) {
      perimeter += pts[i].distanceTo(pts[(i + 1) % n]);
    }
    final double d = perimeter / n * inset;

    final List<math.Point<double>> moved = <math.Point<double>>[];
    for (int i = 0; i < n; i++) {
      final math.Point<double> inDir = pts[i] - pts[(i - 1 + n) % n];
      final math.Point<double> outDir = pts[(i + 1) % n] - pts[i];
      final math.Point<double> u = inDir * (1 / inDir.magnitude);
      final math.Point<double> v = outDir * (1 / outDir.magnitude);
      final double scale = d / (1 + u.x * v.x + u.y * v.y);
      moved.add(
        pts[i] + math.Point<double>(-(u.y + v.y) * scale, (u.x + v.x) * scale),
      );
    }

    FogGeoPoint at(math.Point<double> a, math.Point<double> b, double t) =>
        FogGeoPoint(a.y + (b.y - a.y) * t, (a.x + (b.x - a.x) * t) / cosLat);
    final List<FogGeoPoint> out = <FogGeoPoint>[
      for (int i = 0; i < n; i++) ...<FogGeoPoint>[
        at(moved[i], moved[(i + 1) % n], 0.25),
        at(moved[i], moved[(i + 1) % n], 0.75),
      ],
    ];
    return out..add(out.first);
  }
}

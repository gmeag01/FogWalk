import 'dart:math' as math;

import 'package:app/fog/fog_merger.dart';
import 'package:app/fog/fog_models.dart';
import 'package:app/fog/fog_overlay_differ.dart';
import 'package:app/fog/fog_soft_edge.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const FogRenderConfig config = FogRenderConfig();

  // 적도에 놓은 정육각형. 변 길이는 0.0006도다
  List<FogGeoPoint> hexCcw(double lat, double lng) {
    final List<FogGeoPoint> ring = <FogGeoPoint>[
      for (int i = 0; i < 6; i++)
        FogGeoPoint(
          lat + 0.0006 * math.sin((i * 60 + 30) * math.pi / 180),
          lng + 0.0006 * math.cos((i * 60 + 30) * math.pi / 180),
        ),
    ];
    return ring..add(ring.first);
  }

  // 가운데 한 칸만 비운 도넛
  final double dx = 0.0006 * math.sqrt(3);
  final FogMergeResult donut = FogMerger.mergeCellRings(<List<FogGeoPoint>>[
    for (int i = 0; i < 6; i++)
      hexCcw(dx * math.sin(i * math.pi / 3), dx * math.cos(i * math.pi / 3)),
  ]);

  test('안쪽 겹으로 갈수록 열린 곳은 좁아지고 빈틈 안개는 넓어진다', () {
    final List<FogPolygonSpec> specs = FogSoftEdge.mainFog(
      merge: donut,
      outerRectCw: const <FogGeoPoint>[],
      config: config,
    );
    expect(specs.first.id, 'fog_main');
    expect(specs.map((FogPolygonSpec s) => s.id).toSet().length, specs.length);

    final List<double> holes = <double>[
      for (final FogPolygonSpec s in specs)
        if (s.id.startsWith('fog_main')) FogMerger.signedArea(s.holes.single),
    ];
    final List<double> voids = <double>[
      for (final FogPolygonSpec s in specs)
        if (s.id.startsWith('fog_void')) -FogMerger.signedArea(s.coords),
    ];
    expect(holes, hasLength(config.fogEdgeInsets.length));
    expect(voids, hasLength(config.fogEdgeInsets.length));
    for (int i = 1; i < holes.length; i++) {
      expect(holes[i], lessThan(holes[i - 1]));
      expect(voids[i], greaterThan(voids[i - 1]));
    }
    // 가장 안쪽 겹에서도 열린 띠가 남는다
    expect(holes.last, greaterThan(voids.last));
  });

  test('일부만 열린 칸은 경계에서 닫힌 곳보다 짙어지지 않고 안쪽으로 갈수록 옅어진다', () {
    const double partial = 0.6;
    final FogMergeResult cell = FogMerger.mergeCellRings(<List<FogGeoPoint>>[
      hexCcw(0, 0),
    ]);
    final List<FogPolygonSpec> specs = <FogPolygonSpec>[
      ...FogSoftEdge.mainFog(
        merge: cell,
        outerRectCw: const <FogGeoPoint>[
          FogGeoPoint(-1, -1),
          FogGeoPoint(1, -1),
          FogGeoPoint(1, 1),
          FogGeoPoint(-1, 1),
          FogGeoPoint(-1, -1),
        ],
        config: config,
      ),
      ...FogSoftEdge.lightFog(
        idPrefix: 'fog_density_b0',
        merge: cell,
        opacity: partial,
        zIndex: 5,
        config: config,
      ),
    ];
    double opacityAt(FogGeoPoint p) {
      double through = 1;
      for (final FogPolygonSpec s in specs) {
        if (FogMerger.pointInRing(p, s.coords) &&
            !s.holes.any(
              (List<FogGeoPoint> h) => FogMerger.pointInRing(p, h),
            )) {
          through *= 1 - s.color.a;
        }
      }
      return 1 - through;
    }

    // 닫힌 곳에서 칸 가운데로 변을 가로지른다
    final List<double> line = <double>[
      for (double x = 0.0009; x >= 0; x -= 0.000013)
        opacityAt(FogGeoPoint(0.00001, x)),
    ];
    expect(line.first, closeTo(config.mainFogOpacity, 1e-6));
    expect(line.last, closeTo(partial, 1e-6));
    for (int i = 1; i < line.length; i++) {
      expect(line[i], lessThanOrEqualTo(line[i - 1] + 1e-9));
    }
  });

  test('겹을 모두 합치면 설정한 불투명도가 된다', () {
    double through = 1;
    for (int i = 0; i < config.fogEdgeInsets.length; i++) {
      through *= 1 - config.mainFogColor.a;
    }
    expect(1 - through, closeTo(config.mainFogOpacity, 1e-6));
  });
}

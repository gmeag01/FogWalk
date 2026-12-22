import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../data/database/app_database.dart';
import '../../data/models/data_source_mode.dart';
import '../../data/repositories/session_repository.dart';
import '../../fog/fog_cell_geometry.dart';
import '../../fog/fog_models.dart';
import '../../theme/app_tokens.dart';
import '../conquest_asset_db.dart';
import '../conquest_service.dart';
import '../wkb_geometry.dart';

/// 동네 그림에 그릴 것. 좌표는 모두 위경도다.
final class DongShapeData {
  const DongShapeData({
    required this.boundary,
    required this.closedCells,
    required this.openCells,
    required this.routes,
  });

  final WkbBoundary boundary;

  /// 갈 수 있지만 아직 안 연 칸. 동이 너무 넓으면 비워 둔다.
  final List<List<FogGeoPoint>> closedCells;
  final List<List<FogGeoPoint>> openCells;
  final List<List<GeoPoint>> routes;

  /// 칸이 이보다 많으면 화면에서 몇 픽셀밖에 안 돼 안 연 칸은 그리지 않는다.
  static const int maxGridCells = 600;

  /// 최근 탐험 몇 개까지 경로를 그릴지.
  static const int _maxRoutes = 10;

  static Future<DongShapeData?> load({
    required String dongCode,
    required DataSourceMode source,
    required ConquestService conquestService,
    required SessionRepository sessions,
  }) async {
    final ConquestAssetDb assetDb = conquestService.assetDb;
    final WkbBoundary? boundary = assetDb.getDongBoundary(dongCode);
    if (boundary == null) return null;
    final FogCellGeometry geometry = appCellGeometry;

    // shortcut: 연 칸을 모두 읽어 동으로 거른다. 칸이 수만 개가 되면 동으로 거르는 쿼리를 만든다
    final Set<int> open = <int>{
      for (final VisitedCell c
          in await conquestService.cellRepository.getAllUnlockedCells(source))
        if (c.reachable && c.dongCode == dongCode)
          geometry.cellAt(c.centerLat, c.centerLng, resolution: 10),
    };

    final Set<int> closed = <int>{};
    if ((assetDb.getDong(dongCode)?.reachableCells ?? 0) <= maxGridCells) {
      final Set<int> seen = <int>{...open};
      // 칸 안쪽 원의 반지름이 60m쯤이라 50m 간격이면 빠지는 칸이 없다
      const double stepLat = 50 / 111000;
      final double stepLng =
          stepLat / math.cos(boundary.minLat * math.pi / 180);
      for (
        double lat = boundary.minLat;
        lat <= boundary.maxLat;
        lat += stepLat
      ) {
        for (
          double lng = boundary.minLng;
          lng <= boundary.maxLng;
          lng += stepLng
        ) {
          final int cell = geometry.cellAt(lat, lng, resolution: 10);
          if (!seen.add(cell)) continue;
          final FogGeoPoint center = geometry.cellCenter(cell, resolution: 10);
          if (boundary.containsPoint(center.lat, center.lng) &&
              !assetDb.isExcludedCell(cell)) {
            closed.add(cell);
          }
        }
      }
    }

    final List<List<GeoPoint>> routes = <List<GeoPoint>>[];
    for (final ExplorationSession s
        in (await sessions.getSessions(source))
            .where(
              (ExplorationSession s) =>
                  SessionRepository.decodeDongGains(s.dongGains)
                      .containsKey(dongCode),
            )
            .take(_maxRoutes)) {
      final ExplorationSessionWithRoute? r = await sessions.getSessionWithRoute(
        s.id,
      );
      if (r != null && r.routePoints.length > 1) routes.add(r.routePoints);
    }

    List<List<FogGeoPoint>> rings(Set<int> cells) => <List<FogGeoPoint>>[
      for (final int c in cells) geometry.cellRingCcw(c, resolution: 10),
    ];
    return DongShapeData(
      boundary: boundary,
      closedCells: rings(closed),
      openCells: rings(open),
      routes: routes,
    );
  }
}

/// 행정동 모양 위에 연 칸을 칠한 그림(DESIGN.md 11-4).
class DongShape extends StatelessWidget {
  const DongShape({super.key, required this.data});

  final DongShapeData data;

  @override
  Widget build(BuildContext context) => AspectRatio(
    aspectRatio: 346 / 254,
    child: CustomPaint(painter: _DongShapePainter(data)),
  );
}

class _DongShapePainter extends CustomPainter {
  const _DongShapePainter(this.data);

  final DongShapeData data;

  @override
  void paint(Canvas canvas, Size size) {
    final WkbBoundary b = data.boundary;
    // 동 하나는 수 km 안이라 평면으로 봐도 모양이 달라지지 않는다
    final double lngScale = math.cos((b.minLat + b.maxLat) / 2 * math.pi / 180);
    final Rect inner = (Offset.zero & size).deflate(2);
    final double w = (b.maxLng - b.minLng) * lngScale;
    final double h = b.maxLat - b.minLat;
    if (w <= 0 || h <= 0) return;
    final double scale = math.min(inner.width / w, inner.height / h);
    Offset project(double lat, double lng) => Offset(
      inner.center.dx + ((lng - b.minLng) * lngScale - w / 2) * scale,
      inner.center.dy + (h / 2 - (lat - b.minLat)) * scale,
    );

    final Path shape = Path()..fillType = PathFillType.evenOdd;
    for (final GeoPolygon polygon in b.polygons) {
      for (final LinearRing ring in <LinearRing>[
        polygon.exterior,
        ...polygon.holes,
      ]) {
        shape.addPolygon(<Offset>[
          for (final GeoPoint p in ring.points) project(p.lat, p.lng),
        ], true);
      }
    }

    Path cells(List<List<FogGeoPoint>> rings) {
      final Path path = Path();
      for (final List<FogGeoPoint> ring in rings) {
        final List<Offset> points = <Offset>[
          for (final FogGeoPoint p in ring.take(6)) project(p.lat, p.lng),
        ];
        final Offset center =
            points.reduce((Offset a, Offset b) => a + b) /
            points.length.toDouble();
        path.addPolygon(<Offset>[
          // 칸 사이가 구분되게 조금 줄여 그린다
          for (final Offset p in points) Offset.lerp(center, p, 0.93)!,
        ], true);
      }
      return path;
    }

    canvas.drawPath(shape, Paint()..color = AppColors.raised);
    canvas.save();
    canvas.clipPath(shape);
    canvas.drawPath(cells(data.closedCells), Paint()..color = AppColors.edge);
    canvas.drawPath(cells(data.openCells), Paint()..color = AppColors.lime);
    final Paint line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = 2
      ..color = AppColors.panel;
    for (final List<GeoPoint> route in data.routes) {
      canvas.drawPath(
        Path()..addPolygon(<Offset>[
          for (final GeoPoint p in route) project(p.lat, p.lng),
        ], false),
        line,
      );
    }
    canvas.restore();
    canvas.drawPath(
      shape,
      line
        ..strokeWidth = 1.5
        ..color = AppColors.paper,
    );
  }

  @override
  bool shouldRepaint(_DongShapePainter old) => old.data != data;
}

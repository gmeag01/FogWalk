import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../fog/fog_cell_geometry.dart';
import '../../fog/fog_models.dart';
import '../session_recorder.dart';

/// 지도 없이 경로 선과 새로 연 칸 모양만 그린다(SES-3·4).
class SessionSketch extends StatelessWidget {
  const SessionSketch({
    super.key,
    required this.route,
    required this.newCells,
    required this.routeColor,
    required this.cellColor,
    this.showEnds = false,
  });

  final List<LatLng> route;
  final List<LatLng> newCells;
  final Color routeColor;
  final Color cellColor;

  /// 시작점(빈 원)과 끝점(채운 원)을 표시한다. 공유 카드에서는 끈다.
  final bool showEnds;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.infinite,
    painter: _SketchPainter(route, newCells, routeColor, cellColor, showEnds),
  );
}

class _SketchPainter extends CustomPainter {
  _SketchPainter(
    this.route,
    this.newCells,
    this.routeColor,
    this.cellColor,
    this.showEnds,
  );

  // 지도 안개와 같은 칸 모양을 쓴다
  static const FogCellGeometry _geometry = HexFogCellGeometry();

  /// 짧은 탐험이 화면에 지나치게 확대되지 않게 하는 최소 폭(위도 기준 약 400m).
  static const double _minSpanDeg = 0.0036;

  final List<LatLng> route;
  final List<LatLng> newCells;
  final Color routeColor;
  final Color cellColor;
  final bool showEnds;

  @override
  void paint(Canvas canvas, Size size) {
    final List<List<FogGeoPoint>> rings = <List<FogGeoPoint>>[
      for (final FogHexCoord hex in <FogHexCoord>{
        for (final LatLng c in newCells)
          _geometry.hexCoordAt(c.lat, c.lng, resolution: 10),
      })
        _geometry.hexRingCcw(hex, resolution: 10),
    ];
    final List<LatLng> all = <LatLng>[
      ...route,
      for (final List<FogGeoPoint> ring in rings)
        for (final FogGeoPoint p in ring) (lat: p.lat, lng: p.lng),
    ];
    if (all.isEmpty) return;

    final double lngScale = math.cos(all.first.lat * math.pi / 180);
    Offset flat(double lat, double lng) => Offset(lng * lngScale, -lat);
    Rect bounds = flat(all.first.lat, all.first.lng) & Size.zero;
    for (final LatLng p in all) {
      bounds = bounds.expandToInclude(flat(p.lat, p.lng) & Size.zero);
    }
    final double scale = math.min(
      size.width / math.max(bounds.width, _minSpanDeg),
      size.height / math.max(bounds.height, _minSpanDeg),
    );
    Offset project(double lat, double lng) =>
        (flat(lat, lng) - bounds.center) * scale + size.center(Offset.zero);

    final Paint cellPaint = Paint()..color = cellColor;
    for (final List<FogGeoPoint> ring in rings) {
      final Offset center = ring
          .take(6)
          .map((FogGeoPoint p) => project(p.lat, p.lng))
          .reduce((Offset a, Offset b) => a + b)
          .scale(1 / 6, 1 / 6);
      canvas.drawPath(
        Path()..addPolygon(<Offset>[
          for (final FogGeoPoint p in ring)
            // 칸 사이가 구분되게 조금 줄여 그린다
            Offset.lerp(center, project(p.lat, p.lng), 0.95)!,
        ], true),
        cellPaint,
      );
    }

    if (route.isEmpty) return;
    final List<Offset> line = <Offset>[
      for (final LatLng p in route) project(p.lat, p.lng),
    ];
    canvas.drawPath(
      Path()..addPolygon(line, false),
      Paint()
        ..color = routeColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    if (!showEnds) return;
    canvas.drawCircle(line.first, 7, Paint()..color = routeColor);
    canvas.drawCircle(line.first, 4, Paint()..color = const Color(0xFFFFFFFF));
    canvas.drawCircle(line.last, 7, Paint()..color = routeColor);
  }

  @override
  bool shouldRepaint(_SketchPainter old) =>
      route != old.route ||
      newCells != old.newCells ||
      routeColor != old.routeColor ||
      cellColor != old.cellColor;
}

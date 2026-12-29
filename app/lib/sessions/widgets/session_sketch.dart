import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../fog/fog_cell_geometry.dart';
import '../../fog/fog_models.dart';
import '../../fog/map_symbols.dart';
import '../../theme/app_tokens.dart';
import '../session_recorder.dart';

/// 경로와 새 칸이 [padding] 안쪽에 다 들어오게 맞춘 화면 위치.
///
/// 그림과 네이버 지도가 같은 값을 써야 지도 위에서 경로가 어긋나지 않아
/// 네이버 지도와 같은 웹 메르카토르 투영으로 계산한다.
final class RouteViewport {
  const RouteViewport._(this._center, this._scale, this._size);

  static RouteViewport? fit({
    required List<LatLng> route,
    required List<LatLng> newCells,
    required Size size,
    required EdgeInsets padding,
  }) {
    final List<LatLng> all = <LatLng>[
      ...route,
      for (final List<FogGeoPoint> ring in cellRings(newCells))
        for (final FogGeoPoint p in ring) (lat: p.lat, lng: p.lng),
    ];
    if (all.isEmpty) return null;
    Rect bounds = _mercator(all.first.lat, all.first.lng) & Size.zero;
    for (final LatLng p in all) {
      bounds = bounds.expandToInclude(_mercator(p.lat, p.lng) & Size.zero);
    }
    final Rect inner = padding.deflateRect(Offset.zero & size);
    final double minSpan =
        _minSpanDeg / 360 / math.cos(all.first.lat * math.pi / 180);
    final double scale = math.min(
      inner.width / math.max(bounds.width, minSpan),
      inner.height / math.max(bounds.height, minSpan),
    );
    return RouteViewport._(
      bounds.center + (size.center(Offset.zero) - inner.center) / scale,
      scale,
      size,
    );
  }

  /// 짧은 탐험이 화면에 지나치게 확대되지 않게 하는 최소 폭(위도 기준 약 400m).
  static const double _minSpanDeg = 0.0036;

  /// 네이버 지도에서 줌 0일 때 세계 전체의 폭(dp).
  static const double _worldDpAtZoom0 = 512;

  /// 세계 전체를 0~1로 본 화면 가운데 좌표.
  final Offset _center;

  /// 세계 전체의 폭(dp).
  final double _scale;
  final Size _size;

  double get zoom => math.log(_scale / _worldDpAtZoom0) / math.ln2;

  LatLng get center {
    final double n = math.pi * (1 - 2 * _center.dy);
    final double sinh = (math.exp(n) - math.exp(-n)) / 2;
    return (lat: math.atan(sinh) * 180 / math.pi, lng: _center.dx * 360 - 180);
  }

  Offset project(double lat, double lng) =>
      (_mercator(lat, lng) - _center) * _scale + _size.center(Offset.zero);

  static Offset _mercator(double lat, double lng) {
    final double phi = lat * math.pi / 180;
    return Offset(
      (lng + 180) / 360,
      (1 - math.log(math.tan(phi) + 1 / math.cos(phi)) / math.pi) / 2,
    );
  }
}

/// 새로 연 칸들의 육각형. 지도 안개와 같은 칸 모양을 쓴다.
List<List<FogGeoPoint>> cellRings(List<LatLng> newCells) {
  final FogCellGeometry geometry = appCellGeometry;
  return <List<FogGeoPoint>>[
    for (final int cellId in <int>{
      for (final LatLng c in newCells)
        geometry.cellAt(c.lat, c.lng, resolution: 10),
    })
      geometry.cellRingCcw(cellId, resolution: 10),
  ];
}

/// 밝은 네이버 지도 위의 경로 색. DESIGN.md 라이트 `accent`와 경로선 테두리 값이다.
abstract final class RouteMapColors {
  static const Color route = Color(0xFF0A7A4A);
  static const Color outline = Color(0xFFFFFFFF);
  static const Color cell = Color(0x4D0A7A4A);

  /// 시작점(흰 원)의 테두리.
  static const Color start = AppColors.paper;
}

/// 경로 선과 새로 연 칸 모양만 그린다(SES-3·4). 지도는 부르는 쪽에서 뒤에 깐다.
class SessionSketch extends StatelessWidget {
  const SessionSketch({
    super.key,
    required this.route,
    required this.newCells,
    required this.routeColor,
    this.routeOutline,
    this.padding = EdgeInsets.zero,
    this.showEnds = false,
    this.strokeWidth = 5,
    this.pins = const <LatLng>[],
  });

  final List<LatLng> route;
  final List<LatLng> newCells;
  final Color routeColor;

  /// 지도 위에서 경로가 길과 구분되게 두르는 테두리. 지도가 없으면 두지 않는다.
  final Color? routeOutline;

  /// 경로와 칸을 넣을 안쪽 여백.
  final EdgeInsets padding;

  /// 시작점(빈 원)과 끝점(채운 원)을 표시한다. 공유 카드에서는 끈다.
  final bool showEnds;

  /// 경로 선 굵기. 테두리는 양쪽에 2씩 더 두른다.
  final double strokeWidth;
  final List<LatLng> pins;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.infinite,
    painter: _SketchPainter(
      route,
      newCells,
      routeColor,
      routeOutline,
      padding,
      showEnds,
      strokeWidth,
      pins,
    ),
  );
}

class _SketchPainter extends CustomPainter {
  _SketchPainter(
    this.route,
    this.newCells,
    this.routeColor,
    this.routeOutline,
    this.padding,
    this.showEnds,
    this.strokeWidth,
    this.pins,
  );

  final List<LatLng> route;
  final List<LatLng> newCells;
  final Color routeColor;
  final Color? routeOutline;
  final EdgeInsets padding;
  final bool showEnds;
  final double strokeWidth;
  final List<LatLng> pins;

  @override
  void paint(Canvas canvas, Size size) {
    final RouteViewport? viewport = RouteViewport.fit(
      route: route,
      newCells: newCells,
      size: size,
      padding: padding,
    );
    if (viewport == null) return;
    final Offset Function(double, double) project = viewport.project;

    final Paint cellPaint = Paint()..color = RouteMapColors.cell;
    for (final List<FogGeoPoint> ring in cellRings(newCells)) {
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
    final List<List<Offset>> segmentLines = <List<Offset>>[
      for (final List<LatLng> segment in splitRouteSegments(route))
        if (segment.length >= 2)
          <Offset>[for (final LatLng p in segment) project(p.lat, p.lng)],
    ];
    final Path path = Path();
    for (final List<Offset> line in segmentLines) {
      path.addPolygon(line, false);
    }
    if (segmentLines.isNotEmpty) {
      final Paint stroke = Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      final Color? outline = routeOutline;
      if (outline != null) {
        canvas.drawPath(
          path,
          stroke
            ..color = outline
            ..strokeWidth = strokeWidth + 4,
        );
      }
      canvas.drawPath(
        path,
        stroke
          ..color = routeColor
          ..strokeWidth = strokeWidth,
      );
    }
    if (showEnds) {
      void dot(Offset at, Color ring, Color fill) {
        canvas.drawCircle(at, 8, Paint()..color = ring);
        canvas.drawCircle(at, 5, Paint()..color = fill);
      }

      dot(
        project(route.first.lat, route.first.lng),
        RouteMapColors.start,
        RouteMapColors.outline,
      );
      dot(
        project(route.last.lat, route.last.lng),
        RouteMapColors.outline,
        routeColor,
      );
    }
    for (final LatLng p in pins) {
      MapSymbols.paintPin(canvas, project(p.lat, p.lng));
    }
  }

  @override
  bool shouldRepaint(_SketchPainter old) =>
      route != old.route ||
      newCells != old.newCells ||
      routeColor != old.routeColor ||
      routeOutline != old.routeOutline ||
      padding != old.padding ||
      pins != old.pins;
}

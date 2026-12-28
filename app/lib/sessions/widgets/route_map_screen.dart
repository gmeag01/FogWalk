import 'package:flutter_naver_map/flutter_naver_map.dart';
import 'package:material_ui/material_ui.dart';

import '../../fog/fog_models.dart';
import '../../fog/map_symbols.dart';
import '../../fog/naver_map_bootstrap.dart';
import '../../theme/app_tokens.dart';
import '../session_recorder.dart';
import 'session_map.dart';
import 'session_sketch.dart';

/// 요약 화면의 지도를 전체 화면으로 연 것. 밀고 확대해서 볼 수 있다(SES-3).
class RouteMapScreen extends StatefulWidget {
  const RouteMapScreen({
    super.key,
    required this.route,
    required this.newCells,
    this.pins = const <LatLng>[],
  });

  final List<LatLng> route;
  final List<LatLng> newCells;
  final List<LatLng> pins;

  @override
  State<RouteMapScreen> createState() => _RouteMapScreenState();
}

class _RouteMapScreenState extends State<RouteMapScreen> {
  static const EdgeInsets _padding = EdgeInsets.all(40);

  bool _mapReady = false;

  /// 지도와 함께 움직이도록 경로와 칸을 지도 오버레이로 올린다.
  Future<void> _addOverlays(NaverMapController controller) async {
    final List<NLatLng> line = <NLatLng>[
      for (final LatLng p in widget.route) NLatLng(p.lat, p.lng),
    ];
    final List<List<LatLng>> segments = splitRouteSegments(widget.route);
    try {
      final Set<NAddableOverlay> overlays = <NAddableOverlay>{
        for (final (int i, List<FogGeoPoint> ring) in cellRings(
          widget.newCells,
        ).indexed)
          NPolygonOverlay(
            id: 'cell_$i',
            coords: <NLatLng>[
              for (final FogGeoPoint p in ring) NLatLng(p.lat, p.lng),
            ],
            color: RouteMapColors.cell,
            outlineColor: RouteMapColors.outline,
            outlineWidth: 1,
          ),
        for (final (int i, List<LatLng> segment) in segments.indexed)
          if (segment.length > 1)
            NPathOverlay(
              id: 'route_$i',
              coords: <NLatLng>[
                for (final LatLng p in segment) NLatLng(p.lat, p.lng),
              ],
              width: 6,
              color: RouteMapColors.route,
              outlineColor: RouteMapColors.outline,
              outlineWidth: 2,
            ),
        if (line.isNotEmpty) ...<NAddableOverlay>[
          await _endMarker(
            'start',
            line.first,
            fill: RouteMapColors.outline,
            ring: RouteMapColors.start,
          ),
          await _endMarker(
            'end',
            line.last,
            fill: RouteMapColors.route,
            ring: RouteMapColors.outline,
          ),
        ],
        for (final (int i, LatLng p) in widget.pins.indexed)
          NMarker(
            id: 'pin_$i',
            position: NLatLng(p.lat, p.lng),
            icon: await MapSymbols.pinImage(),
            size: MapSymbols.pinSize,
            anchor: MapSymbols.pinAnchor,
          ),
      };
      if (!mounted) return;
      await controller.addOverlayAll(overlays);
      if (mounted) setState(() => _mapReady = true);
    } catch (_) {
      // 지도 없는 그림을 그대로 쓴다
    }
  }

  /// 시작점(흰 원)과 끝점(채운 원). 요약 화면의 표시와 같다.
  Future<NMarker> _endMarker(
    String id,
    NLatLng position, {
    required Color fill,
    required Color ring,
  }) async {
    const Size size = Size.square(16);
    return NMarker(
      id: id,
      position: position,
      size: size,
      anchor: NPoint.relativeCenter,
      icon: await NOverlayImage.fromWidget(
        context: context,
        size: size,
        widget: DecoratedBox(
          decoration: BoxDecoration(
            color: fill,
            shape: BoxShape.circle,
            border: Border.all(color: ring, width: 3),
          ),
          child: const SizedBox.square(dimension: 16),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.ink,
    appBar: AppBar(title: const Text('탐험 경로'), centerTitle: true),
    body: SafeArea(
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          final RouteViewport? viewport = RouteViewport.fit(
            route: widget.route,
            newCells: widget.newCells,
            size: constraints.biggest,
            padding: _padding,
          );
          return Stack(
            fit: StackFit.expand,
            children: [
              if (NaverMapBootstrap.isInitialized && viewport != null)
                RouteBackgroundMap(
                  viewport: viewport,
                  interactive: true,
                  onLoaded: _addOverlays,
                ),
              if (!_mapReady)
                ColoredBox(
                  color: AppColors.fog,
                  child: InteractiveViewer(
                    maxScale: 6,
                    child: SessionSketch(
                      route: widget.route,
                      newCells: widget.newCells,
                      routeColor: RouteMapColors.route,
                      routeOutline: RouteMapColors.outline,
                      pins: widget.pins,
                      padding: _padding,
                      showEnds: true,
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    ),
  );
}

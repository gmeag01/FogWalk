import 'package:flutter_naver_map/flutter_naver_map.dart';
import 'package:material_ui/material_ui.dart';

import '../../fog/fog_models.dart';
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
  });

  final List<LatLng> route;
  final List<LatLng> newCells;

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
        if (line.length > 1)
          NPathOverlay(
            id: 'route',
            coords: line,
            width: 6,
            color: RouteMapColors.route,
            outlineColor: RouteMapColors.outline,
            outlineWidth: 2,
          ),
        if (line.isNotEmpty) ...<NAddableOverlay>[
          await _endMarker('start', line.first, RouteMapColors.outline),
          await _endMarker('end', line.last, RouteMapColors.route),
        ],
      };
      if (!mounted) return;
      await controller.addOverlayAll(overlays);
      if (mounted) setState(() => _mapReady = true);
    } catch (_) {
      // 지도 없는 그림을 그대로 쓴다
    }
  }

  /// 시작점(흰 원)과 끝점(채운 원). 요약 화면의 표시와 같다.
  Future<NMarker> _endMarker(String id, NLatLng position, Color fill) async {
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
            border: Border.all(color: RouteMapColors.route, width: 3),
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
                  color: AppColors.panel,
                  child: InteractiveViewer(
                    maxScale: 6,
                    child: SessionSketch(
                      route: widget.route,
                      newCells: widget.newCells,
                      routeColor: AppColors.lime,
                      cellColor: AppColors.raised,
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

import 'package:flutter_naver_map/flutter_naver_map.dart';
import 'package:material_ui/material_ui.dart';

import '../../fog/naver_map_bootstrap.dart';
import '../../theme/app_tokens.dart';
import '../session_recorder.dart';
import 'route_map_screen.dart';
import 'session_sketch.dart';

/// 경로를 보여 주는 네이버 지도. [interactive]가 아니면 움직이지 않는다.
class RouteBackgroundMap extends StatefulWidget {
  const RouteBackgroundMap({
    super.key,
    required this.viewport,
    required this.onLoaded,
    this.interactive = false,
    this.logoBottom = 0,
  });

  final RouteViewport viewport;

  /// 밀고 확대할 수 있게 한다.
  final bool interactive;

  /// 아래를 덮는 시트 높이. 네이버 로고를 그만큼 올린다.
  final double logoBottom;

  /// 지도가 다 그려진 뒤 한 번 부른다. 오프라인이면 부르지 않는다.
  final void Function(NaverMapController controller) onLoaded;

  @override
  State<RouteBackgroundMap> createState() => _RouteBackgroundMapState();
}

class _RouteBackgroundMapState extends State<RouteBackgroundMap> {
  late final NaverMapController _controller;

  @override
  Widget build(BuildContext context) {
    final LatLng center = widget.viewport.center;
    return NaverMap(
      options: NaverMapViewOptions(
        initialCameraPosition: NCameraPosition(
          target: NLatLng(center.lat, center.lng),
          zoom: widget.viewport.zoom,
        ),
        scrollGesturesEnable: widget.interactive,
        zoomGesturesEnable: widget.interactive,
        rotationGesturesEnable: false,
        tiltGesturesEnable: false,
        stopGesturesEnable: widget.interactive,
        scaleBarEnable: false,
        logoMargin:
            NaverMapViewOptions.defaultLogoMargin +
            EdgeInsets.only(bottom: widget.logoBottom),
      ),
      onMapReady: (NaverMapController c) => _controller = c,
      onMapLoaded: () {
        if (NaverMapBootstrap.authError.value == null) {
          widget.onLoaded(_controller);
        }
      },
    );
  }
}

/// 요약 화면의 경로 그림. 지도를 불러오기 전이나 오프라인에서는 경로와 칸만 보인다(SES-3).
/// 누르면 [RouteMapScreen]으로 크게 연다.
class SessionMap extends StatefulWidget {
  const SessionMap({
    super.key,
    required this.route,
    required this.newCells,
    this.pins = const <LatLng>[],
    this.coveredBottom = 0,
  });

  final List<LatLng> route;
  final List<LatLng> newCells;
  final List<LatLng> pins;

  /// 아래를 덮는 시트 높이. 경로와 네이버 로고를 그 위에 둔다.
  final double coveredBottom;

  @override
  State<SessionMap> createState() => _SessionMapState();
}

class _SessionMapState extends State<SessionMap> {
  bool _mapLoaded = false;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (BuildContext context, BoxConstraints constraints) {
      // 위는 상태 표시줄, 아래는 네이버 로고를 피한다
      final EdgeInsets padding = EdgeInsets.fromLTRB(
        40,
        MediaQuery.paddingOf(context).top + 28,
        40,
        widget.coveredBottom + 40,
      );
      final RouteViewport? viewport = RouteViewport.fit(
        route: widget.route,
        newCells: widget.newCells,
        size: constraints.biggest,
        padding: padding,
      );
      return Stack(
        fit: StackFit.expand,
        children: [
          if (NaverMapBootstrap.isInitialized && viewport != null)
            RouteBackgroundMap(
              viewport: viewport,
              logoBottom: widget.coveredBottom,
              onLoaded: (_) {
                if (mounted) setState(() => _mapLoaded = true);
              },
            ),
          if (!_mapLoaded) const ColoredBox(color: AppColors.fog),
          SessionSketch(
            route: widget.route,
            newCells: widget.newCells,
            routeColor: RouteMapColors.route,
            cellColor: RouteMapColors.cell,
            routeOutline: RouteMapColors.outline,
            padding: padding,
            showEnds: true,
            pins: widget.pins,
          ),
          Positioned(
            right: AppSpacing.md,
            bottom: widget.coveredBottom + AppSpacing.sm,
            child: const Icon(
              Icons.open_in_full_rounded,
              color: AppColors.paper,
              size: 20,
            ),
          ),
          // 네이티브 지도가 탭을 가로채지 않게 맨 위에서 받는다.
          // 여기서는 네이버 로고도 눌리지 않지만 크게 연 화면에서는 눌린다
          Semantics(
            button: true,
            label: '경로 크게 보기',
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => RouteMapScreen(
                    route: widget.route,
                    newCells: widget.newCells,
                    pins: widget.pins,
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    },
  );
}

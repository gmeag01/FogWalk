import 'package:flutter_naver_map/flutter_naver_map.dart';
import 'package:material_ui/material_ui.dart';

import '../../fog/naver_map_bootstrap.dart';
import '../../theme/app_tokens.dart';
import '../session_recorder.dart';
import 'session_sketch.dart';

/// 경로 뒤에 까는 움직이지 않는 어두운 네이버 지도.
class RouteBackgroundMap extends StatefulWidget {
  const RouteBackgroundMap({
    super.key,
    required this.viewport,
    required this.onLoaded,
  });

  final RouteViewport viewport;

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
        // 야간 모드는 내비 지도에서만 된다
        mapType: NMapType.navi,
        nightModeEnable: true,
        scrollGesturesEnable: false,
        zoomGesturesEnable: false,
        rotationGesturesEnable: false,
        tiltGesturesEnable: false,
        stopGesturesEnable: false,
        scaleBarEnable: false,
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
class SessionMap extends StatefulWidget {
  const SessionMap({super.key, required this.route, required this.newCells});

  final List<LatLng> route;
  final List<LatLng> newCells;

  @override
  State<SessionMap> createState() => _SessionMapState();
}

class _SessionMapState extends State<SessionMap> {
  // 아래 여백은 네이버 로고를 가리지 않는 높이다
  static const EdgeInsets _padding = EdgeInsets.fromLTRB(24, 24, 24, 40);

  bool _mapLoaded = false;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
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
              onLoaded: (_) {
                if (mounted) setState(() => _mapLoaded = true);
              },
            ),
          if (!_mapLoaded) const ColoredBox(color: AppColors.panel),
          // 로고를 누르면 나오는 네이버 법적 고지를 막지 않는다
          IgnorePointer(
            child: SessionSketch(
              route: widget.route,
              newCells: widget.newCells,
              routeColor: AppColors.lime,
              cellColor: _mapLoaded
                  ? AppColors.lime.withValues(alpha: 0.25)
                  : AppColors.raised,
              padding: _padding,
              showEnds: true,
            ),
          ),
        ],
      );
    },
  );
}

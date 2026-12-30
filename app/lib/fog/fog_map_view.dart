import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_naver_map/flutter_naver_map.dart';
import 'package:material_ui/material_ui.dart';

import '../app_dependencies.dart';
import '../conquest/h3_cell_index.dart';
import '../data/models/data_source_mode.dart';
import '../theme/app_tokens.dart';
import 'fog_cell_geometry.dart';
import 'fog_models.dart';
import 'fog_overlay_controller.dart';
import 'fog_overlay_differ.dart';
import 'fog_spot_overlays.dart';
import 'naver_map_bootstrap.dart';

/// 부모 위젯이 `NaverMap` 위젯을 리빌드하지 않고 카메라·안개 갱신을 제어하는 핸들.
final class FogMapController {
  FogOverlayController? _overlayController;

  final ValueNotifier<double> zoomNotifier = ValueNotifier<double>(15.2);

  /// 지도를 돌린 각도(도). 0이면 북쪽이 위다.
  final ValueNotifier<double> bearingNotifier = ValueNotifier<double>(0);
  final ValueNotifier<FogRenderStats> statsNotifier =
      ValueNotifier<FogRenderStats>(FogRenderStats.initial);
  final ValueNotifier<FogDevPreviewMode> previewModeNotifier =
      ValueNotifier<FogDevPreviewMode>(FogDevPreviewMode.live);
  final ValueNotifier<bool> showCellBordersNotifier = ValueNotifier<bool>(
    false,
  );
  final ValueNotifier<String?> selectedDiscoverySpotIdNotifier =
      ValueNotifier<String?>(null);

  ValueListenable<double> get zoomListenable => zoomNotifier;
  ValueListenable<FogRenderStats> get statsListenable => statsNotifier;
  ValueListenable<FogDevPreviewMode> get previewModeListenable =>
      previewModeNotifier;
  ValueListenable<bool> get showCellBordersListenable =>
      showCellBordersNotifier;

  void _attach(FogOverlayController controller) {
    _overlayController = controller;
  }

  void _detach(FogOverlayController controller) {
    if (identical(_overlayController, controller)) {
      _overlayController = null;
    }
  }

  Future<void> moveToLocation(
    double lat,
    double lng, {
    double? zoom,
    double? bearing,
  }) async {
    await _overlayController?.moveToLocation(
      lat,
      lng,
      zoom: zoom,
      bearing: bearing,
    );
  }

  Future<void> resetNorth() async {
    await _overlayController?.resetNorth();
  }

  void refreshFog({bool immediate = false}) {
    _overlayController?.scheduleFogRefresh(delayMs: immediate ? 0 : null);
  }

  void applyLiveFogColors({
    required double mainOpacity,
    required double passedOpacity,
  }) {
    _overlayController?.applyLiveFogColors(
      mainOpacity: mainOpacity,
      passedOpacity: passedOpacity,
    );
  }

  void setPreviewMode(FogDevPreviewMode mode) {
    if (_overlayController != null) {
      _overlayController!.setPreviewMode(mode);
    } else {
      previewModeNotifier.value = mode;
    }
  }

  Future<void> jumpToPreviewPreset({
    required FogDevPreviewMode mode,
    required double lat,
    required double lng,
    required double zoom,
  }) async {
    setPreviewMode(mode);
    await moveToLocation(lat, lng, zoom: zoom);
  }

  void toggleCellBorders() {
    final bool next = !showCellBordersNotifier.value;
    if (_overlayController != null) {
      _overlayController!.setShowCellBorders(next);
    } else {
      showCellBordersNotifier.value = next;
    }
  }

  void setSelectedDiscoverySpotId(String? spotId) {
    if (_overlayController != null) {
      _overlayController!.setSelectedDiscoverySpotId(spotId);
    } else {
      selectedDiscoverySpotIdNotifier.value = spotId;
    }
  }

  void dispose() {
    zoomNotifier.dispose();
    bearingNotifier.dispose();
    statsNotifier.dispose();
    previewModeNotifier.dispose();
    showCellBordersNotifier.dispose();
    selectedDiscoverySpotIdNotifier.dispose();
  }
}

/// 네이버 지도 + 무플리커링 역안개 + 보물 핀 마커를 통합 렌더링하는 지도 뷰.
class FogMapView extends StatefulWidget {
  const FogMapView({
    super.key,
    required this.dependencies,
    required this.sourceMode,
    required this.currentLat,
    required this.currentLng,
    this.pendingPoints = const <({double lat, double lng})>{},
    this.route = const <({double lat, double lng})>[],
    this.routeSegments,
    this.discoverySpots = const <FogDiscoverySpot>[],
    this.showRecommendations = false,
    this.recommendedSpots = const <FogRecommendedSpot>[],
    this.controller,
    this.geometry,
    this.config = const FogRenderConfig(),
    this.onMapLongTapped,
    this.onSymbolTapped,
    this.onPinTapped,
    this.onDiscoverySpotTapped,
    this.onRecommendedSpotTapped,
    this.onViewportBoundsChanged,
  });

  final AppDependencies dependencies;
  final DataSourceMode sourceMode;
  final double currentLat;
  final double currentLng;
  final Set<({double lat, double lng})> pendingPoints;

  /// 이번 탐험에서 걸은 경로.
  final List<({double lat, double lng})> route;

  /// 구간별로 분할된 경로. 주어지면 [route] 대신 각 구간을 끊어서 그린다.
  final List<List<({double lat, double lng})>>? routeSegments;
  final List<FogDiscoverySpot> discoverySpots;
  final bool showRecommendations;
  final List<FogRecommendedSpot> recommendedSpots;
  final FogMapController? controller;
  final FogCellGeometry? geometry;
  final FogRenderConfig config;
  final void Function(double lat, double lng)? onMapLongTapped;
  final void Function(double lat, double lng, String placeName)? onSymbolTapped;
  final void Function(String pinId)? onPinTapped;
  final void Function(FogDiscoverySpot spot)? onDiscoverySpotTapped;
  final void Function(FogRecommendedSpot spot)? onRecommendedSpotTapped;
  final void Function(FogBounds bounds, double zoom)? onViewportBoundsChanged;

  @override
  State<FogMapView> createState() => FogMapViewState();
}

@visibleForTesting
class FogMapViewState extends State<FogMapView> {
  late final FogOverlayController _overlayController;
  late final NCameraPosition _initialCameraPosition;

  @visibleForTesting
  FogOverlayController get overlayController => _overlayController;

  FogCellGeometry _resolveGeometry() {
    final FogCellGeometry? explicit = widget.geometry;
    if (explicit != null) {
      return explicit;
    }
    final resolver = widget.dependencies.cellResolver;
    if (resolver is H3CellIndex) {
      return H3FogCellGeometry(resolver.h3);
    }
    return const HexFogCellGeometry();
  }

  @override
  void initState() {
    super.initState();
    _initialCameraPosition = NCameraPosition(
      target: NLatLng(widget.currentLat, widget.currentLng),
      zoom: 15.2,
    );
    _overlayController = FogOverlayController(
      dependencies: widget.dependencies,
      sourceMode: widget.sourceMode,
      currentLat: widget.currentLat,
      currentLng: widget.currentLng,
      geometry: _resolveGeometry(),
      config: widget.config,
      zoomNotifier: widget.controller?.zoomNotifier,
      bearingNotifier: widget.controller?.bearingNotifier,
      statsNotifier: widget.controller?.statsNotifier,
      previewModeNotifier: widget.controller?.previewModeNotifier,
      showCellBordersNotifier: widget.controller?.showCellBordersNotifier,
      selectedDiscoverySpotIdNotifier:
          widget.controller?.selectedDiscoverySpotIdNotifier,
      discoverySpots: widget.discoverySpots,
      showRecommendations: widget.showRecommendations,
      recommendedSpots: widget.recommendedSpots,
      onPinTapped: widget.onPinTapped,
      onDiscoverySpotTapped: (FogDiscoverySpot spot) =>
          widget.onDiscoverySpotTapped?.call(spot),
      onRecommendedSpotTapped: (FogRecommendedSpot spot) =>
          widget.onRecommendedSpotTapped?.call(spot),
      onViewportBoundsChanged: (FogBounds bounds, double zoom) =>
          widget.onViewportBoundsChanged?.call(bounds, zoom),
    );
    widget.controller?._attach(_overlayController);
  }

  @visibleForTesting
  NaverMapViewOptions buildMapOptions(double bottomPadding) {
    return NaverMapViewOptions(
      initialCameraPosition: _initialCameraPosition,
      mapType: NMapType.basic,
      indoorEnable: false,
      consumeSymbolTapEvents: true,
      rotationGesturesEnable: true,
      compassEnable: false,
      locationButtonEnable: false,
      scaleBarEnable: false,
      // 하단 시트가 네이버 로고와 내 위치를 가리지 않게 한다
      contentPadding: EdgeInsets.only(bottom: bottomPadding),
    );
  }

  @override
  void didUpdateWidget(covariant FogMapView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.controller, widget.controller)) {
      oldWidget.controller?._detach(_overlayController);
      widget.controller?._attach(_overlayController);
    }
    _overlayController.updateInputs(
      sourceMode: widget.sourceMode,
      currentLat: widget.currentLat,
      currentLng: widget.currentLng,
      pendingPoints: widget.pendingPoints,
      route: widget.route,
      routeSegments: widget.routeSegments,
      discoverySpots: widget.discoverySpots,
      showRecommendations: widget.showRecommendations,
      recommendedSpots: widget.recommendedSpots,
    );
  }

  @override
  void dispose() {
    widget.controller?._detach(_overlayController);
    _overlayController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // 위젯 테스트 및 비모바일 환경에서는 네이티브 PlatformView 없이 안전하게 폴백한다.
    if (!NaverMapBootstrap.isInitialized) {
      return GestureDetector(
        onLongPress: widget.onMapLongTapped == null
            ? null
            : () =>
                  widget.onMapLongTapped!(widget.currentLat, widget.currentLng),
        child: const ColoredBox(color: AppColors.fog, child: SizedBox.expand()),
      );
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned.fill(
          child: NaverMap(
            options: buildMapOptions(MediaQuery.paddingOf(context).bottom),
            onMapReady: (NaverMapController controller) {
              _overlayController.attach(controller);
            },
            onMapLongTapped: (NPoint _, NLatLng latLng) {
              widget.onMapLongTapped?.call(latLng.latitude, latLng.longitude);
            },
            onSymbolTapped: (NSymbolInfo symbol) {
              if (_overlayController.isPointUnlocked(
                symbol.position.latitude,
                symbol.position.longitude,
              )) {
                widget.onSymbolTapped?.call(
                  symbol.position.latitude,
                  symbol.position.longitude,
                  symbol.caption,
                );
              }
            },
          ),
        ),
        ValueListenableBuilder<String?>(
          valueListenable: NaverMapBootstrap.authError,
          builder: (BuildContext context, String? authError, _) {
            if (NaverMapBootstrap.hasClientId && authError == null) {
              return const SizedBox.shrink();
            }
            return Positioned(
              top: 120,
              left: 16,
              right: 16,
              child: SafeArea(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.ink.withValues(alpha: 0.92),
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    border: Border.all(color: AppColors.red),
                  ),
                  child: Text(
                    !NaverMapBootstrap.hasClientId
                        ? 'NAVER_MAP_CLIENT_ID가 설정되지 않았습니다 (app/android/local.properties 확인).'
                        : '네이버 지도 인증 오류: $authError',
                    style: const TextStyle(
                      color: AppColors.red,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

/// 개발·검증용 실시간 줌 레벨, 안개 폴리곤 통계 및 프리뷰 모드 전환 HUD.
///
/// `ValueListenableBuilder`만 사용해 `NaverMap` 위젯 리빌드 없이 수치만 갱신한다.
class FogDebugHudBar extends StatelessWidget {
  const FogDebugHudBar({super.key, required this.controller});

  final FogMapController controller;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: AppColors.ink.withValues(alpha: 0.90),
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(color: AppColors.edge.withValues(alpha: 0.85)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          IgnorePointer(
            child: ValueListenableBuilder<double>(
              valueListenable: controller.zoomListenable,
              builder: (BuildContext context, double zoom, _) {
                final FogZoomLevel liveLevel = FogZoomLevel.fromZoom(zoom);
                return ValueListenableBuilder<FogRenderStats>(
                  valueListenable: controller.statsListenable,
                  builder: (BuildContext context, FogRenderStats stats, _) {
                    final String modeTag =
                        stats.previewMode == FogDevPreviewMode.showcase
                        ? '[체험]'
                        : '[실데이터]';
                    final String appliedLabel = stats.isSampleRegionalFallback
                        ? '${stats.zoomLevel.label}→res8(샘플DB)'
                        : stats.zoomLevel.label;
                    final String countSummary = switch (stats.zoomLevel) {
                      FogZoomLevel.res10 =>
                        'res10 ${stats.sourceRes10Count}칸 · 구멍 ${stats.holeCount} · '
                            '폴리곤 ${stats.overlayCount} · ${stats.mergeMs.toStringAsFixed(1)}ms',
                      FogZoomLevel.res9 || FogZoomLevel.res8 =>
                        'res10 ${stats.sourceRes10Count}→${stats.zoomLevel.name} '
                            '${stats.cellCount}칸(완전${stats.fullClearedCount}/부분${stats.partialClearedCount}) · '
                            '${stats.mergeMs.toStringAsFixed(1)}ms',
                      FogZoomLevel.sigungu || FogZoomLevel.sido =>
                        stats.isSampleRegionalFallback
                            ? 'res10 ${stats.sourceRes10Count}→res8 ${stats.cellCount}칸 · '
                                  '${stats.mergeMs.toStringAsFixed(1)}ms'
                            : '권역 ${stats.cellCount} · 폴리곤 ${stats.overlayCount} · '
                                  '${stats.mergeMs.toStringAsFixed(1)}ms',
                    };
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '$modeTag Z ${zoom.toStringAsFixed(2)} (${liveLevel.zoomRangeLabel}) · 적용 $appliedLabel',
                          style: const TextStyle(
                            color: AppColors.aqua,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            fontFeatures: <FontFeature>[
                              FontFeature.tabularFigures(),
                            ],
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          countSummary,
                          style: const TextStyle(
                            color: AppColors.muted,
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            fontFeatures: <FontFeature>[
                              FontFeature.tabularFigures(),
                            ],
                          ),
                        ),
                      ],
                    );
                  },
                );
              },
            ),
          ),
          const SizedBox(height: 6),
          // shortcut: 개발 완료 후 제거할 프리뷰 전환·경계선 토글 칩
          ValueListenableBuilder<FogDevPreviewMode>(
            valueListenable: controller.previewModeListenable,
            builder: (BuildContext context, FogDevPreviewMode mode, _) {
              return ValueListenableBuilder<bool>(
                valueListenable: controller.showCellBordersListenable,
                builder: (BuildContext context, bool showBorders, _) {
                  return Wrap(
                    spacing: 4,
                    runSpacing: 4,
                    children: [
                      _PreviewChip(
                        label: '실데이터',
                        selected: mode == FogDevPreviewMode.live,
                        accentColor: AppColors.lime,
                        onTap: () => unawaited(
                          controller.jumpToPreviewPreset(
                            mode: FogDevPreviewMode.live,
                            lat: 37.5446,
                            lng: 127.0557,
                            zoom: 15.2,
                          ),
                        ),
                      ),
                      _PreviewChip(
                        label: '전체체험',
                        selected: mode == FogDevPreviewMode.showcase,
                        accentColor: AppColors.aqua,
                        onTap: () => unawaited(
                          controller.jumpToPreviewPreset(
                            mode: FogDevPreviewMode.showcase,
                            lat: 37.5446,
                            lng: 127.0557,
                            zoom: 15.2,
                          ),
                        ),
                      ),
                      _PreviewChip(
                        label: '시군구(Z10.2)',
                        selected: false,
                        accentColor: AppColors.amber,
                        onTap: () => unawaited(
                          controller.jumpToPreviewPreset(
                            mode: FogDevPreviewMode.showcase,
                            lat: 37.45,
                            lng: 127.08,
                            zoom: 10.2,
                          ),
                        ),
                      ),
                      _PreviewChip(
                        label: '시도(Z7.8)',
                        selected: false,
                        accentColor: AppColors.amber,
                        onTap: () => unawaited(
                          controller.jumpToPreviewPreset(
                            mode: FogDevPreviewMode.showcase,
                            lat: 36.6,
                            lng: 127.8,
                            zoom: 7.8,
                          ),
                        ),
                      ),
                      _PreviewChip(
                        label: '칸 테두리',
                        selected: showBorders,
                        accentColor: AppColors.lime,
                        onTap: controller.toggleCellBorders,
                      ),
                    ],
                  );
                },
              );
            },
          ),
        ],
      ),
    );
  }
}

class _PreviewChip extends StatelessWidget {
  const _PreviewChip({
    required this.label,
    required this.selected,
    required this.accentColor,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final Color accentColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected
          ? accentColor.withValues(alpha: 0.22)
          : AppColors.raised.withValues(alpha: 0.75),
      borderRadius: BorderRadius.circular(AppRadius.pill),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.pill),
            border: Border.all(
              color: selected ? accentColor : AppColors.edge,
              width: 1,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: selected ? accentColor : AppColors.paper,
              fontSize: 10,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}

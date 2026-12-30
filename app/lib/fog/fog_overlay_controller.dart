import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_naver_map/flutter_naver_map.dart';

import '../app_dependencies.dart';
import '../conquest/conquest_models.dart';
import '../data/database/app_database.dart';
import '../data/models/data_source_mode.dart';
import '../theme/app_tokens.dart';
import '../unlock/geo.dart';
import 'fog_cell_geometry.dart';
import 'fog_dev_preview.dart';
import 'fog_discovery_outlines.dart';
import 'fog_merger.dart';
import 'fog_models.dart';
import 'fog_overlay_differ.dart';
import 'fog_region_builder.dart';
import 'fog_soft_edge.dart';
import 'fog_spot_overlays.dart';
import 'map_symbols.dart';

/// 네이버 지도 위 역안개·지나친 칸·보류 칸·핀·현위치 오버레이를 플리커링 없이 동기화한다.
///
/// S1 PoC 검증 원칙:
/// - 기존 `NPolygonOverlay`를 지우지 않고 `setCoords` / `setHoles` / `setColor` 인플레이스 갱신
/// - 새 오버레이를 먼저 `addOverlayAll`로 올린 뒤 구버전 ID를 사후 정리
/// - 카메라 위치/통계 등 고빈도 상태는 `ValueNotifier`로 격리해 위젯 리빌드 차단
final class FogOverlayController {
  FogOverlayController({
    required this._dependencies,
    required this._sourceMode,
    required this._currentLat,
    required this._currentLng,
    this._geometry = const HexFogCellGeometry(),
    this._config = const FogRenderConfig(),
    ValueNotifier<double>? zoomNotifier,
    this.bearingNotifier,
    ValueNotifier<FogRenderStats>? statsNotifier,
    ValueNotifier<FogDevPreviewMode>? previewModeNotifier,
    ValueNotifier<bool>? showCellBordersNotifier,
    ValueNotifier<String?>? selectedDiscoverySpotIdNotifier,
    List<FogDiscoverySpot> discoverySpots = const <FogDiscoverySpot>[],
    this._showRecommendations = false,
    List<FogRecommendedSpot> recommendedSpots = const <FogRecommendedSpot>[],
    this.onPinTapped,
    this.onDiscoverySpotTapped,
    this.onRecommendedSpotTapped,
    this.onViewportBoundsChanged,
  }) : zoomNotifier = zoomNotifier ?? ValueNotifier<double>(15.2),
       statsNotifier =
           statsNotifier ??
           ValueNotifier<FogRenderStats>(FogRenderStats.initial),
       previewModeNotifier =
           previewModeNotifier ??
           ValueNotifier<FogDevPreviewMode>(FogDevPreviewMode.live),
       showCellBordersNotifier =
           showCellBordersNotifier ?? ValueNotifier<bool>(false),
       selectedDiscoverySpotIdNotifier =
           selectedDiscoverySpotIdNotifier ?? ValueNotifier<String?>(null),
       _discoverySpots = List<FogDiscoverySpot>.unmodifiable(discoverySpots),
       _recommendedSpots = List<FogRecommendedSpot>.unmodifiable(
         recommendedSpots,
       ),
       _ownsZoomNotifier = zoomNotifier == null,
       _ownsStatsNotifier = statsNotifier == null,
       _ownsPreviewModeNotifier = previewModeNotifier == null,
       _ownsShowCellBordersNotifier = showCellBordersNotifier == null,
       _ownsSelectedDiscoverySpotIdNotifier =
           selectedDiscoverySpotIdNotifier == null;

  final AppDependencies _dependencies;
  final FogCellGeometry _geometry;
  final FogRenderConfig _config;
  final void Function(String pinId)? onPinTapped;
  final void Function(FogDiscoverySpot spot)? onDiscoverySpotTapped;
  final void Function(FogRecommendedSpot spot)? onRecommendedSpotTapped;
  final void Function(FogBounds bounds, double zoom)? onViewportBoundsChanged;

  final ValueNotifier<double> zoomNotifier;
  final ValueNotifier<double>? bearingNotifier;
  final ValueNotifier<FogRenderStats> statsNotifier;
  final ValueNotifier<FogDevPreviewMode> previewModeNotifier;
  final ValueNotifier<bool> showCellBordersNotifier;
  final ValueNotifier<String?> selectedDiscoverySpotIdNotifier;
  final bool _ownsZoomNotifier;
  final bool _ownsStatsNotifier;
  final bool _ownsPreviewModeNotifier;
  final bool _ownsShowCellBordersNotifier;
  final bool _ownsSelectedDiscoverySpotIdNotifier;

  NaverMapController? _mapController;
  ({double lat, double lng, double? zoom, double? bearing})? _pendingCameraMove;
  DataSourceMode _sourceMode;
  double _currentLat;
  double _currentLng;
  Set<({double lat, double lng})> _pendingPoints =
      const <({double lat, double lng})>{};
  List<FogDiscoverySpot> _discoverySpots;
  bool _showRecommendations;
  List<FogRecommendedSpot> _recommendedSpots;
  FogBounds? _lastContentBounds;
  bool _viewportDirty = true;

  @visibleForTesting
  List<FogDiscoverySpot> get discoverySpots => _discoverySpots;

  @visibleForTesting
  bool get showRecommendations => _showRecommendations;

  @visibleForTesting
  List<FogRecommendedSpot> get recommendedSpots => _recommendedSpots;

  StreamSubscription<OnCameraChangedParams>? _cameraSub;
  StreamSubscription<int>? _unlockedCountSub;
  StreamSubscription<int>? _passedCountSub;
  StreamSubscription<List<Pin>>? _pinsSub;
  Timer? _debounceTimer;

  final Map<String, NPolygonOverlay> _activeFogPolygons =
      <String, NPolygonOverlay>{};
  final Map<String, FogPolygonSpec> _activeFogSpecs =
      <String, FogPolygonSpec>{};
  final List<String> _activeSpecOrder = <String>[];
  String? _lastRenderSignature;

  final Map<String, NMarker> _activePinMarkers = <String, NMarker>{};
  final Map<String, NMarker> _activeDiscoveryMarkers = <String, NMarker>{};
  final Map<String, FogDiscoverySpot> _activeDiscoverySpots =
      <String, FogDiscoverySpot>{};
  final Map<String, NPolylineOverlay> _activeDiscoveryOutlines =
      <String, NPolylineOverlay>{};
  final Map<String, FogDiscoveryOutlineSpec> _activeDiscoveryOutlineSpecs =
      <String, FogDiscoveryOutlineSpec>{};
  final Map<String, NMarker> _activeRecommendedMarkers = <String, NMarker>{};
  final Map<String, FogRecommendedSpot> _activeRecommendedSpots =
      <String, FogRecommendedSpot>{};
  NMarker? _userLocationMarker;
  NOverlayImage? _pinIcon;
  NOverlayImage? _locationIcon;
  NOverlayImage? _headingIcon;
  NOverlayImage? _discoveryIcon;
  final Map<RecommendationTier, NOverlayImage> _recommendationIcons =
      <RecommendationTier, NOverlayImage>{};

  /// 마지막으로 방향을 잰 위치. 여기서 5m 넘게 움직이면 방향을 다시 잰다.
  ({double lat, double lng})? _headingFrom;

  List<({double lat, double lng})> _route =
      const <({double lat, double lng})>[];
  List<List<({double lat, double lng})>>? _routeSegments;
  final List<NPathOverlay> _routeOverlays = <NPathOverlay>[];
  final FogRegionGeometryCache _regionCache = FogRegionGeometryCache();

  Set<int> _unlockedHexCache = const <int>{};
  int? _unlockedCacheRes;

  bool _isRendering = false;
  bool _pendingRefresh = false;
  bool _disposed = false;

  /// 네이버 지도 준비 완료 시 스트림과 초기 오버레이를 연결한다.
  Future<void> attach(NaverMapController controller) async {
    if (_disposed) return;

    _cameraSub?.cancel();
    _cameraSub = controller.nowCameraPositionStream.listen((event) {
      final bool wasRecVisible =
          _showRecommendations &&
          zoomNotifier.value >= _config.minRecommendationZoom;
      zoomNotifier.value = event.position.zoom;
      bearingNotifier?.value = event.position.bearing;
      final bool isRecVisible =
          _showRecommendations &&
          zoomNotifier.value >= _config.minRecommendationZoom;
      if (wasRecVisible != isRecVisible) {
        unawaited(_syncRecommendedMarkers());
      }
      if (event.isIdle) {
        _viewportDirty = true;
        scheduleFogRefresh(delayMs: _config.cameraIdleDebounceMs);
      }
    });

    try {
      _pinIcon = await MapSymbols.pinImage();
      _headingIcon = await MapSymbols.locationImage(heading: true);
      _locationIcon = await MapSymbols.locationImage(heading: false);
    } catch (_) {
      // 그림을 못 만들면 네이버 기본 마커를 쓴다
    }
    try {
      _discoveryIcon = await MapSymbols.discoveryImage();
      for (final RecommendationTier tier in RecommendationTier.values) {
        _recommendationIcons[tier] = await MapSymbols.recommendationImage(tier);
      }
    } catch (_) {
      // 그림을 못 만들면 네이버 기본 마커를 쓴다
    }
    if (_disposed) return;

    // 그림보다 먼저 넣으면, 탐험 중에 다시 연 지도에서 내 위치 점이 크기 없이 만들어진다
    _mapController = controller;
    _viewportDirty = true;
    final ({double lat, double lng, double? zoom, double? bearing})? pending =
        _pendingCameraMove;
    _pendingCameraMove = null;
    if (pending != null) {
      await moveToLocation(
        pending.lat,
        pending.lng,
        zoom: pending.zoom,
        bearing: pending.bearing,
      );
    }
    _subscribeDataStreams();
    await _syncUserLocationMarker();
    await _syncRoute();
    await _syncDiscoveryMarkers();
    await _syncDiscoveryOutlines();
    await refreshFog();
    await _syncRecommendedMarkers();
  }

  void _subscribeDataStreams() {
    _unlockedCountSub?.cancel();
    _passedCountSub?.cancel();
    _pinsSub?.cancel();

    _unlockedCountSub = _dependencies.cellRepository
        .watchUnlockedCount(_sourceMode)
        .listen(
          (_) => scheduleFogRefresh(delayMs: _config.unlockBatchDebounceMs),
        );

    _passedCountSub = _dependencies.cellRepository
        .watchPassedCount(_sourceMode)
        .listen(
          (_) => scheduleFogRefresh(delayMs: _config.unlockBatchDebounceMs),
        );

    _pinsSub = _dependencies.pinRepository
        .watchActivePins(_sourceMode)
        .listen(_syncPinMarkers);
  }

  /// 모드(`REAL`/`DEMO`), 현위치, 보류 칸 목록 변경을 반영한다.
  void updateInputs({
    required DataSourceMode sourceMode,
    required double currentLat,
    required double currentLng,
    required Set<({double lat, double lng})> pendingPoints,
    required List<({double lat, double lng})> route,
    List<List<({double lat, double lng})>>? routeSegments,
    List<FogDiscoverySpot>? discoverySpots,
    bool? showRecommendations,
    List<FogRecommendedSpot>? recommendedSpots,
  }) {
    if (_disposed) return;

    final bool modeChanged = _sourceMode != sourceMode;
    final bool locationChanged =
        _currentLat != currentLat || _currentLng != currentLng;
    final bool pendingChanged = !_sameCoordSet(_pendingPoints, pendingPoints);
    final bool discoveryChanged =
        discoverySpots != null && !listEquals(_discoverySpots, discoverySpots);
    final bool showRecommendationsChanged =
        showRecommendations != null &&
        _showRecommendations != showRecommendations;
    final bool recommendedChanged =
        recommendedSpots != null &&
        !listEquals(_recommendedSpots, recommendedSpots);

    _sourceMode = sourceMode;
    _currentLat = currentLat;
    _currentLng = currentLng;
    _pendingPoints = pendingPoints;
    final bool routeChanged =
        _routeSignature(_route, _routeSegments) !=
        _routeSignature(route, routeSegments);
    _route = route;
    _routeSegments = routeSegments;
    if (discoveryChanged) {
      _discoverySpots = List<FogDiscoverySpot>.unmodifiable(discoverySpots);
    }
    if (showRecommendationsChanged) {
      _showRecommendations = showRecommendations;
    }
    if (recommendedChanged) {
      _recommendedSpots = List<FogRecommendedSpot>.unmodifiable(
        recommendedSpots,
      );
    }

    if (routeChanged) {
      unawaited(_syncRoute());
    }
    if (locationChanged) {
      unawaited(_syncUserLocationMarker());
    }
    if (discoveryChanged) {
      unawaited(_syncDiscoveryMarkers());
    }
    if (showRecommendationsChanged || recommendedChanged) {
      unawaited(_syncRecommendedMarkers());
    }
    if (modeChanged) {
      _subscribeDataStreams();
      scheduleFogRefresh(delayMs: 0);
    } else if (pendingChanged) {
      scheduleFogRefresh(delayMs: _config.unlockBatchDebounceMs);
    }
  }

  void scheduleFogRefresh({int? delayMs}) {
    if (_disposed || _mapController == null) return;
    _debounceTimer?.cancel();
    final int effectiveDelay = delayMs ?? _config.unlockBatchDebounceMs;
    if (effectiveDelay <= 0) {
      unawaited(refreshFog());
      return;
    }
    _debounceTimer = Timer(
      Duration(milliseconds: effectiveDelay),
      () => unawaited(refreshFog()),
    );
  }

  /// 설계 5-11 #9: 탭된 지점이 현재 화면 해금 영역 안인지 판정해 안개 아래 심볼 탭을 무시한다.
  bool isPointUnlocked(double lat, double lng) {
    final int? res = _unlockedCacheRes;
    if (res == null || _unlockedHexCache.isEmpty) {
      return false;
    }
    final int cellId = _geometry.cellAt(lat, lng, resolution: res);
    return _unlockedHexCache.contains(cellId);
  }

  Future<void> moveToLocation(
    double lat,
    double lng, {
    double? zoom,
    double? bearing,
  }) async {
    if (_disposed) return;
    final NaverMapController? controller = _mapController;
    if (controller == null) {
      _pendingCameraMove = (lat: lat, lng: lng, zoom: zoom, bearing: bearing);
      return;
    }
    _pendingCameraMove = null;
    await controller.updateCamera(
      NCameraUpdate.withParams(
        target: NLatLng(lat, lng),
        zoom: zoom,
        bearing: bearing,
      ),
    );
    if (zoom != null) {
      zoomNotifier.value = zoom;
      _viewportDirty = true;
      scheduleFogRefresh(delayMs: 0);
    }
  }

  void setPreviewMode(FogDevPreviewMode mode) {
    if (_disposed) return;
    if (previewModeNotifier.value != mode) {
      previewModeNotifier.value = mode;
    }
    scheduleFogRefresh(delayMs: 0);
  }

  void setShowCellBorders(bool show) {
    if (_disposed) return;
    if (showCellBordersNotifier.value != show) {
      showCellBordersNotifier.value = show;
    }
    scheduleFogRefresh(delayMs: 0);
  }

  void setSelectedDiscoverySpotId(String? spotId) {
    if (_disposed) return;
    if (selectedDiscoverySpotIdNotifier.value == spotId) return;
    selectedDiscoverySpotIdNotifier.value = spotId;
    unawaited(_syncDiscoveryOutlines());
  }

  Future<void> resetNorth() async {
    final NaverMapController? controller = _mapController;
    if (_disposed || controller == null) return;
    await controller.updateCamera(NCameraUpdate.withParams(bearing: 0));
  }

  /// 슬라이더 등 실시간 투명도 조정 시 재병합 없이 색상만 인플레이스로 교체한다.
  void applyLiveFogColors({
    required double mainOpacity,
    required double passedOpacity,
  }) {
    final Color nextMain = _config.layerColor(mainOpacity);
    final Color nextPassed = _config.layerColor(passedOpacity);

    for (final MapEntry<String, NPolygonOverlay> entry
        in _activeFogPolygons.entries) {
      final String id = entry.key;
      final FogPolygonSpec? prevSpec = _activeFogSpecs[id];
      if (prevSpec == null) continue;

      final Color? nextColor;
      if (id.startsWith('fog_main') || id.startsWith('fog_void_')) {
        nextColor = nextMain;
      } else if (id.startsWith('fog_passed_')) {
        nextColor = nextPassed;
      } else {
        nextColor = null;
      }
      if (nextColor == null || prevSpec.color == nextColor) continue;

      entry.value.setColor(nextColor);
      _activeFogSpecs[id] = prevSpec.copyWithColor(nextColor);
    }

    if (_activeSpecOrder.isNotEmpty) {
      _lastRenderSignature = _activeSpecOrder
          .map((id) => _activeFogSpecs[id]?.signature)
          .whereType<String>()
          .join(';;');
    }
  }

  /// 현재 카메라 범위와 DB 상태를 기준으로 안개 오버레이를 다시 계산·반영한다.
  Future<void> refreshFog() async {
    final NaverMapController? controller = _mapController;
    if (_disposed || controller == null) return;
    if (_isRendering) {
      _pendingRefresh = true;
      return;
    }
    _isRendering = true;

    try {
      do {
        _pendingRefresh = false;
        if (_disposed) break;

        final NLatLngBounds rawBounds = await controller.getContentBounds();
        final FogBounds rawViewportBounds = FogBounds(
          south: rawBounds.southWest.latitude,
          west: rawBounds.southWest.longitude,
          north: rawBounds.northEast.latitude,
          east: rawBounds.northEast.longitude,
        );
        _lastContentBounds = rawViewportBounds;
        final FogBounds viewportBounds = rawViewportBounds.expanded(
          _config.viewportExpandScale,
        );
        if (_viewportDirty) {
          _viewportDirty = false;
          onViewportBoundsChanged?.call(rawViewportBounds, zoomNotifier.value);
        }

        final FogZoomLevel zoomLevel = FogZoomLevel.fromZoom(
          zoomNotifier.value,
        );
        final FogDevPreviewMode previewMode = previewModeNotifier.value;
        final bool isShowcase = previewMode == FogDevPreviewMode.showcase;
        final bool isSampleFallback =
            !isShowcase &&
            zoomLevel.hexResolution == null &&
            _isSampleConquestDb;

        final ({
          List<FogPolygonSpec> specs,
          double mergeMs,
          int cellCount,
          int holeCount,
          int sourceRes10Count,
          int fullClearedCount,
          int partialClearedCount,
        })
        built = switch ((isShowcase, zoomLevel.hexResolution)) {
          (true, final int hexRes) => await _buildShowcaseHexFogSpecs(
            resolution: hexRes,
            viewportBounds: viewportBounds,
          ),
          (true, null) => _buildShowcaseRegionalFogSpecs(
            level: zoomLevel,
            viewportBounds: viewportBounds,
          ),
          (false, final int hexRes) => await _buildHexFogSpecs(
            resolution: hexRes,
            viewportBounds: viewportBounds,
          ),
          (false, null) when isSampleFallback => await _buildHexFogSpecs(
            resolution: 8,
            viewportBounds: viewportBounds,
          ),
          (false, null) => await _buildRegionalFogSpecs(
            level: zoomLevel == FogZoomLevel.sigungu
                ? RegionLevel.sigungu
                : RegionLevel.sido,
            viewportBounds: viewportBounds,
          ),
        };

        if (_disposed) break;
        await _applyDiff(controller, built.specs);
        await _syncDiscoveryOutlines();
        if (_showRecommendations || _activeRecommendedMarkers.isNotEmpty) {
          await _syncRecommendedMarkers();
        }

        statsNotifier.value = FogRenderStats(
          mergeMs: built.mergeMs,
          cellCount: built.cellCount,
          holeCount: built.holeCount,
          overlayCount: built.specs.length,
          zoomLevel: zoomLevel,
          sourceRes10Count: built.sourceRes10Count,
          fullClearedCount: built.fullClearedCount,
          partialClearedCount: built.partialClearedCount,
          isSampleRegionalFallback: isSampleFallback,
          previewMode: previewMode,
        );
      } while (_pendingRefresh && !_disposed);
    } finally {
      _isRendering = false;
    }
  }

  bool get _isSampleConquestDb =>
      (_dependencies.conquestAssetDb.getVersion() ?? '').startsWith('sample-');

  Future<
    ({
      List<FogPolygonSpec> specs,
      double mergeMs,
      int cellCount,
      int holeCount,
      int sourceRes10Count,
      int fullClearedCount,
      int partialClearedCount,
    })
  >
  _buildHexFogSpecs({
    required int resolution,
    required FogBounds viewportBounds,
  }) async {
    final DataSourceMode activeSource = _sourceMode;
    final GeoBbox dbBbox = GeoBbox(
      minLat: viewportBounds.south,
      maxLat: viewportBounds.north,
      minLng: viewportBounds.west,
      maxLng: viewportBounds.east,
    );

    final List<VisitedCell> visitedCells = await _dependencies.cellRepository
        .getUnlockedCellsInBbox(source: activeSource, bbox: dbBbox);
    final List<PassedCell> passedCells = await _dependencies.cellRepository
        .getAllPassedCells(activeSource);

    final List<FogGeoPoint> passedCenters = <FogGeoPoint>[];
    for (final PassedCell passed in passedCells) {
      try {
        final ({double lat, double lng}) center = _dependencies.cellResolver
            .center(passed.cellId);
        if (viewportBounds.contains(center.lat, center.lng)) {
          passedCenters.add(FogGeoPoint(center.lat, center.lng));
        }
      } catch (_) {
        // 잘못된 셀 ID는 건너뛴다.
      }
    }

    return _mergeHexPointsToSpecs(
      resolution: resolution,
      viewportBounds: viewportBounds,
      unlockedPoints: visitedCells.map(
        (c) => FogGeoPoint(c.centerLat, c.centerLng),
      ),
      passedCenters: passedCenters,
      expandPassedToRes10Cluster: resolution == 10,
      pendingPoints: _pendingPoints,
    );
  }

  Future<
    ({
      List<FogPolygonSpec> specs,
      double mergeMs,
      int cellCount,
      int holeCount,
      int sourceRes10Count,
      int fullClearedCount,
      int partialClearedCount,
    })
  >
  _buildShowcaseHexFogSpecs({
    required int resolution,
    required FogBounds viewportBounds,
  }) {
    final List<FogGeoPoint> unlockedPoints =
        FogDevPreview.sampleUnlockedPoints()
            .where((p) => viewportBounds.contains(p.lat, p.lng))
            .toList(growable: false);
    final List<FogGeoPoint> passedPoints = FogDevPreview.samplePassedPoints()
        .where((p) => viewportBounds.contains(p.lat, p.lng))
        .toList(growable: false);

    return _mergeHexPointsToSpecs(
      resolution: resolution,
      viewportBounds: viewportBounds,
      unlockedPoints: unlockedPoints,
      passedCenters: passedPoints,
      expandPassedToRes10Cluster: false,
      pendingPoints: FogDevPreview.samplePendingPoints(),
    );
  }

  ({
    List<FogPolygonSpec> specs,
    double mergeMs,
    int cellCount,
    int holeCount,
    int sourceRes10Count,
    int fullClearedCount,
    int partialClearedCount,
  })
  _buildShowcaseRegionalFogSpecs({
    required FogZoomLevel level,
    required FogBounds viewportBounds,
  }) {
    _unlockedHexCache = const <int>{};
    _unlockedCacheRes = null;

    final Stopwatch sw = Stopwatch()..start();
    final List<FogPolygonSpec> specs;
    if (!_isSampleConquestDb) {
      final RegionLevel regionLevel = level == FogZoomLevel.sigungu
          ? RegionLevel.sigungu
          : RegionLevel.sido;
      specs = FogRegionBuilder.build(
        assetDb: _dependencies.conquestAssetDb,
        level: regionLevel,
        viewportBounds: viewportBounds,
        config: _config,
        cache: _regionCache,
        opacityOverrides: FogDevPreview.showcaseRegionalOpacities(regionLevel),
        backgroundOuterRectCw: _geometry.koreaOuterRectCw(),
      );
    } else {
      specs = level == FogZoomLevel.sigungu
          ? FogDevPreview.buildSigunguPreviewSpecs(
              geometry: _geometry,
              config: _config,
            )
          : FogDevPreview.buildSidoPreviewSpecs(
              geometry: _geometry,
              config: _config,
            );
    }
    sw.stop();

    final int holeCount = specs.isNotEmpty && specs.first.id == 'fog_main'
        ? specs.first.holes.length
        : 0;

    return (
      specs: specs,
      mergeMs: sw.elapsedMicroseconds / 1000.0,
      cellCount: _isSampleConquestDb ? specs.length - 1 : specs.length,
      holeCount: holeCount,
      sourceRes10Count: 0,
      fullClearedCount: 0,
      partialClearedCount: 0,
    );
  }

  Future<
    ({
      List<FogPolygonSpec> specs,
      double mergeMs,
      int cellCount,
      int holeCount,
      int sourceRes10Count,
      int fullClearedCount,
      int partialClearedCount,
    })
  >
  _mergeHexPointsToSpecs({
    required int resolution,
    required FogBounds viewportBounds,
    required Iterable<FogGeoPoint> unlockedPoints,
    required Iterable<FogGeoPoint> passedCenters,
    required bool expandPassedToRes10Cluster,
    required Iterable<({double lat, double lng})> pendingPoints,
  }) async {
    // 1. 원본 res 10 해금 칸을 중복 제거한 뒤 현재 표시 해상도의 부모 칸별로 자식 개수를 집계한다.
    final Set<int> unlockedRes10 = <int>{};
    for (final FogGeoPoint pt in unlockedPoints) {
      unlockedRes10.add(_geometry.cellAt(pt.lat, pt.lng, resolution: 10));
    }
    final int sourceRes10Count = unlockedRes10.length;

    final Set<int> unlockedHexes;
    int fullClearedCount = 0;
    int partialClearedCount = 0;
    final Map<int, Set<int>> partialBuckets = <int, Set<int>>{
      0: <int>{},
      1: <int>{},
      2: <int>{},
    };

    if (resolution == 10) {
      unlockedHexes = unlockedRes10;
      fullClearedCount = unlockedHexes.length;
    } else {
      final Map<int, int> childCountByParent = <int, int>{};
      for (final int res10Cell in unlockedRes10) {
        final int parent = _geometry.parentCell(
          res10Cell,
          targetResolution: resolution,
        );
        childCountByParent[parent] = (childCountByParent[parent] ?? 0) + 1;
      }
      unlockedHexes = childCountByParent.keys.toSet();

      final int capacity = _geometry.expectedChildrenPerCell(resolution);
      for (final MapEntry<int, int> entry in childCountByParent.entries) {
        final double ratio = (entry.value / capacity).clamp(0.0, 1.0);
        final int bucket = FogRenderConfig.densityBucketForRatio(ratio);
        if (bucket == 3) {
          fullClearedCount++;
        } else {
          partialClearedCount++;
          partialBuckets[bucket]!.add(entry.key);
        }
      }
    }

    _unlockedHexCache = unlockedHexes;
    _unlockedCacheRes = resolution;

    // 2. 지나친 칸을 현재 표시 격자에 맞춰 전개하되, 이미 해금(부분 포함)된 칸은 제외한다.
    final Set<int> effectivePassedHexes = <int>{};
    for (final FogGeoPoint center in passedCenters) {
      if (expandPassedToRes10Cluster) {
        final int res9Cell = _geometry.cellAt(
          center.lat,
          center.lng,
          resolution: 9,
        );
        for (final int child in _geometry.childCells(
          res9Cell,
          childResolution: 10,
        )) {
          if (!unlockedHexes.contains(child)) {
            effectivePassedHexes.add(child);
          }
        }
      } else {
        final int centerCell = _geometry.cellAt(
          center.lat,
          center.lng,
          resolution: resolution,
        );
        if (!unlockedHexes.contains(centerCell)) {
          effectivePassedHexes.add(centerCell);
        }
      }
    }

    // 3. 한반도 메인 안개에 해금 ∪ 지나친 전체 구멍을 뚫는다.
    final Set<int> holeHexes = effectivePassedHexes.isEmpty
        ? unlockedHexes
        : <int>{...unlockedHexes, ...effectivePassedHexes};

    final List<List<FogGeoPoint>> holeRings = holeHexes
        .map((int c) => _geometry.cellRingCcw(c, resolution: resolution))
        .where((List<FogGeoPoint> ring) => ring.length >= 4)
        .toList(growable: false);

    final FogMergeResult mergeResult = holeRings.isEmpty
        ? const FogMergeResult(
            outerHoles: <List<FogGeoPoint>>[],
            voidPolygons: <FogVoidPolygon>[],
            mergedCellCount: 0,
            elapsedMicros: 0,
          )
        : await compute(
            mergeFogRingsIsolate,
            FogMergeRequest(rings: holeRings, viewportBounds: viewportBounds),
          );

    final List<FogPolygonSpec> specs = FogSoftEdge.mainFog(
      merge: mergeResult,
      outerRectCw: _geometry.koreaOuterRectCw(),
      config: _config,
    );

    double totalMergeMs = mergeResult.elapsedMillis;

    // 4. res 9/8에서 덜 찬 부모 칸은 농도 버킷별로 병합해 옅은 안개를 덮는다.
    for (final int bucket in <int>[0, 1, 2]) {
      final Set<int> bucketCells = partialBuckets[bucket]!;
      if (bucketCells.isEmpty) continue;

      final List<List<FogGeoPoint>> bucketRings = bucketCells
          .map((int c) => _geometry.cellRingCcw(c, resolution: resolution))
          .where((List<FogGeoPoint> ring) => ring.length >= 4)
          .toList(growable: false);
      final FogMergeResult bucketMerge = await compute(
        mergeFogRingsIsolate,
        FogMergeRequest(rings: bucketRings, viewportBounds: viewportBounds),
      );
      totalMergeMs += bucketMerge.elapsedMillis;

      specs.addAll(
        FogSoftEdge.lightFog(
          idPrefix: 'fog_density_b$bucket',
          merge: bucketMerge,
          opacity: _config.partialFogOpacityForBucket(bucket),
          zIndex: _config.fogGlobalZIndex,
          config: _config,
        ),
      );
    }

    // 5. 지나친 칸은 옅은 안개로 덮는다.
    if (effectivePassedHexes.isNotEmpty) {
      final List<List<FogGeoPoint>> passedRings = effectivePassedHexes
          .map((int c) => _geometry.cellRingCcw(c, resolution: resolution))
          .where((List<FogGeoPoint> ring) => ring.length >= 4)
          .toList(growable: false);
      final FogMergeResult passedMerge = await compute(
        mergeFogRingsIsolate,
        FogMergeRequest(rings: passedRings, viewportBounds: viewportBounds),
      );
      totalMergeMs += passedMerge.elapsedMillis;
      specs.addAll(
        FogSoftEdge.lightFog(
          idPrefix: 'fog_passed',
          merge: passedMerge,
          opacity: _config.passedFogOpacity,
          zIndex: _config.fogGlobalZIndex + 1,
          config: _config,
        ),
      );
    }

    // 6. 개발·검증용 개별 육각 칸 경계선 (해금·지나친 칸 각 최대 maxRenderedCellOutlines개)
    if (showCellBordersNotifier.value) {
      if (unlockedHexes.isNotEmpty) {
        final List<int> sortedCells = unlockedHexes.toList()..sort();
        final int limit = sortedCells.length > _config.maxRenderedCellOutlines
            ? _config.maxRenderedCellOutlines
            : sortedCells.length;
        final Color outlineColor = resolution == 10
            ? _config.cellOutlineColor
            : _config.parentOutlineColor;

        for (int i = 0; i < limit; i++) {
          final List<FogGeoPoint> ringCw = _geometry
              .cellRingCcw(sortedCells[i], resolution: resolution)
              .reversed
              .toList(growable: false);
          if (ringCw.length < 4) continue;
          specs.add(
            FogPolygonSpec(
              id: 'fog_grid_$i',
              coords: ringCw,
              color: const Color(0x00000000),
              outlineColor: outlineColor,
              outlineWidth: _config.cellOutlineWidth,
              zIndex: _config.cellOutlineGlobalZIndex,
            ),
          );
        }
      }

      if (effectivePassedHexes.isNotEmpty) {
        final List<int> sortedPassed = effectivePassedHexes.toList()..sort();
        final int passedLimit =
            sortedPassed.length > _config.maxRenderedCellOutlines
            ? _config.maxRenderedCellOutlines
            : sortedPassed.length;

        for (int i = 0; i < passedLimit; i++) {
          final List<FogGeoPoint> ringCw = _geometry
              .cellRingCcw(sortedPassed[i], resolution: resolution)
              .reversed
              .toList(growable: false);
          if (ringCw.length < 4) continue;
          specs.add(
            FogPolygonSpec(
              id: 'fog_passed_grid_$i',
              coords: ringCw,
              color: const Color(0x00000000),
              outlineColor: _config.passedOutlineColor,
              outlineWidth: _config.cellOutlineWidth,
              zIndex: _config.cellOutlineGlobalZIndex,
            ),
          );
        }
      }
    }

    // 7. 설계 5-5: 보류 칸("해금 확인 중")은 검은 안개를 유지한 채 amber 테두리만 그린다.
    final Set<int> pendingHexes = <int>{};
    for (final ({double lat, double lng}) pt in pendingPoints) {
      final int cellId = _geometry.cellAt(
        pt.lat,
        pt.lng,
        resolution: resolution,
      );
      if (!unlockedHexes.contains(cellId)) {
        pendingHexes.add(cellId);
      }
    }
    int pendingIdx = 0;
    for (final int cellId in pendingHexes) {
      final List<FogGeoPoint> ringCw = _geometry
          .cellRingCcw(cellId, resolution: resolution)
          .reversed
          .toList(growable: false);
      if (ringCw.length < 4) continue;
      specs.add(
        FogPolygonSpec(
          id: 'fog_pending_${pendingIdx++}',
          coords: ringCw,
          color: _config.pendingFillColor,
          outlineColor: _config.pendingOutlineColor,
          outlineWidth: _config.pendingOutlineWidth,
          zIndex: _config.pendingGlobalZIndex,
        ),
      );
    }

    return (
      specs: specs,
      mergeMs: totalMergeMs,
      cellCount: unlockedHexes.length,
      holeCount: mergeResult.outerHoles.length,
      sourceRes10Count: sourceRes10Count,
      fullClearedCount: fullClearedCount,
      partialClearedCount: partialClearedCount,
    );
  }

  Future<
    ({
      List<FogPolygonSpec> specs,
      double mergeMs,
      int cellCount,
      int holeCount,
      int sourceRes10Count,
      int fullClearedCount,
      int partialClearedCount,
    })
  >
  _buildRegionalFogSpecs({
    required RegionLevel level,
    required FogBounds viewportBounds,
  }) async {
    _unlockedHexCache = const <int>{};
    _unlockedCacheRes = null;

    final Stopwatch sw = Stopwatch()..start();
    final ConquestSummary summary = await _dependencies.conquestService
        .getConquestSummary(_sourceMode);
    final List<FogPolygonSpec> specs = FogRegionBuilder.build(
      assetDb: _dependencies.conquestAssetDb,
      summary: summary,
      level: level,
      viewportBounds: viewportBounds,
      config: _config,
      cache: _regionCache,
      backgroundOuterRectCw: _geometry.koreaOuterRectCw(),
    );
    sw.stop();

    final int holeCount = specs.isNotEmpty && specs.first.id == 'fog_main'
        ? specs.first.holes.length
        : 0;

    return (
      specs: specs,
      mergeMs: sw.elapsedMicroseconds / 1000.0,
      cellCount: specs.length,
      holeCount: holeCount,
      sourceRes10Count: 0,
      fullClearedCount: 0,
      partialClearedCount: 0,
    );
  }

  Future<void> _applyDiff(
    NaverMapController controller,
    List<FogPolygonSpec> specs,
  ) async {
    final String nextRenderSignature = FogOverlayDiffer.buildCombinedSignature(
      specs,
    );
    if (nextRenderSignature == _lastRenderSignature &&
        _activeFogPolygons.length == specs.length) {
      return;
    }

    final FogOverlayDiff diff = FogOverlayDiffer.diff(
      activeSpecs: _activeFogSpecs,
      nextSpecs: specs,
    );

    for (final FogPolygonUpdate update in diff.updates) {
      final FogPolygonSpec spec = update.spec;
      final NPolygonOverlay? existing = _activeFogPolygons[spec.id];
      if (existing == null) continue;

      if (update.coordsChanged) {
        existing.setCoords(_toNLatLngs(spec.coords));
      }
      if (update.holesChanged) {
        existing.setHoles(spec.holes.map(_toNLatLngs).toList(growable: false));
      }
      if (update.colorChanged) {
        existing.setColor(spec.color);
      }
      if (update.outlineColorChanged) {
        existing.setOutlineColor(spec.outlineColor);
      }
      if (update.outlineWidthChanged) {
        existing.setOutlineWidth(spec.outlineWidth);
      }
      if (update.zIndexChanged) {
        existing.setGlobalZIndex(spec.zIndex);
      }
      _activeFogSpecs[spec.id] = spec;
    }

    if (diff.toAdd.isNotEmpty) {
      final Set<NAddableOverlay> overlaysToAdd = <NAddableOverlay>{};
      for (final FogPolygonSpec spec in diff.toAdd) {
        final NPolygonOverlay overlay = NPolygonOverlay(
          id: spec.id,
          coords: _toNLatLngs(spec.coords),
          holes: spec.holes.map(_toNLatLngs).toList(growable: false),
          color: spec.color,
          outlineColor: spec.outlineColor,
          outlineWidth: spec.outlineWidth,
        )..setGlobalZIndex(spec.zIndex);
        overlaysToAdd.add(overlay);
        _activeFogPolygons[spec.id] = overlay;
        _activeFogSpecs[spec.id] = spec;
      }
      await controller.addOverlayAll(overlaysToAdd);
    }

    for (final String staleId in diff.staleIds) {
      final NPolygonOverlay? stale = _activeFogPolygons.remove(staleId);
      _activeFogSpecs.remove(staleId);
      if (stale != null) {
        await controller.deleteOverlay(stale.info);
      }
    }

    _activeSpecOrder
      ..clear()
      ..addAll(specs.map((s) => s.id));
    _lastRenderSignature = nextRenderSignature;
  }

  Future<void> _syncUserLocationMarker() async {
    final NaverMapController? controller = _mapController;
    if (_disposed || controller == null) return;

    final NLatLng pos = NLatLng(_currentLat, _currentLng);
    final NMarker? existing = _userLocationMarker;
    if (existing != null) {
      existing.setPosition(pos);
      _updateHeading(existing);
      return;
    }

    final NMarker marker = NMarker(
      id: 'fog_user_location',
      position: pos,
      icon: _locationIcon,
      size: _locationIcon == null ? NMarker.autoSize : MapSymbols.locationSize,
      anchor: _locationIcon == null
          ? NMarker.defaultAnchor
          : NPoint.relativeCenter,
      isFlat: true, // 지도를 돌리면 진행 방향도 같이 돈다
      isForceShowIcon: true,
    )..setGlobalZIndex(_config.userLocationGlobalZIndex);
    _userLocationMarker = marker;
    _headingFrom = (lat: _currentLat, lng: _currentLng);
    await controller.addOverlay(marker);
  }

  /// 나침반 센서는 쓰지 않고, 실제로 움직인 방향을 보여 준다.
  void _updateHeading(NMarker marker) {
    final ({double lat, double lng})? from = _headingFrom;
    final NOverlayImage? icon = _headingIcon;
    if (from == null || icon == null) return;
    if (distanceM(from.lat, from.lng, _currentLat, _currentLng) < 5) return;
    final double dx =
        (_currentLng - from.lng) * math.cos(_currentLat * math.pi / 180);
    marker
      ..setIcon(icon)
      ..setAngle(math.atan2(dx, _currentLat - from.lat) * 180 / math.pi % 360);
    _headingFrom = (lat: _currentLat, lng: _currentLng);
  }

  /// 이번 탐험에서 걸은 경로를 구간별 선으로 그린다. 탐험이 끝나면 지운다.
  Future<void> _syncRoute() async {
    final NaverMapController? controller = _mapController;
    if (_disposed || controller == null) return;

    final List<List<({double lat, double lng})>> rawSegments =
        _routeSegments ?? <List<({double lat, double lng})>>[_route];
    final List<List<NLatLng>> drawable = <List<NLatLng>>[
      for (final List<({double lat, double lng})> segment in rawSegments)
        if (segment.length >= 2)
          <NLatLng>[
            for (final ({double lat, double lng}) p in segment)
              NLatLng(p.lat, p.lng),
          ],
    ];

    final Set<NAddableOverlay> toAdd = <NAddableOverlay>{};
    for (int i = 0; i < drawable.length; i++) {
      final List<NLatLng> coords = drawable[i];
      if (i < _routeOverlays.length) {
        _routeOverlays[i].setCoords(coords);
      } else {
        final NPathOverlay path = NPathOverlay(
          id: 'fog_session_route_$i',
          coords: coords,
          width: 5,
          color: AppColors.lime,
          outlineColor: AppColors.onAccent,
          outlineWidth: 2,
        )..setGlobalZIndex(_config.routeGlobalZIndex);
        _routeOverlays.add(path);
        toAdd.add(path);
      }
    }
    if (toAdd.isNotEmpty) {
      await controller.addOverlayAll(toAdd);
    }
    while (_routeOverlays.length > drawable.length) {
      final NPathOverlay stale = _routeOverlays.removeLast();
      await controller.deleteOverlay(stale.info);
    }
  }

  static (int, int, ({double lat, double lng})?) _routeSignature(
    List<({double lat, double lng})> route,
    List<List<({double lat, double lng})>>? routeSegments,
  ) {
    final List<List<({double lat, double lng})>> segments =
        routeSegments ?? <List<({double lat, double lng})>>[route];
    int total = 0;
    ({double lat, double lng})? last;
    for (final List<({double lat, double lng})> seg in segments) {
      total += seg.length;
      if (seg.isNotEmpty) last = seg.last;
    }
    return (segments.length, total, last);
  }

  Future<void> _syncPinMarkers(List<Pin> pins) async {
    final NaverMapController? controller = _mapController;
    if (_disposed || controller == null) return;

    final Set<String> desiredIds = <String>{};
    final Set<NAddableOverlay> toAdd = <NAddableOverlay>{};

    for (final Pin pin in pins) {
      final String markerId = 'pin_${pin.id}';
      desiredIds.add(markerId);
      final String captionText =
          (pin.placeName != null && pin.placeName!.trim().isNotEmpty)
          ? pin.placeName!.trim()
          : '보물 핀';

      final NMarker? existing = _activePinMarkers[markerId];
      if (existing != null) {
        final NLatLng nextPos = NLatLng(pin.lat, pin.lng);
        if (existing.position != nextPos) {
          existing.setPosition(nextPos);
        }
        if (existing.caption?.text != captionText) {
          existing.setCaption(
            NOverlayCaption(
              text: captionText,
              color: AppColors.paper,
              haloColor: AppColors.onAccent,
              textSize: 12,
            ),
          );
        }
      } else {
        final NMarker marker = NMarker(
          id: markerId,
          position: NLatLng(pin.lat, pin.lng),
          icon: _pinIcon,
          size: _pinIcon == null ? NMarker.autoSize : MapSymbols.pinSize,
          anchor: _pinIcon == null
              ? NMarker.defaultAnchor
              : MapSymbols.pinAnchor,
          caption: NOverlayCaption(
            text: captionText,
            color: AppColors.paper,
            haloColor: AppColors.onAccent,
            textSize: 12,
          ),
        )..setGlobalZIndex(_config.pinGlobalZIndex);
        if (onPinTapped != null) {
          marker.setOnTapListener((_) => onPinTapped!(pin.id));
        }
        _activePinMarkers[markerId] = marker;
        toAdd.add(marker);
      }
    }

    if (toAdd.isNotEmpty) {
      await controller.addOverlayAll(toAdd);
    }

    final List<String> staleIds = _activePinMarkers.keys
        .where((id) => !desiredIds.contains(id))
        .toList(growable: false);
    for (final String staleId in staleIds) {
      final NMarker? stale = _activePinMarkers.remove(staleId);
      if (stale != null) {
        await controller.deleteOverlay(stale.info);
      }
    }
  }

  /// 패시브 모드 발견 스팟 마커를 안개 위에 인플레이스로 동기화한다.
  Future<void> _syncDiscoveryMarkers() async {
    final NaverMapController? controller = _mapController;
    if (_disposed || controller == null) return;

    final List<FogDiscoverySpot> visible =
        FogSpotOverlayPlanner.visibleDiscoverySpots(_discoverySpots);
    final FogSpotMarkerDiff<FogDiscoverySpot> diff =
        FogSpotOverlayPlanner.diff<FogDiscoverySpot>(
          activeByMarkerId: _activeDiscoverySpots,
          nextItems: visible,
          markerIdOf: (FogDiscoverySpot spot) =>
              FogSpotOverlayPlanner.discoveryMarkerId(spot.id),
        );
    if (diff.isEmpty) return;

    for (final FogDiscoverySpot spot in diff.toUpdate) {
      final String markerId = FogSpotOverlayPlanner.discoveryMarkerId(spot.id);
      final NMarker? existing = _activeDiscoveryMarkers[markerId];
      if (existing != null) {
        final NLatLng nextPos = NLatLng(spot.lat, spot.lng);
        if (existing.position != nextPos) {
          existing.setPosition(nextPos);
        }
        if (existing.caption?.text != spot.captionText) {
          existing.setCaption(
            NOverlayCaption(
              text: spot.captionText,
              color: AppColors.paper,
              haloColor: AppColors.onAccent,
              textSize: 11,
            ),
          );
        }
      }
      _activeDiscoverySpots[markerId] = spot;
    }

    if (diff.toAdd.isNotEmpty) {
      final Set<NAddableOverlay> toAdd = <NAddableOverlay>{};
      for (final FogDiscoverySpot spot in diff.toAdd) {
        final String markerId = FogSpotOverlayPlanner.discoveryMarkerId(
          spot.id,
        );
        final NMarker marker = NMarker(
          id: markerId,
          position: NLatLng(spot.lat, spot.lng),
          icon: _discoveryIcon,
          size: _discoveryIcon == null
              ? NMarker.autoSize
              : MapSymbols.discoverySize,
          anchor: _discoveryIcon == null
              ? NMarker.defaultAnchor
              : MapSymbols.discoveryAnchor,
          caption: NOverlayCaption(
            text: spot.captionText,
            color: AppColors.paper,
            haloColor: AppColors.onAccent,
            textSize: 11,
          ),
        )..setGlobalZIndex(_config.discoveryGlobalZIndex);
        if (onDiscoverySpotTapped != null) {
          marker.setOnTapListener((_) {
            final FogDiscoverySpot? latest = _activeDiscoverySpots[markerId];
            if (latest != null) {
              onDiscoverySpotTapped?.call(latest);
            }
          });
        }
        _activeDiscoveryMarkers[markerId] = marker;
        _activeDiscoverySpots[markerId] = spot;
        toAdd.add(marker);
      }
      await controller.addOverlayAll(toAdd);
    }

    for (final String staleId in diff.staleIds) {
      _activeDiscoverySpots.remove(staleId);
      final NMarker? stale = _activeDiscoveryMarkers.remove(staleId);
      if (stale != null) {
        await controller.deleteOverlay(stale.info);
      }
    }

    await _syncDiscoveryOutlines();
  }

  /// 패시브 발견 동네의 행정동 경계를 옅은 점선으로 스케치하고,
  /// 발견 마커 탭으로 선택된 동네만 선명하게 강조한다.
  Future<void> _syncDiscoveryOutlines() async {
    final NaverMapController? controller = _mapController;
    if (_disposed || controller == null) return;

    final List<FogDiscoveryOutlineSpec> nextSpecs;
    if (_discoverySpots.isEmpty) {
      if (_activeDiscoveryOutlines.isEmpty) return;
      nextSpecs = const <FogDiscoveryOutlineSpec>[];
    } else {
      final Map<String, int> unlockedByDong = await _dependencies.cellRepository
          .countReachableUnlockedByDong(_sourceMode);
      if (_disposed) return;
      nextSpecs = FogDiscoveryOutlineBuilder.build(
        spots: _discoverySpots,
        assetDb: _dependencies.conquestAssetDb,
        unlockedCountByDong: unlockedByDong,
        selectedSpotId: selectedDiscoverySpotIdNotifier.value,
      );
    }

    final FogSpotMarkerDiff<FogDiscoveryOutlineSpec> diff =
        FogSpotOverlayPlanner.diff<FogDiscoveryOutlineSpec>(
          activeByMarkerId: _activeDiscoveryOutlineSpecs,
          nextItems: nextSpecs,
          markerIdOf: (FogDiscoveryOutlineSpec spec) => spec.id,
        );
    if (diff.isEmpty) return;

    for (final FogDiscoveryOutlineSpec spec in diff.toUpdate) {
      final FogDiscoveryOutlineSpec? prev =
          _activeDiscoveryOutlineSpecs[spec.id];
      final NPolylineOverlay? existing = _activeDiscoveryOutlines[spec.id];
      if (existing != null) {
        if (prev == null || !listEquals(prev.points, spec.points)) {
          existing.setCoords(_toNLatLngs(spec.points));
        }
        if (prev == null || prev.selected != spec.selected) {
          existing
            ..setColor(_discoveryOutlineColor(spec.selected))
            ..setWidth(_discoveryOutlineWidth(spec.selected))
            ..setPattern(_discoveryOutlinePattern(spec.selected))
            ..setZIndex(spec.selected ? 10 : 0);
        }
      }
      _activeDiscoveryOutlineSpecs[spec.id] = spec;
    }

    if (diff.toAdd.isNotEmpty) {
      final Set<NAddableOverlay> toAdd = <NAddableOverlay>{};
      for (final FogDiscoveryOutlineSpec spec in diff.toAdd) {
        final NPolylineOverlay overlay =
            NPolylineOverlay(
                id: spec.id,
                coords: _toNLatLngs(spec.points),
                color: _discoveryOutlineColor(spec.selected),
                width: _discoveryOutlineWidth(spec.selected),
                lineCap: NLineCap.round,
                lineJoin: NLineJoin.round,
                pattern: _discoveryOutlinePattern(spec.selected),
              )
              ..setZIndex(spec.selected ? 10 : 0)
              ..setMinZoom(kMinDiscoveryOutlineZoom)
              ..setGlobalZIndex(_config.discoveryOutlineGlobalZIndex);
        _activeDiscoveryOutlines[spec.id] = overlay;
        _activeDiscoveryOutlineSpecs[spec.id] = spec;
        toAdd.add(overlay);
      }
      await controller.addOverlayAll(toAdd);
    }

    for (final String staleId in diff.staleIds) {
      _activeDiscoveryOutlineSpecs.remove(staleId);
      final NPolylineOverlay? stale = _activeDiscoveryOutlines.remove(staleId);
      if (stale != null) {
        await controller.deleteOverlay(stale.info);
      }
    }
  }

  static Color _discoveryOutlineColor(bool selected) =>
      selected ? AppColors.lime : AppColors.paper.withValues(alpha: 0.30);

  static double _discoveryOutlineWidth(bool selected) => selected ? 2.6 : 1.6;

  static List<int> _discoveryOutlinePattern(bool selected) =>
      selected ? const <int>[8, 4] : const <int>[6, 5];

  /// `[추천 보기]` ON 및 `Z ≥ 13` Viewport BBox 내 추천 스팟 마커를 동기화한다.
  Future<void> _syncRecommendedMarkers() async {
    final NaverMapController? controller = _mapController;
    if (_disposed || controller == null) return;

    final List<FogRecommendedSpot> visible =
        FogSpotOverlayPlanner.visibleRecommendedSpots(
          spots: _recommendedSpots,
          showRecommendations: _showRecommendations,
          zoom: zoomNotifier.value,
          minZoom: _config.minRecommendationZoom,
          viewportBounds: _lastContentBounds,
        );
    final FogSpotMarkerDiff<FogRecommendedSpot> diff =
        FogSpotOverlayPlanner.diff<FogRecommendedSpot>(
          activeByMarkerId: _activeRecommendedSpots,
          nextItems: visible,
          markerIdOf: (FogRecommendedSpot spot) =>
              FogSpotOverlayPlanner.recommendationMarkerId(spot.id),
        );
    if (diff.isEmpty) return;

    for (final FogRecommendedSpot spot in diff.toUpdate) {
      final String markerId = FogSpotOverlayPlanner.recommendationMarkerId(
        spot.id,
      );
      final FogRecommendedSpot? prev = _activeRecommendedSpots[markerId];
      final NMarker? existing = _activeRecommendedMarkers[markerId];
      if (existing != null) {
        final NLatLng nextPos = NLatLng(spot.lat, spot.lng);
        if (existing.position != nextPos) {
          existing.setPosition(nextPos);
        }
        if (existing.caption?.text != spot.captionText) {
          existing.setCaption(
            NOverlayCaption(
              text: spot.captionText,
              color: AppColors.paper,
              haloColor: AppColors.onAccent,
              textSize: 12,
            ),
          );
        }
        if (prev != null && prev.tier != spot.tier) {
          final NOverlayImage? nextIcon = _recommendationIcons[spot.tier];
          if (nextIcon != null) {
            existing.setIcon(nextIcon);
          }
        }
      }
      _activeRecommendedSpots[markerId] = spot;
    }

    if (diff.toAdd.isNotEmpty) {
      final Set<NAddableOverlay> toAdd = <NAddableOverlay>{};
      for (final FogRecommendedSpot spot in diff.toAdd) {
        final String markerId = FogSpotOverlayPlanner.recommendationMarkerId(
          spot.id,
        );
        final NOverlayImage? icon = _recommendationIcons[spot.tier];
        final NMarker marker = NMarker(
          id: markerId,
          position: NLatLng(spot.lat, spot.lng),
          icon: icon,
          size: icon == null ? NMarker.autoSize : MapSymbols.recommendationSize,
          anchor: icon == null
              ? NMarker.defaultAnchor
              : MapSymbols.recommendationAnchor,
          caption: NOverlayCaption(
            text: spot.captionText,
            color: AppColors.paper,
            haloColor: AppColors.onAccent,
            textSize: 12,
          ),
        )..setGlobalZIndex(_config.recommendationGlobalZIndex);
        if (onRecommendedSpotTapped != null) {
          marker.setOnTapListener((_) {
            final FogRecommendedSpot? latest =
                _activeRecommendedSpots[markerId];
            if (latest != null) {
              onRecommendedSpotTapped?.call(latest);
            }
          });
        }
        _activeRecommendedMarkers[markerId] = marker;
        _activeRecommendedSpots[markerId] = spot;
        toAdd.add(marker);
      }
      await controller.addOverlayAll(toAdd);
    }

    for (final String staleId in diff.staleIds) {
      _activeRecommendedSpots.remove(staleId);
      final NMarker? stale = _activeRecommendedMarkers.remove(staleId);
      if (stale != null) {
        await controller.deleteOverlay(stale.info);
      }
    }
  }

  static List<NLatLng> _toNLatLngs(List<FogGeoPoint> points) {
    return points.map((p) => NLatLng(p.lat, p.lng)).toList(growable: false);
  }

  static bool _sameCoordSet(
    Set<({double lat, double lng})> a,
    Set<({double lat, double lng})> b,
  ) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    return a.containsAll(b);
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _debounceTimer?.cancel();
    _cameraSub?.cancel();
    _unlockedCountSub?.cancel();
    _passedCountSub?.cancel();
    _pinsSub?.cancel();
    _regionCache.clear();
    if (_ownsZoomNotifier) {
      zoomNotifier.dispose();
    }
    if (_ownsStatsNotifier) {
      statsNotifier.dispose();
    }
    if (_ownsPreviewModeNotifier) {
      previewModeNotifier.dispose();
    }
    if (_ownsShowCellBordersNotifier) {
      showCellBordersNotifier.dispose();
    }
    if (_ownsSelectedDiscoverySpotIdNotifier) {
      selectedDiscoverySpotIdNotifier.dispose();
    }
    _mapController = null;
  }
}

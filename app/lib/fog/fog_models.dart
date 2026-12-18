/// 위경도 좌표 (순수 Dart 모델 — 백그라운드 Isolate에서 바로 실행 가능).
final class FogGeoPoint {
  const FogGeoPoint(this.lat, this.lng);

  final double lat;
  final double lng;

  /// 1e-6도(약 0.11m) 단위 정수 키로 변환해 부동소수점 오차 없는 변 상쇄에 사용한다.
  int get latMicro => (lat * 1000000).round();
  int get lngMicro => (lng * 1000000).round();

  @override
  bool operator ==(Object other) =>
      other is FogGeoPoint &&
      latMicro == other.latMicro &&
      lngMicro == other.lngMicro;

  @override
  int get hashCode => Object.hash(latMicro, lngMicro);

  @override
  String toString() => 'FogGeoPoint($lat, $lng)';
}

/// 화면 또는 지역 경계 사각형(BBox).
final class FogBounds {
  const FogBounds({
    required this.south,
    required this.west,
    required this.north,
    required this.east,
  });

  final double south;
  final double west;
  final double north;
  final double east;

  /// 중심 기준 [scale]배(예: 1.5배)로 확장한 영역을 반환한다.
  FogBounds expanded(double scale) {
    final double latSpan = (north - south) * scale / 2.0;
    final double lngSpan = (east - west) * scale / 2.0;
    final double centerLat = (north + south) / 2.0;
    final double centerLng = (east + west) / 2.0;
    return FogBounds(
      south: centerLat - latSpan,
      west: centerLng - lngSpan,
      north: centerLat + latSpan,
      east: centerLng + lngSpan,
    );
  }

  bool contains(double lat, double lng) =>
      lat >= south && lat <= north && lng >= west && lng <= east;

  bool intersects(FogBounds other) =>
      !(maxLat < other.south ||
          south > other.maxLat ||
          east < other.west ||
          west > other.east);

  double get maxLat => north;
}

/// 설계 5-5: 지도 확대 단계에 따른 안개 표시 해상도/단위 (1.5단계 간격: Z15 / 13.5 / 12 / 10.5).
enum FogZoomLevel {
  res10(hexResolution: 10, label: 'res10 (76m)', zoomRangeLabel: 'Z15+'),
  res9(hexResolution: 9, label: 'res9 (152m)', zoomRangeLabel: 'Z13.5~14.9'),
  res8(hexResolution: 8, label: 'res8 (456m)', zoomRangeLabel: 'Z12~13.4'),
  sigungu(hexResolution: null, label: '시·군·구', zoomRangeLabel: 'Z10.5~11.9'),
  sido(hexResolution: null, label: '시·도', zoomRangeLabel: 'Z<10.5');

  const FogZoomLevel({
    required this.hexResolution,
    required this.label,
    required this.zoomRangeLabel,
  });

  /// 육각 칸 단위 단계면 H3 해상도(10/9/8), 광역 단계면 `null`.
  final int? hexResolution;

  /// 디버그 HUD용 표시 단위 이름.
  final String label;

  /// 디버그 HUD용 줌 구간 설명.
  final String zoomRangeLabel;

  static FogZoomLevel fromZoom(double zoom) {
    if (zoom >= 15.0) return FogZoomLevel.res10;
    if (zoom >= 13.5) return FogZoomLevel.res9;
    if (zoom >= 12.0) return FogZoomLevel.res8;
    if (zoom >= 10.5) return FogZoomLevel.sigungu;
    return FogZoomLevel.sido;
  }
}

// shortcut: 개발 검증용 프리뷰 모드. 전국 conquest.db 검증 완료 후 제거
enum FogDevPreviewMode {
  live('실데이터'),
  showcase('전체체험');

  const FogDevPreviewMode(this.label);

  final String label;
}

/// 도넛 형태 해금 영역 내부의 미방문 빈틈 폴리곤과 내부 해금 섬 목록.
final class FogVoidPolygon {
  const FogVoidPolygon({required this.coords, required this.islandHoles});

  /// 시계 방향(CW) 닫힌 고리.
  final List<FogGeoPoint> coords;

  /// 빈틈 내부의 해금 섬 구멍 목록 (반시계 방향 CCW, 닫힌 고리).
  final List<List<FogGeoPoint>> islandHoles;
}

/// 공유 변 상쇄 기반 역안개 병합 결과.
final class FogMergeResult {
  const FogMergeResult({
    required this.outerHoles,
    required this.voidPolygons,
    required this.mergedCellCount,
    required this.elapsedMicros,
  });

  /// 한반도 고정 사각형 검은 안개의 구멍 목록 (반시계 방향 CCW, 닫힌 고리).
  final List<List<FogGeoPoint>> outerHoles;

  /// 해금 영역 내부의 미방문 빈틈 폴리곤 목록 (CW 외곽 + CCW 섬 구멍).
  final List<FogVoidPolygon> voidPolygons;

  /// 실제 병합에 포함된 칸 수 (화면 BBox 컬링 후).
  final int mergedCellCount;

  /// 병합 알고리즘 소요 시간 (마이크로초).
  final int elapsedMicros;

  double get elapsedMillis => elapsedMicros / 1000.0;
}

/// Isolate(`compute`) 전달용 병합 요청 모델.
final class FogMergeRequest {
  const FogMergeRequest({required this.rings, this.viewportBounds});

  final List<List<FogGeoPoint>> rings;
  final FogBounds? viewportBounds;
}

/// 안개 렌더링 상태 통계 (디버그·모니터링용).
final class FogRenderStats {
  const FogRenderStats({
    required this.mergeMs,
    required this.cellCount,
    required this.holeCount,
    required this.overlayCount,
    required this.zoomLevel,
    this.sourceRes10Count = 0,
    this.fullClearedCount = 0,
    this.partialClearedCount = 0,
    this.isSampleRegionalFallback = false,
    this.previewMode = FogDevPreviewMode.live,
  });

  static const FogRenderStats initial = FogRenderStats(
    mergeMs: 0.0,
    cellCount: 0,
    holeCount: 0,
    overlayCount: 0,
    zoomLevel: FogZoomLevel.res10,
    sourceRes10Count: 0,
    fullClearedCount: 0,
    partialClearedCount: 0,
    isSampleRegionalFallback: false,
    previewMode: FogDevPreviewMode.live,
  );

  final double mergeMs;
  final int cellCount;
  final int holeCount;
  final int overlayCount;
  final FogZoomLevel zoomLevel;
  final int sourceRes10Count;
  final int fullClearedCount;
  final int partialClearedCount;
  final bool isSampleRegionalFallback;
  final FogDevPreviewMode previewMode;
}

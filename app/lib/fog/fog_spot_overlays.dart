import 'fog_models.dart';
import 'map_symbols.dart';

/// 추천 스팟 마커 표시를 허용하는 최소 지도 줌 레벨 (`Z ≥ 13`).
const double kMinRecommendationZoom = 13.0;

/// 패시브 모드에서 발견한 미해금 스팟(안개 위 전용 마커) 표시 모델.
final class FogDiscoverySpot {
  const FogDiscoverySpot({
    required this.id,
    required this.lat,
    required this.lng,
    required this.dongName,
    this.discoveredAtMs,
    this.title,
  });

  final String id;
  final double lat;
  final double lng;
  final String dongName;
  final int? discoveredAtMs;
  final String? title;

  FogGeoPoint get position => FogGeoPoint(lat, lng);

  String get captionText {
    final String? trimmedTitle = title?.trim();
    if (trimmedTitle != null && trimmedTitle.isNotEmpty) {
      return trimmedTitle;
    }
    final String trimmedDong = dongName.trim();
    if (trimmedDong.isNotEmpty) {
      return trimmedDong;
    }
    return '발견한 곳';
  }

  FogDiscoverySpot copyWith({
    String? id,
    double? lat,
    double? lng,
    String? dongName,
    int? discoveredAtMs,
    String? title,
  }) {
    return FogDiscoverySpot(
      id: id ?? this.id,
      lat: lat ?? this.lat,
      lng: lng ?? this.lng,
      dongName: dongName ?? this.dongName,
      discoveredAtMs: discoveredAtMs ?? this.discoveredAtMs,
      title: title ?? this.title,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is FogDiscoverySpot &&
          id == other.id &&
          position == other.position &&
          dongName == other.dongName &&
          discoveredAtMs == other.discoveredAtMs &&
          title == other.title;

  @override
  int get hashCode =>
      Object.hash(id, position, dongName, discoveredAtMs, title);
}

/// `[추천 보기]` ON 상태에서 `Z ≥ 13` Viewport BBox에 표시하는 추천 스팟 모델.
final class FogRecommendedSpot {
  FogRecommendedSpot({
    required this.id,
    required this.lat,
    required this.lng,
    required this.placeName,
    required this.pinCount,
    RecommendationTier? tier,
    this.dongName,
  }) : tier = tier ?? RecommendationTier.fromPinCount(pinCount);

  final String id;
  final double lat;
  final double lng;
  final String placeName;
  final int pinCount;
  final RecommendationTier tier;
  final String? dongName;

  FogGeoPoint get position => FogGeoPoint(lat, lng);

  String get captionText {
    final String trimmedPlace = placeName.trim();
    if (trimmedPlace.isNotEmpty) {
      return trimmedPlace;
    }
    return tier.label;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is FogRecommendedSpot &&
          id == other.id &&
          position == other.position &&
          placeName == other.placeName &&
          pinCount == other.pinCount &&
          tier == other.tier &&
          dongName == other.dongName;

  @override
  int get hashCode =>
      Object.hash(id, position, placeName, pinCount, tier, dongName);
}

/// 기존 마커 상태와 다음 표시 목록 사이의 최소 변경 계획.
final class FogSpotMarkerDiff<T> {
  const FogSpotMarkerDiff({
    required this.toAdd,
    required this.toUpdate,
    required this.staleIds,
  });

  final List<T> toAdd;
  final List<T> toUpdate;
  final List<String> staleIds;

  bool get isEmpty => toAdd.isEmpty && toUpdate.isEmpty && staleIds.isEmpty;
}

/// 패시브 발견 마커 및 추천 스팟 마커의 필터링·중복 제거·인플레이스 차분 계산기.
abstract final class FogSpotOverlayPlanner {
  static String discoveryMarkerId(String spotId) => 'disc_$spotId';
  static String recommendationMarkerId(String spotId) => 'rec_$spotId';

  static List<FogDiscoverySpot> visibleDiscoverySpots(
    List<FogDiscoverySpot> spots,
  ) {
    final Set<String> seenIds = <String>{};
    final List<FogDiscoverySpot> result = <FogDiscoverySpot>[];
    for (final FogDiscoverySpot spot in spots) {
      if (seenIds.add(spot.id)) {
        result.add(spot);
      }
    }
    return result;
  }

  static List<FogRecommendedSpot> visibleRecommendedSpots({
    required List<FogRecommendedSpot> spots,
    required bool showRecommendations,
    required double zoom,
    double minZoom = kMinRecommendationZoom,
    FogBounds? viewportBounds,
  }) {
    if (!showRecommendations || zoom < minZoom) {
      return const <FogRecommendedSpot>[];
    }

    final Set<String> seenIds = <String>{};
    final List<FogRecommendedSpot> result = <FogRecommendedSpot>[];
    for (final FogRecommendedSpot spot in spots) {
      if (viewportBounds != null &&
          !viewportBounds.contains(spot.lat, spot.lng)) {
        continue;
      }
      if (seenIds.add(spot.id)) {
        result.add(spot);
      }
    }
    return result;
  }

  static FogSpotMarkerDiff<T> diff<T>({
    required Map<String, T> activeByMarkerId,
    required List<T> nextItems,
    required String Function(T item) markerIdOf,
  }) {
    final Set<String> desiredIds = <String>{};
    final List<T> toAdd = <T>[];
    final List<T> toUpdate = <T>[];

    for (final T item in nextItems) {
      final String markerId = markerIdOf(item);
      desiredIds.add(markerId);
      final T? prev = activeByMarkerId[markerId];
      if (prev == null) {
        toAdd.add(item);
      } else if (prev != item) {
        toUpdate.add(item);
      }
    }

    final List<String> staleIds = activeByMarkerId.keys
        .where((String id) => !desiredIds.contains(id))
        .toList(growable: false);

    return FogSpotMarkerDiff<T>(
      toAdd: toAdd,
      toUpdate: toUpdate,
      staleIds: staleIds,
    );
  }
}

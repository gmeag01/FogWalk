import 'package:flutter/foundation.dart';

import '../conquest/conquest_asset_db.dart';
import '../conquest/conquest_models.dart';
import '../conquest/wkb_geometry.dart';
import 'fog_models.dart';
import 'fog_spot_overlays.dart';

/// 패시브 발견 동네 점선 외곽선을 표시하는 최소 지도 줌 레벨 (`Z ≥ 11.0`).
const double kMinDiscoveryOutlineZoom = 11.0;

/// 패시브 발견 동네의 행정동 경계 점선 외곽선 렌더 스펙.
final class FogDiscoveryOutlineSpec {
  const FogDiscoveryOutlineSpec({
    required this.id,
    required this.dongCode,
    required this.points,
    required this.selected,
  });

  final String id;
  final String dongCode;

  /// 닫힌 고리 좌표 목록 (첫 점과 끝 점이 같다).
  final List<FogGeoPoint> points;

  /// 발견 마커 탭으로 시트가 열려 강조 표시 중인지 여부.
  final bool selected;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is FogDiscoveryOutlineSpec &&
          id == other.id &&
          dongCode == other.dongCode &&
          selected == other.selected &&
          listEquals(points, other.points);

  @override
  int get hashCode =>
      Object.hash(id, dongCode, selected, Object.hashAll(points));
}

/// 패시브 발견 스팟(`FogDiscoverySpot`) 목록을 미해금 행정동 경계 점선 스펙으로 변환한다.
///
/// - 같은 행정동에 발견 스팟이 여러 개 있어도 동네당 외곽선 1벌만 만든다.
/// - 해금 칸이 1개 이상 생긴 동네는 미선택 상태에서 자동 제거한다.
/// - `selectedSpotId`로 지정된 동네는 시트가 열려 있는 동안 항상 강조 표시한다.
abstract final class FogDiscoveryOutlineBuilder {
  static String outlineId(String dongCode, int polyIndex) =>
      'disc_outline_${dongCode}_$polyIndex';

  static List<FogDiscoveryOutlineSpec> build({
    required List<FogDiscoverySpot> spots,
    required ConquestAssetDb assetDb,
    required Map<String, int> unlockedCountByDong,
    String? selectedSpotId,
  }) {
    final List<FogDiscoverySpot> visible =
        FogSpotOverlayPlanner.visibleDiscoverySpots(spots);
    if (visible.isEmpty) {
      return const <FogDiscoveryOutlineSpec>[];
    }

    // 동네별 발견 여부와 선택 여부를 집계한다.
    final Map<String, bool> selectedByDong = <String, bool>{};
    for (final FogDiscoverySpot spot in visible) {
      final DongInfo? dong = assetDb.findDongForPoint(
        lat: spot.lat,
        lng: spot.lng,
      );
      if (dong == null) continue;
      final bool isSelected =
          selectedSpotId != null && spot.id == selectedSpotId;
      selectedByDong[dong.dongCode] =
          (selectedByDong[dong.dongCode] ?? false) || isSelected;
    }

    final List<FogDiscoveryOutlineSpec> specs = <FogDiscoveryOutlineSpec>[];
    for (final MapEntry<String, bool> entry in selectedByDong.entries) {
      final String dongCode = entry.key;
      final bool selected = entry.value;
      final int unlockedCount = unlockedCountByDong[dongCode] ?? 0;
      if (!selected && unlockedCount > 0) {
        continue;
      }

      final WkbBoundary? boundary = assetDb.getDongBoundary(dongCode);
      if (boundary == null) continue;

      for (int i = 0; i < boundary.polygons.length; i++) {
        final List<GeoPoint> exterior = boundary.polygons[i].exterior.points;
        if (exterior.length < 3) continue;

        final List<FogGeoPoint> closed = <FogGeoPoint>[
          for (final GeoPoint pt in exterior) FogGeoPoint(pt.lat, pt.lng),
        ];
        if (closed.first != closed.last) {
          closed.add(closed.first);
        }

        specs.add(
          FogDiscoveryOutlineSpec(
            id: outlineId(dongCode, i),
            dongCode: dongCode,
            points: List<FogGeoPoint>.unmodifiable(closed),
            selected: selected,
          ),
        );
      }
    }

    return List<FogDiscoveryOutlineSpec>.unmodifiable(specs);
  }
}

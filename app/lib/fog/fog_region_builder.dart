import '../conquest/conquest_asset_db.dart';
import '../conquest/conquest_models.dart';
import '../conquest/wkb_geometry.dart' as wkb;
import 'fog_merger.dart';
import 'fog_models.dart';
import 'fog_overlay_differ.dart';

/// 설계 5-5: 시·군·구(Z9~10) 및 시·도(Z<=8) 광역 화면용 지역 밝기 안개 폴리곤을 생성한다.
///
/// 각 지역의 정복률에 따라 7단계 불투명도(`0.93 -> 0.15`)를 적용하며,
/// 화면 밖 지역은 제외해 렌더링 부하를 줄인다.
abstract final class FogRegionBuilder {
  static List<FogPolygonSpec> build({
    required ConquestAssetDb assetDb,
    required ConquestSummary summary,
    required RegionLevel level,
    FogBounds? viewportBounds,
    FogRenderConfig config = const FogRenderConfig(),
  }) {
    final Map<String, double> opacityMap = summary.fogOpacityMapFor(level);
    final List<RegionInfo> regions = assetDb.getRegions(level);
    final List<FogPolygonSpec> specs = <FogPolygonSpec>[];

    for (final RegionInfo region in regions) {
      final wkb.WkbBoundary? boundary = assetDb.getRegionBoundary(region.code);
      if (boundary == null || boundary.polygons.isEmpty) {
        continue;
      }

      if (viewportBounds != null) {
        final FogBounds regionBounds = FogBounds(
          south: boundary.minLat,
          west: boundary.minLng,
          north: boundary.maxLat,
          east: boundary.maxLng,
        );
        if (!regionBounds.intersects(viewportBounds)) {
          continue;
        }
      }

      final double opacity =
          opacityMap[region.code] ??
          const RegionConquestProgress(
            code: '',
            level: RegionLevel.sigungu,
            name: '',
            unlockedReachableCells: 0,
            totalReachableCells: 0,
          ).fogOpacity;

      for (int i = 0; i < boundary.polygons.length; i++) {
        final wkb.GeoPolygon poly = boundary.polygons[i];
        final List<FogGeoPoint>? exterior = _normalizeClosedRing(
          poly.exterior.points,
          clockwise: true,
        );
        if (exterior == null) {
          continue;
        }

        final List<List<FogGeoPoint>> holes = <List<FogGeoPoint>>[];
        for (final wkb.LinearRing hole in poly.holes) {
          final List<FogGeoPoint>? normalizedHole = _normalizeClosedRing(
            hole.points,
            clockwise: false,
          );
          if (normalizedHole != null) {
            holes.add(normalizedHole);
          }
        }

        specs.add(
          FogPolygonSpec(
            id: 'fog_region_${level.dbValue}_${region.code}_$i',
            coords: exterior,
            holes: holes,
            color: config.fogBaseColor.withValues(alpha: opacity),
            outlineColor: config.regionOutlineColor,
            outlineWidth: config.regionOutlineWidth,
            zIndex: config.fogGlobalZIndex,
          ),
        );
      }
    }

    return specs;
  }

  static List<FogGeoPoint>? _normalizeClosedRing(
    List<wkb.GeoPoint> rawPoints, {
    required bool clockwise,
  }) {
    if (rawPoints.length < 3) {
      return null;
    }

    final List<FogGeoPoint> points = rawPoints
        .map((pt) => FogGeoPoint(pt.lat, pt.lng))
        .toList();
    if (points.first != points.last) {
      points.add(points.first);
    }
    if (points.length < 4) {
      return null;
    }

    final double area = FogMerger.signedArea(points);
    if (area == 0.0) {
      return null;
    }

    // 신발끈 공식 부호: 양수=CCW, 음수=CW
    final bool isCurrentlyCw = area < 0;
    if (isCurrentlyCw != clockwise) {
      return points.reversed.toList(growable: false);
    }
    return points;
  }
}

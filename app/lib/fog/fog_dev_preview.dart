// shortcut: 개발 검증용 안개 프리뷰 데이터 및 지역 밝기 모의 폴리곤. 전국 conquest.db 및 실기기 검증 완료 후 제거

import 'dart:math' as math;

import '../conquest/conquest_models.dart';
import '../theme/app_tokens.dart';
import 'fog_cell_geometry.dart';
import 'fog_models.dart';
import 'fog_overlay_differ.dart';

/// 개발 단계에서 `res10/9/8` · `지나친 칸` · `보류 칸` · `시군구/시도 7단계 밝기`를
/// 실제 걷기 없이 한 번에 검증하기 위한 격리된 프리뷰 데이터 생성기.
abstract final class FogDevPreview {
  static const HexFogCellGeometry _defaultGeometry = HexFogCellGeometry();

  /// 성수·서울숲 일대 도넛 빈틈 + 내부 해금 섬을 포함한 약 190칸 해금 좌표 목록.
  static List<FogGeoPoint> sampleUnlockedPoints({
    HexFogCellGeometry geometry = _defaultGeometry,
  }) {
    final List<FogGeoPoint> points = <FogGeoPoint>[];
    const int radius = 8;

    for (int q = -radius; q <= radius; q++) {
      for (int r = -radius; r <= radius; r++) {
        final int s = -q - r;
        if (q.abs() > radius || r.abs() > radius || s.abs() > radius) {
          continue;
        }

        // (3, -1) 중심의 거리 1~2 고리를 비워 도넛 빈틈을 만들고, 정중앙 (3, -1)을 해금 섬으로 둔다.
        final int dq = q - 3;
        final int dr = r + 1;
        final int ds = -dq - dr;
        final int donutDist = <int>[
          dq.abs(),
          dr.abs(),
          ds.abs(),
        ].reduce(math.max);
        if (donutDist == 1 || donutDist == 2) {
          continue;
        }

        points.add(geometry.hexCenter(FogHexCoord(q, r), resolution: 10));
      }
    }
    return points;
  }

  /// 해금 덩어리 바깥을 스쳐 지나가는 차량/자전거 구간 중심 좌표 목록.
  static List<FogGeoPoint> samplePassedPoints({
    HexFogCellGeometry geometry = _defaultGeometry,
  }) {
    const List<FogHexCoord> coords = <FogHexCoord>[
      FogHexCoord(-9, 1),
      FogHexCoord(-9, 2),
      FogHexCoord(-9, 3),
      FogHexCoord(-10, 4),
      FogHexCoord(-10, 5),
      FogHexCoord(-10, 6),
      FogHexCoord(9, -3),
      FogHexCoord(9, -2),
      FogHexCoord(10, -2),
      FogHexCoord(10, -1),
      FogHexCoord(11, -1),
      FogHexCoord(11, 0),
    ];
    return coords
        .map((c) => geometry.hexCenter(c, resolution: 10))
        .toList(growable: false);
  }

  /// 해금 덩어리 경계 바깥의 보류 칸("해금 확인 중") 좌표 목록.
  static Set<({double lat, double lng})> samplePendingPoints({
    HexFogCellGeometry geometry = _defaultGeometry,
  }) {
    final FogGeoPoint a = geometry.hexCenter(
      const FogHexCoord(0, -9),
      resolution: 10,
    );
    final FogGeoPoint b = geometry.hexCenter(
      const FogHexCoord(1, -9),
      resolution: 10,
    );
    return <({double lat, double lng})>{
      (lat: a.lat, lng: a.lng),
      (lat: b.lat, lng: b.lng),
    };
  }

  /// `Z 9.5 ~ 11.9` 시·군·구 7단계 정복률 밝기 체험용 겹침 없는 서울 8개 구 타일 + 외곽 배경.
  static List<FogPolygonSpec> buildSigunguPreviewSpecs({
    required FogCellGeometry geometry,
    required FogRenderConfig config,
  }) {
    const List<
      ({
        String id,
        double south,
        double west,
        double north,
        double east,
        double ratePercent,
      })
    >
    tiles = [
      (
        id: 'jongno',
        south: 37.56,
        west: 126.96,
        north: 37.61,
        east: 127.01,
        ratePercent: 0.0,
      ),
      (
        id: 'yongsan',
        south: 37.52,
        west: 126.96,
        north: 37.56,
        east: 127.01,
        ratePercent: 0.5,
      ),
      (
        id: 'seocho',
        south: 37.47,
        west: 126.96,
        north: 37.52,
        east: 127.01,
        ratePercent: 8.0,
      ),
      (
        id: 'dongdaemun',
        south: 37.575,
        west: 127.01,
        north: 37.61,
        east: 127.07,
        ratePercent: 2.0,
      ),
      (
        id: 'seongdong',
        south: 37.535,
        west: 127.01,
        north: 37.575,
        east: 127.07,
        ratePercent: 95.0,
      ),
      (
        id: 'gangnam',
        south: 37.47,
        west: 127.01,
        north: 37.535,
        east: 127.07,
        ratePercent: 30.0,
      ),
      (
        id: 'gwangjin',
        south: 37.535,
        west: 127.07,
        north: 37.61,
        east: 127.14,
        ratePercent: 60.0,
      ),
      (
        id: 'songpa',
        south: 37.47,
        west: 127.07,
        north: 37.535,
        east: 127.14,
        ratePercent: 0.0,
      ),
    ];

    return _buildTiledRegionalSpecs(
      prefix: 'sigungu',
      tiles: tiles,
      holeSouth: 37.47,
      holeWest: 126.96,
      holeNorth: 37.61,
      holeEast: 127.14,
      geometry: geometry,
      config: config,
    );
  }

  /// `Z < 9.5` 시·도 7단계 정복률 밝기 체험용 겹침 없는 전국 9개 권역 타일 + 외곽 배경.
  static List<FogPolygonSpec> buildSidoPreviewSpecs({
    required FogCellGeometry geometry,
    required FogRenderConfig config,
  }) {
    const List<
      ({
        String id,
        double south,
        double west,
        double north,
        double east,
        double ratePercent,
      })
    >
    tiles = [
      (
        id: 'seoul_incheon',
        south: 37.4,
        west: 126.3,
        north: 37.75,
        east: 127.2,
        ratePercent: 95.0,
      ),
      (
        id: 'gyeonggi_north',
        south: 37.75,
        west: 126.3,
        north: 38.2,
        east: 127.5,
        ratePercent: 30.0,
      ),
      (
        id: 'gyeonggi_south',
        south: 37.1,
        west: 126.3,
        north: 37.4,
        east: 127.5,
        ratePercent: 60.0,
      ),
      (
        id: 'gyeonggi_east',
        south: 37.4,
        west: 127.2,
        north: 37.75,
        east: 127.5,
        ratePercent: 10.0,
      ),
      (
        id: 'gangwon',
        south: 37.1,
        west: 127.5,
        north: 38.2,
        east: 129.3,
        ratePercent: 2.0,
      ),
      (
        id: 'chungnam',
        south: 36.0,
        west: 126.3,
        north: 37.1,
        east: 127.5,
        ratePercent: 0.5,
      ),
      (
        id: 'chungbuk_gyeongbuk',
        south: 36.0,
        west: 127.5,
        north: 37.1,
        east: 129.3,
        ratePercent: 0.0,
      ),
      (
        id: 'honam',
        south: 35.0,
        west: 126.3,
        north: 36.0,
        east: 127.8,
        ratePercent: 0.0,
      ),
      (
        id: 'yeongnam',
        south: 35.0,
        west: 127.8,
        north: 36.0,
        east: 129.3,
        ratePercent: 8.0,
      ),
    ];

    return _buildTiledRegionalSpecs(
      prefix: 'sido',
      tiles: tiles,
      holeSouth: 35.0,
      holeWest: 126.3,
      holeNorth: 38.2,
      holeEast: 129.3,
      geometry: geometry,
      config: config,
    );
  }

  /// 실제 `conquest.db` 행정 경계에 7단계 밝기를 입혀 보기 위한 프리뷰 불투명도 맵.
  static Map<String, double> showcaseRegionalOpacities(RegionLevel level) {
    final Map<String, double> rates = level == RegionLevel.sigungu
        ? const <String, double>{
            '11200': 95.0, // 성동구
            '11140': 72.0, // 중구
            '11680': 58.0, // 강남구
            '11215': 35.0, // 광진구
            '11110': 25.0, // 종로구
            '11650': 12.0, // 서초구
            '11440': 9.0, // 마포구
            '11560': 3.0, // 영등포구
            '11710': 2.5, // 송파구
            '11170': 0.4, // 용산구
            '41135': 42.0, // 성남시분당구
            '41450': 18.0, // 하남시
            '41310': 28.0, // 구리시
            '41360': 4.0, // 남양주시
            '41465': 14.0, // 용인시수지구
            '41117': 62.0, // 수원시영통구
            '41281': 1.8, // 고양시덕양구
            '41480': 0.5, // 파주시
            '41830': 0.2, // 양평군
          }
        : const <String, double>{
            '11': 95.0, // 서울특별시
            '41': 55.0, // 경기도
            '28': 25.0, // 인천광역시
            '50': 22.0, // 제주특별자치도
            '26': 8.0, // 부산광역시
            '48': 6.0, // 경상남도
            '51': 2.0, // 강원특별자치도
            '12': 1.5, // 전남광주통합특별시
            '44': 0.5, // 충청남도
          };
    return Map<String, double>.unmodifiable(<String, double>{
      for (final MapEntry<String, double> entry in rates.entries)
        entry.key: AppFogTokens.opacityForRatePercent(entry.value),
    });
  }

  static List<FogPolygonSpec> _buildTiledRegionalSpecs({
    required String prefix,
    required List<
      ({
        String id,
        double south,
        double west,
        double north,
        double east,
        double ratePercent,
      })
    >
    tiles,
    required double holeSouth,
    required double holeWest,
    required double holeNorth,
    required double holeEast,
    required FogCellGeometry geometry,
    required FogRenderConfig config,
  }) {
    final List<FogPolygonSpec> specs = <FogPolygonSpec>[
      FogPolygonSpec(
        id: 'fog_main',
        coords: geometry.koreaOuterRectCw(),
        holes: <List<FogGeoPoint>>[
          _rectCcw(
            south: holeSouth,
            west: holeWest,
            north: holeNorth,
            east: holeEast,
          ),
        ],
        color: config.fogBaseColor.withValues(alpha: AppFogTokens.opacityZero),
        outlineWidth: 0,
        zIndex: config.fogGlobalZIndex,
      ),
    ];

    for (final tile in tiles) {
      final double opacity = AppFogTokens.opacityForRatePercent(
        tile.ratePercent,
      );
      specs.add(
        FogPolygonSpec(
          id: 'fog_preview_${prefix}_${tile.id}',
          coords: _rectCw(
            south: tile.south,
            west: tile.west,
            north: tile.north,
            east: tile.east,
          ),
          color: config.fogBaseColor.withValues(alpha: opacity),
          outlineColor: config.regionOutlineColor,
          outlineWidth: config.regionOutlineWidth,
          zIndex: config.fogGlobalZIndex,
        ),
      );
    }

    return specs;
  }

  static List<FogGeoPoint> _rectCw({
    required double south,
    required double west,
    required double north,
    required double east,
  }) {
    final FogGeoPoint sw = FogGeoPoint(south, west);
    return <FogGeoPoint>[
      sw,
      FogGeoPoint(north, west),
      FogGeoPoint(north, east),
      FogGeoPoint(south, east),
      sw,
    ];
  }

  static List<FogGeoPoint> _rectCcw({
    required double south,
    required double west,
    required double north,
    required double east,
  }) {
    final FogGeoPoint sw = FogGeoPoint(south, west);
    return <FogGeoPoint>[
      sw,
      FogGeoPoint(south, east),
      FogGeoPoint(north, east),
      FogGeoPoint(north, west),
      sw,
    ];
  }
}

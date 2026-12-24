import 'package:app/fog/fog_models.dart';
import 'package:app/fog/fog_overlay_differ.dart';
import 'package:app/fog/fog_spot_overlays.dart';
import 'package:app/fog/map_symbols.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('FogDiscoverySpot', () {
    test('captionText는 title > dongName > 기본값 순으로 결정된다', () {
      const FogDiscoverySpot withTitle = FogDiscoverySpot(
        id: 'd1',
        lat: 37.545,
        lng: 127.055,
        dongName: '성수2가3동',
        title: ' 새 동네 발견 ',
      );
      const FogDiscoverySpot withDong = FogDiscoverySpot(
        id: 'd2',
        lat: 37.545,
        lng: 127.055,
        dongName: ' 성수1가2동 ',
        title: '   ',
      );
      const FogDiscoverySpot fallback = FogDiscoverySpot(
        id: 'd3',
        lat: 37.545,
        lng: 127.055,
        dongName: '  ',
      );

      expect(withTitle.captionText, '새 동네 발견');
      expect(withDong.captionText, '성수1가2동');
      expect(fallback.captionText, '발견한 곳');
    });

    test('동일 속성 인스턴스는 값 동등성을 만족한다', () {
      const FogDiscoverySpot a = FogDiscoverySpot(
        id: 'd1',
        lat: 37.5446001,
        lng: 127.0557001,
        dongName: '성수2가3동',
        discoveredAtMs: 1000,
        title: '발견',
      );
      const FogDiscoverySpot b = FogDiscoverySpot(
        id: 'd1',
        lat: 37.5446002,
        lng: 127.0557002,
        dongName: '성수2가3동',
        discoveredAtMs: 1000,
        title: '발견',
      );
      final FogDiscoverySpot c = a.copyWith(title: '수정됨');

      expect(a, equals(b));
      expect(a.hashCode, equals(b.hashCode));
      expect(a, isNot(equals(c)));
    });
  });

  group('FogRecommendedSpot', () {
    test('pinCount에 따라 3단계 티어가 자동 부여되고 명시 티어 오버라이드를 지원한다', () {
      expect(
        FogRecommendedSpot(
          id: 'r1',
          lat: 37.54,
          lng: 127.05,
          placeName: 'A',
          pinCount: 1,
        ).tier,
        RecommendationTier.hidden,
      );
      expect(
        FogRecommendedSpot(
          id: 'r2',
          lat: 37.54,
          lng: 127.05,
          placeName: 'B',
          pinCount: 2,
        ).tier,
        RecommendationTier.hidden,
      );
      expect(
        FogRecommendedSpot(
          id: 'r3',
          lat: 37.54,
          lng: 127.05,
          placeName: 'C',
          pinCount: 3,
        ).tier,
        RecommendationTier.rising,
      );
      expect(
        FogRecommendedSpot(
          id: 'r4',
          lat: 37.54,
          lng: 127.05,
          placeName: 'D',
          pinCount: 4,
        ).tier,
        RecommendationTier.rising,
      );
      expect(
        FogRecommendedSpot(
          id: 'r5',
          lat: 37.54,
          lng: 127.05,
          placeName: 'E',
          pinCount: 5,
        ).tier,
        RecommendationTier.hot,
      );
      expect(
        FogRecommendedSpot(
          id: 'r6',
          lat: 37.54,
          lng: 127.05,
          placeName: 'F',
          pinCount: 10,
        ).tier,
        RecommendationTier.hot,
      );
      expect(
        FogRecommendedSpot(
          id: 'r7',
          lat: 37.54,
          lng: 127.05,
          placeName: 'G',
          pinCount: 1,
          tier: RecommendationTier.hot,
        ).tier,
        RecommendationTier.hot,
      );
    });

    test('captionText는 빈 장소명일 때 티어 라벨로 폴백하고 값 동등성을 가진다', () {
      final FogRecommendedSpot emptyName = FogRecommendedSpot(
        id: 'r1',
        lat: 37.5446,
        lng: 127.0557,
        placeName: '  ',
        pinCount: 5,
      );
      final FogRecommendedSpot same = FogRecommendedSpot(
        id: 'r1',
        lat: 37.5446,
        lng: 127.0557,
        placeName: '  ',
        pinCount: 5,
      );
      final FogRecommendedSpot updated = FogRecommendedSpot(
        id: 'r1',
        lat: 37.5446,
        lng: 127.0557,
        placeName: '성수 카페',
        pinCount: 5,
      );

      expect(emptyName.captionText, RecommendationTier.hot.label);
      expect(updated.captionText, '성수 카페');
      expect(emptyName, equals(same));
      expect(emptyName.hashCode, equals(same.hashCode));
      expect(emptyName, isNot(equals(updated)));
    });
  });

  group('FogSpotOverlayPlanner', () {
    test('visibleDiscoverySpots는 ID 중복을 제거하고 첫 항목의 순서를 유지한다', () {
      const FogDiscoverySpot first = FogDiscoverySpot(
        id: 'd1',
        lat: 37.545,
        lng: 127.055,
        dongName: '성수1가2동',
      );
      const FogDiscoverySpot second = FogDiscoverySpot(
        id: 'd2',
        lat: 37.546,
        lng: 127.056,
        dongName: '송정동',
      );
      const FogDiscoverySpot duplicate = FogDiscoverySpot(
        id: 'd1',
        lat: 37.549,
        lng: 127.059,
        dongName: '중복동',
      );

      final List<FogDiscoverySpot> visible =
          FogSpotOverlayPlanner.visibleDiscoverySpots(const <FogDiscoverySpot>[
            first,
            second,
            duplicate,
          ]);

      expect(visible, equals(const <FogDiscoverySpot>[first, second]));
    });

    test(
      'visibleRecommendedSpots는 토글·줌(13.0)·Viewport BBox·중복 조건을 모두 적용한다',
      () {
        final FogRecommendedSpot inside1 = FogRecommendedSpot(
          id: 'r1',
          lat: 37.545,
          lng: 127.055,
          placeName: '내부1',
          pinCount: 3,
        );
        final FogRecommendedSpot inside1Dup = FogRecommendedSpot(
          id: 'r1',
          lat: 37.546,
          lng: 127.056,
          placeName: '내부1중복',
          pinCount: 5,
        );
        final FogRecommendedSpot inside2 = FogRecommendedSpot(
          id: 'r2',
          lat: 37.547,
          lng: 127.058,
          placeName: '내부2',
          pinCount: 6,
        );
        final FogRecommendedSpot outside = FogRecommendedSpot(
          id: 'r3',
          lat: 37.560,
          lng: 127.090,
          placeName: '외부',
          pinCount: 9,
        );
        final List<FogRecommendedSpot> spots = <FogRecommendedSpot>[
          inside1,
          inside1Dup,
          outside,
          inside2,
        ];
        const FogBounds bounds = FogBounds(
          south: 37.540,
          west: 127.040,
          north: 37.550,
          east: 127.065,
        );

        expect(
          FogSpotOverlayPlanner.visibleRecommendedSpots(
            spots: spots,
            showRecommendations: false,
            zoom: 15.2,
            viewportBounds: bounds,
          ),
          isEmpty,
        );
        expect(
          FogSpotOverlayPlanner.visibleRecommendedSpots(
            spots: spots,
            showRecommendations: true,
            zoom: 12.99,
            viewportBounds: bounds,
          ),
          isEmpty,
        );
        expect(
          FogSpotOverlayPlanner.visibleRecommendedSpots(
            spots: spots,
            showRecommendations: true,
            zoom: 13.0,
            viewportBounds: bounds,
          ),
          equals(<FogRecommendedSpot>[inside1, inside2]),
        );
        expect(
          FogSpotOverlayPlanner.visibleRecommendedSpots(
            spots: spots,
            showRecommendations: true,
            zoom: 15.2,
            viewportBounds: bounds,
          ),
          equals(<FogRecommendedSpot>[inside1, inside2]),
        );
      },
    );

    test('diff는 추가·수정·삭제를 정확히 계산하고 빈 목록 전환 시 전체 staleIds를 반환한다', () {
      final FogRecommendedSpot s1 = FogRecommendedSpot(
        id: 'r1',
        lat: 37.545,
        lng: 127.055,
        placeName: '카페1',
        pinCount: 2,
      );
      final FogRecommendedSpot s2 = FogRecommendedSpot(
        id: 'r2',
        lat: 37.546,
        lng: 127.056,
        placeName: '카페2',
        pinCount: 3,
      );
      final FogRecommendedSpot s1Updated = FogRecommendedSpot(
        id: 'r1',
        lat: 37.545,
        lng: 127.055,
        placeName: '카페1',
        pinCount: 5,
      );
      final FogRecommendedSpot s3 = FogRecommendedSpot(
        id: 'r3',
        lat: 37.547,
        lng: 127.057,
        placeName: '카페3',
        pinCount: 1,
      );

      final Map<String, FogRecommendedSpot> active =
          <String, FogRecommendedSpot>{
            FogSpotOverlayPlanner.recommendationMarkerId(s1.id): s1,
            FogSpotOverlayPlanner.recommendationMarkerId(s2.id): s2,
          };

      final FogSpotMarkerDiff<FogRecommendedSpot> sameDiff =
          FogSpotOverlayPlanner.diff<FogRecommendedSpot>(
            activeByMarkerId: active,
            nextItems: <FogRecommendedSpot>[s1, s2],
            markerIdOf: (FogRecommendedSpot spot) =>
                FogSpotOverlayPlanner.recommendationMarkerId(spot.id),
          );
      expect(sameDiff.isEmpty, isTrue);

      final FogSpotMarkerDiff<FogRecommendedSpot> changeDiff =
          FogSpotOverlayPlanner.diff<FogRecommendedSpot>(
            activeByMarkerId: active,
            nextItems: <FogRecommendedSpot>[s1Updated, s3],
            markerIdOf: (FogRecommendedSpot spot) =>
                FogSpotOverlayPlanner.recommendationMarkerId(spot.id),
          );
      expect(changeDiff.toAdd, equals(<FogRecommendedSpot>[s3]));
      expect(changeDiff.toUpdate, equals(<FogRecommendedSpot>[s1Updated]));
      expect(changeDiff.staleIds, equals(<String>['rec_r2']));

      final FogSpotMarkerDiff<FogRecommendedSpot> clearDiff =
          FogSpotOverlayPlanner.diff<FogRecommendedSpot>(
            activeByMarkerId: active,
            nextItems: const <FogRecommendedSpot>[],
            markerIdOf: (FogRecommendedSpot spot) =>
                FogSpotOverlayPlanner.recommendationMarkerId(spot.id),
          );
      expect(clearDiff.toAdd, isEmpty);
      expect(clearDiff.toUpdate, isEmpty);
      expect(clearDiff.staleIds, unorderedEquals(<String>['rec_r1', 'rec_r2']));
    });
  });

  group('FogRenderConfig', () {
    test('zIndex 계층 순서 불변식과 추천 최소 줌(13.0)을 유지한다', () {
      const FogRenderConfig config = FogRenderConfig();

      expect(config.minRecommendationZoom, 13.0);
      expect(config.fogGlobalZIndex, lessThan(config.cellOutlineGlobalZIndex));
      expect(
        config.cellOutlineGlobalZIndex,
        lessThan(config.pendingGlobalZIndex),
      );
      expect(config.pendingGlobalZIndex, lessThan(config.routeGlobalZIndex));
      expect(config.routeGlobalZIndex, lessThan(config.discoveryGlobalZIndex));
      expect(
        config.discoveryGlobalZIndex,
        lessThan(config.recommendationGlobalZIndex),
      );
      expect(
        config.recommendationGlobalZIndex,
        lessThan(config.pinGlobalZIndex),
      );
      expect(config.pinGlobalZIndex, lessThan(config.userLocationGlobalZIndex));
    });
  });
}

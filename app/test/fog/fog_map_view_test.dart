import 'package:app/app_dependencies.dart';
import 'package:app/data/models/data_source_mode.dart';
import 'package:app/fog/fog_map_view.dart';
import 'package:app/fog/fog_models.dart';
import 'package:app/fog/fog_spot_overlays.dart';
import 'package:flutter_naver_map/flutter_naver_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('FogMapView는 currentLat/currentLng가 바뀌어도 초기 카메라 옵션을 유지한다', (
    WidgetTester tester,
  ) async {
    final AppDependencies deps = AppDependencies.inMemory();
    const double initialLat = 37.5446;
    const double initialLng = 127.0557;

    Widget buildView({required double lat, required double lng}) {
      return MaterialApp(
        home: Scaffold(
          body: FogMapView(
            dependencies: deps,
            sourceMode: DataSourceMode.real,
            currentLat: lat,
            currentLng: lng,
          ),
        ),
      );
    }

    await tester.pumpWidget(buildView(lat: initialLat, lng: initialLng));
    final FogMapViewState state = tester.state<FogMapViewState>(
      find.byType(FogMapView),
    );
    final NaverMapViewOptions firstOptions = state.buildMapOptions(24);

    await tester.pumpWidget(buildView(lat: 37.5510, lng: 127.0620));
    final NaverMapViewOptions secondOptions = state.buildMapOptions(24);

    expect(secondOptions, equals(firstOptions));
    expect(
      secondOptions.initialCameraPosition.target,
      const NLatLng(initialLat, initialLng),
    );

    final NaverMapViewOptions paddedOptions = state.buildMapOptions(48);
    expect(paddedOptions, isNot(equals(firstOptions)));

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
    await deps.dispose();
  });

  testWidgets('FogMapView는 발견·추천 스팟 입력과 콜백을 오버레이 컨트롤러에 전달하고 갱신한다', (
    WidgetTester tester,
  ) async {
    final AppDependencies deps = AppDependencies.inMemory();
    final List<FogDiscoverySpot> tappedDiscovery = <FogDiscoverySpot>[];
    final List<FogRecommendedSpot> tappedRecommended = <FogRecommendedSpot>[];
    final List<({FogBounds bounds, double zoom})> viewportEvents =
        <({FogBounds bounds, double zoom})>[];

    const FogDiscoverySpot disc1 = FogDiscoverySpot(
      id: 'd1',
      lat: 37.545,
      lng: 127.055,
      dongName: '성수1가2동',
    );
    const FogDiscoverySpot disc2 = FogDiscoverySpot(
      id: 'd2',
      lat: 37.548,
      lng: 127.061,
      dongName: '송정동',
    );
    final FogRecommendedSpot rec1 = FogRecommendedSpot(
      id: 'r1',
      lat: 37.5446,
      lng: 127.0557,
      placeName: '성수 카페',
      pinCount: 5,
    );

    Widget buildView({
      required List<FogDiscoverySpot> discoverySpots,
      required bool showRecommendations,
      required List<FogRecommendedSpot> recommendedSpots,
    }) {
      return MaterialApp(
        home: Scaffold(
          body: FogMapView(
            dependencies: deps,
            sourceMode: DataSourceMode.demo,
            currentLat: 37.5446,
            currentLng: 127.0557,
            discoverySpots: discoverySpots,
            showRecommendations: showRecommendations,
            recommendedSpots: recommendedSpots,
            onDiscoverySpotTapped: tappedDiscovery.add,
            onRecommendedSpotTapped: tappedRecommended.add,
            onViewportBoundsChanged: (FogBounds bounds, double zoom) {
              viewportEvents.add((bounds: bounds, zoom: zoom));
            },
          ),
        ),
      );
    }

    await tester.pumpWidget(
      buildView(
        discoverySpots: const <FogDiscoverySpot>[disc1],
        showRecommendations: false,
        recommendedSpots: const <FogRecommendedSpot>[],
      ),
    );
    final FogMapViewState state = tester.state<FogMapViewState>(
      find.byType(FogMapView),
    );

    expect(
      state.overlayController.discoverySpots,
      equals(const <FogDiscoverySpot>[disc1]),
    );
    expect(state.overlayController.showRecommendations, isFalse);
    expect(state.overlayController.recommendedSpots, isEmpty);

    await tester.pumpWidget(
      buildView(
        discoverySpots: const <FogDiscoverySpot>[disc1, disc2],
        showRecommendations: true,
        recommendedSpots: <FogRecommendedSpot>[rec1],
      ),
    );

    expect(
      state.overlayController.discoverySpots,
      equals(const <FogDiscoverySpot>[disc1, disc2]),
    );
    expect(state.overlayController.showRecommendations, isTrue);
    expect(
      state.overlayController.recommendedSpots,
      equals(<FogRecommendedSpot>[rec1]),
    );

    state.overlayController.onDiscoverySpotTapped?.call(disc2);
    state.overlayController.onRecommendedSpotTapped?.call(rec1);
    const FogBounds testBounds = FogBounds(
      south: 37.54,
      west: 127.04,
      north: 37.55,
      east: 127.06,
    );
    state.overlayController.onViewportBoundsChanged?.call(testBounds, 14.5);

    expect(tappedDiscovery, equals(<FogDiscoverySpot>[disc2]));
    expect(tappedRecommended, equals(<FogRecommendedSpot>[rec1]));
    expect(viewportEvents, equals([(bounds: testBounds, zoom: 14.5)]));

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
    await deps.dispose();
  });
}

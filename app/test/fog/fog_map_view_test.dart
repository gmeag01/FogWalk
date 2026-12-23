import 'package:app/app_dependencies.dart';
import 'package:app/data/models/data_source_mode.dart';
import 'package:app/fog/fog_map_view.dart';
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
}

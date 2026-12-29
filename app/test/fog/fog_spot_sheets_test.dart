import 'package:app/fog/fog_spot_overlays.dart';
import 'package:app/fog/fog_spot_sheets.dart';
import 'package:app/fog/map_symbols.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('showDiscoverySpotSheet는 탐험 상태에 따라 버튼을 표시하고 콜백을 호출한다', (
    WidgetTester tester,
  ) async {
    int startCalls = 0;
    int navigateCalls = 0;
    int removeCalls = 0;
    const FogDiscoverySpot spot = FogDiscoverySpot(
      id: 'disc_1',
      lat: 37.5472,
      lng: 127.0475,
      dongName: '성수1가2동',
      title: '새 동네 발견 · 성수1가2동',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (BuildContext context) => ElevatedButton(
              onPressed: () => showDiscoverySpotSheet(
                context,
                spot: spot,
                isExploring: false,
                onStartExploration: () => startCalls++,
                onNavigate: () => navigateCalls++,
                onRemoveSpot: () => removeCalls++,
              ),
              child: const Text('열기'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();
    expect(find.text('패시브 발견'), findsOneWidget);
    expect(find.text('새 동네 발견 · 성수1가2동'), findsOneWidget);
    expect(find.textContaining('성수1가2동 구역이'), findsOneWidget);
    expect(find.text('탐험 시작'), findsOneWidget);
    expect(find.text('길찾기'), findsOneWidget);

    await tester.tap(find.text('탐험 시작'));
    await tester.pumpAndSettle();
    expect(startCalls, 1);

    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('길찾기'));
    await tester.pumpAndSettle();
    expect(navigateCalls, 1);

    // 다시 열어 마커 지우기 검증
    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('마커 지우기'));
    await tester.pumpAndSettle();
    expect(removeCalls, 1);

    // 탐험 중이면 탐험 시작 버튼은 숨긴다
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (BuildContext context) => ElevatedButton(
              onPressed: () => showDiscoverySpotSheet(
                context,
                spot: spot,
                isExploring: true,
                onStartExploration: () => startCalls++,
              ),
              child: const Text('열기2'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('열기2'));
    await tester.pumpAndSettle();
    expect(find.text('탐험 시작'), findsNothing);
    await tester.tap(find.text('닫기'));
    await tester.pumpAndSettle();
  });

  testWidgets('showRecommendedSpotSheet는 티어 배지·추천 인원을 표시하고 이동 콜백을 호출한다', (
    WidgetTester tester,
  ) async {
    int moveCalls = 0;
    int navigateCalls = 0;
    final List<FogRecommendedSpot> cases = <FogRecommendedSpot>[
      FogRecommendedSpot(
        id: 'r1',
        lat: 37.5458,
        lng: 127.0439,
        placeName: '서울숲 작은 골목 벤치',
        pinCount: 1,
        dongName: '성수1가1동',
      ),
      FogRecommendedSpot(
        id: 'r2',
        lat: 37.5432,
        lng: 127.0534,
        placeName: '연무장길 독립서점',
        pinCount: 3,
        dongName: '성수2가1동',
      ),
      FogRecommendedSpot(
        id: 'r3',
        lat: 37.5446,
        lng: 127.0557,
        placeName: '성수역 앞 카페 거리',
        pinCount: 7,
        dongName: '성수2가3동',
      ),
    ];

    for (final FogRecommendedSpot spot in cases) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (BuildContext context) => ElevatedButton(
                onPressed: () => showRecommendedSpotSheet(
                  context,
                  spot: spot,
                  onMoveHere: () => moveCalls++,
                  onNavigate: () => navigateCalls++,
                ),
                child: Text('open_${spot.id}'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open_${spot.id}'));
      await tester.pumpAndSettle();
      expect(find.text(spot.tier.label), findsOneWidget);
      expect(find.text(spot.placeName), findsOneWidget);
      expect(
        find.text('${spot.dongName} · ${spot.pinCount}명이 추천한 스팟'),
        findsOneWidget,
      );
      await tester.tap(find.text('여기로 이동'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('open_${spot.id}'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('길찾기'));
      await tester.pumpAndSettle();
    }

    expect(moveCalls, 3);
    expect(navigateCalls, 3);
    expect(cases[0].tier, RecommendationTier.hidden);
    expect(cases[1].tier, RecommendationTier.rising);
    expect(cases[2].tier, RecommendationTier.hot);
  });
}

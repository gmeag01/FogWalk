import 'package:app/fog/fog_models.dart';
import 'package:app/fog/fog_spot_overlays.dart';
import 'package:app/fog/map_symbols.dart';
import 'package:app/location/demo_passive_simulator.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('DemoPassiveSimulator 추천 샘플', () {
    test('sampleRecommendedSpots는 hidden·rising·hot 3단계를 모두 포함한다', () {
      final List<FogRecommendedSpot> spots =
          DemoPassiveSimulator.sampleRecommendedSpots();
      final Set<RecommendationTier> tiers = spots
          .map((FogRecommendedSpot spot) => spot.tier)
          .toSet();

      expect(spots.length, inInclusiveRange(6, 7));
      expect(
        tiers,
        equals(const <RecommendationTier>{
          RecommendationTier.hidden,
          RecommendationTier.rising,
          RecommendationTier.hot,
        }),
      );
    });

    test('sampleRecommendedSpotsInBounds는 BBox 안의 스팟만 반환한다', () {
      const FogBounds narrow = FogBounds(
        south: 37.543,
        west: 127.052,
        north: 37.5475,
        east: 127.059,
      );
      final List<FogRecommendedSpot> filtered =
          DemoPassiveSimulator.sampleRecommendedSpotsInBounds(narrow);

      expect(filtered, isNotEmpty);
      expect(filtered.length, lessThan(7));
      for (final FogRecommendedSpot spot in filtered) {
        expect(narrow.contains(spot.lat, spot.lng), isTrue);
      }
    });
  });

  group('DemoPassiveSimulator 발견 이벤트', () {
    test('triggerNextDiscovery는 순차 발동 후 소진 시 null을 반환하고 reset으로 재시작한다', () {
      final List<DemoPassiveDiscoveryEvent> callbacks =
          <DemoPassiveDiscoveryEvent>[];
      final DemoPassiveSimulator simulator = DemoPassiveSimulator(
        onDiscovered: callbacks.add,
      );
      addTearDown(simulator.dispose);

      final int presetCount =
          DemoPassiveSimulator.defaultDiscoveryPresets().length;
      for (int i = 0; i < presetCount; i++) {
        final DemoPassiveDiscoveryEvent? event = simulator.triggerNextDiscovery(
          nowMs: 1000 + i,
        );
        expect(event, isNotNull);
        expect(event!.spot.discoveredAtMs, 1000 + i);
      }

      expect(simulator.discoveredSpots.length, presetCount);
      expect(callbacks.length, presetCount);
      expect(simulator.triggerNextDiscovery(), isNull);
      expect(simulator.latestEventNotifier.value, equals(callbacks.last));

      simulator.reset();
      expect(simulator.discoveredSpots, isEmpty);
      expect(simulator.latestEventNotifier.value, isNull);
      expect(simulator.triggerNextDiscovery(nowMs: 5000), isNotNull);
      expect(simulator.discoveredSpots.length, 1);
    });

    test('triggerCustomDiscovery는 중복 ID를 거부하고 신규 스팟을 기록한다', () {
      final DemoPassiveSimulator simulator = DemoPassiveSimulator();
      addTearDown(simulator.dispose);

      const FogDiscoverySpot custom = FogDiscoverySpot(
        id: 'custom_1',
        lat: 37.5451,
        lng: 127.0552,
        dongName: '성수2가3동',
      );

      final DemoPassiveDiscoveryEvent? first = simulator.triggerCustomDiscovery(
        spot: custom,
        triggerKind: DemoPassiveTriggerKind.fogWalkNudge,
      );
      final DemoPassiveDiscoveryEvent? dup = simulator.triggerCustomDiscovery(
        spot: custom,
      );

      expect(first, isNotNull);
      expect(first!.triggerKind, DemoPassiveTriggerKind.fogWalkNudge);
      expect(first.spot.discoveredAtMs, isNotNull);
      expect(dup, isNull);
      expect(simulator.discoveredSpots.length, 1);
    });

    test(
      'simulateDwellDiscovery는 지연 발동하고 cancelPending 시 null로 완료한다',
      () async {
        final DemoPassiveSimulator simulator = DemoPassiveSimulator();
        addTearDown(simulator.dispose);

        final DemoPassiveDiscoveryEvent? completed = await simulator
            .simulateDwellDiscovery(
              delay: const Duration(milliseconds: 20),
              nowMs: 4200,
            );
        expect(completed, isNotNull);
        expect(completed!.spot.discoveredAtMs, 4200);
        expect(simulator.discoveredSpots.length, 1);

        final Future<DemoPassiveDiscoveryEvent?> pendingFuture = simulator
            .simulateDwellDiscovery(delay: const Duration(seconds: 10));
        simulator.cancelPending();

        expect(await pendingFuture, isNull);
        expect(simulator.discoveredSpots.length, 1);
      },
    );

    test('removeDiscoveredSpot는 존재하는 스팟만 제거하고 결과를 반환한다', () {
      final DemoPassiveSimulator simulator = DemoPassiveSimulator();
      addTearDown(simulator.dispose);

      final DemoPassiveDiscoveryEvent event = simulator.triggerNextDiscovery()!;
      expect(simulator.removeDiscoveredSpot('missing_id'), isFalse);
      expect(simulator.removeDiscoveredSpot(event.spot.id), isTrue);
      expect(simulator.discoveredSpots, isEmpty);
      expect(simulator.removeDiscoveredSpot(event.spot.id), isFalse);
    });
  });
}

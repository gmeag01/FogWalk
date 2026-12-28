import 'dart:async';

import 'package:app/app_dependencies.dart';
import 'package:app/data/models/data_source_mode.dart';
import 'package:app/fog/fog_spot_overlays.dart';
import 'package:app/location/passive_exploration_monitor.dart';
import 'package:app/unlock/model.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakePassiveBridge implements PassiveBridge {
  final StreamController<PassiveRawEvent> _controller =
      StreamController<PassiveRawEvent>.broadcast();

  bool monitoring = false;
  final List<FogDiscoverySpot> notifiedDiscoveries = <FogDiscoverySpot>[];
  final List<String?> notifiedWalkPrompts = <String?>[];
  final List<FogDiscoverySpot> pendingToDrain = <FogDiscoverySpot>[];
  List<String> syncedVisitedDongs = <String>[];

  @override
  Stream<PassiveRawEvent> get events => _controller.stream;

  @override
  Future<bool> startPassiveMonitoring() async {
    monitoring = true;
    return true;
  }

  @override
  Future<void> stopPassiveMonitoring() async {
    monitoring = false;
  }

  @override
  Future<void> notifyDiscovery(FogDiscoverySpot spot) async {
    notifiedDiscoveries.add(spot);
  }

  @override
  Future<void> notifyWalkPrompt({String? dongName}) async {
    notifiedWalkPrompts.add(dongName);
  }

  @override
  Future<List<FogDiscoverySpot>> drainPendingSpots() async {
    final List<FogDiscoverySpot> copy = List<FogDiscoverySpot>.of(
      pendingToDrain,
    );
    pendingToDrain.clear();
    return copy;
  }

  @override
  Future<void> syncKnownVisitedDongs(List<String> dongNames) async {
    syncedVisitedDongs = List<String>.of(dongNames);
  }

  Future<void> dispose() async {
    await _controller.close();
  }
}

void main() {
  group('PassiveExplorationMonitor (EXP-1 패시브 감지기)', () {
    test('미방문 행정동 5분 체류 시 발견 스팟 저장 및 알림 1회 발송 후 같은 동네 재알림을 막는다', () async {
      final AppDependencies deps = AppDependencies.inMemory();
      addTearDown(deps.dispose);
      final _FakePassiveBridge bridge = _FakePassiveBridge();
      addTearDown(bridge.dispose);

      int spotUpdates = 0;
      final PassiveExplorationMonitor monitor = PassiveExplorationMonitor(
        dependencies: deps,
        bridge: bridge,
        onSpotsChanged: () => spotUpdates++,
      );
      addTearDown(monitor.dispose);

      await monitor.start();
      expect(bridge.monitoring, isTrue);

      // 성수2가3동 (샘플 DB 기본 미방문 동네: 37.5446, 127.0557)
      await monitor.processEvent(
        const PassiveLocationEvent(wallMs: 1000, lat: 37.5446, lng: 127.0557),
      );
      expect(monitor.spots, isEmpty);
      expect(bridge.notifiedDiscoveries, isEmpty);

      // 4분 경과 -> 아직 미달
      await monitor.processEvent(
        const PassiveLocationEvent(
          wallMs: 1000 + 4 * 60 * 1000,
          lat: 37.5446,
          lng: 127.0557,
        ),
      );
      expect(monitor.spots, isEmpty);

      // 5분 경과 -> 스팟 저장 + 알림 1회
      await monitor.processEvent(
        const PassiveLocationEvent(
          wallMs: 1000 + 5 * 60 * 1000,
          lat: 37.5446,
          lng: 127.0557,
        ),
      );
      expect(monitor.spots.length, 1);
      expect(monitor.spots.first.dongName, '성수2가3동');
      expect(bridge.notifiedDiscoveries.length, 1);
      expect(spotUpdates, 1);

      // 같은 동네에서 10분 더 머물러도 1회 쿨다운으로 재알림하지 않음
      await monitor.processEvent(
        const PassiveLocationEvent(
          wallMs: 1000 + 15 * 60 * 1000,
          lat: 37.5446,
          lng: 127.0557,
        ),
      );
      expect(bridge.notifiedDiscoveries.length, 1);
    });

    test('미해금 안개 위 3분 도보 시 유도 알림을 보내고, 무시 시 3시간 쿨다운을 적용한다', () async {
      final AppDependencies deps = AppDependencies.inMemory();
      addTearDown(deps.dispose);
      final _FakePassiveBridge bridge = _FakePassiveBridge();
      addTearDown(bridge.dispose);

      // 기존 방문 동네(unlockedCells > 0) 조건을 만들기 위해 다른 칸을 하나 해금해 둔다.
      final int unlockedCell = deps.cellResolver.cellAt(37.5456, 127.0567, 10);
      await deps.conquestService.recordUnlockedCell(
        cellRes10: unlockedCell,
        firstAtMs: 100,
        source: DataSourceMode.real,
        centerLat: 37.5456,
        centerLng: 127.0567,
      );

      final PassiveExplorationMonitor monitor = PassiveExplorationMonitor(
        dependencies: deps,
        bridge: bridge,
      );
      addTearDown(monitor.dispose);
      await monitor.start();

      // 미해금 칸 위치 수신 후 WALKING 시작
      await monitor.processEvent(
        const PassiveLocationEvent(wallMs: 10_000, lat: 37.5446, lng: 127.0557),
      );
      await monitor.processEvent(
        const PassiveActivityEvent(wallMs: 10_000, kind: ActivityKind.walking),
      );
      expect(bridge.notifiedWalkPrompts, isEmpty);

      // 3분 도보 지속 -> 유도 알림 1회 발송
      await monitor.processEvent(
        const PassiveActivityEvent(
          wallMs: 10_000 + 3 * 60 * 1000,
          kind: ActivityKind.walking,
        ),
      );
      expect(bridge.notifiedWalkPrompts.length, 1);
      expect(bridge.notifiedWalkPrompts.first, '성수2가3동');

      // 1시간 뒤 다시 3분 걸어도 3시간 쿨다운 중이므로 재알림 금지
      await monitor.processEvent(
        const PassiveActivityEvent(
          wallMs: 10_000 + 60 * 60 * 1000,
          kind: ActivityKind.walking,
        ),
      );
      await monitor.processEvent(
        const PassiveActivityEvent(
          wallMs: 10_000 + 63 * 60 * 1000,
          kind: ActivityKind.walking,
        ),
      );
      expect(bridge.notifiedWalkPrompts.length, 1);

      // 3시간 경과 후에는 다시 유도 알림 가능
      await monitor.processEvent(
        const PassiveActivityEvent(
          wallMs: 10_000 + 3 * 60 * 60 * 1000 + 1000,
          kind: ActivityKind.walking,
        ),
      );
      await monitor.processEvent(
        const PassiveActivityEvent(
          wallMs: 10_000 + 3 * 60 * 60 * 1000 + 4 * 60 * 1000,
          kind: ActivityKind.walking,
        ),
      );
      expect(bridge.notifiedWalkPrompts.length, 2);
    });

    test('프로세스 사망 중 네이티브가 저장한 스팟을 start() 시 복원한다', () async {
      final AppDependencies deps = AppDependencies.inMemory();
      addTearDown(deps.dispose);
      final _FakePassiveBridge bridge = _FakePassiveBridge()
        ..pendingToDrain.add(
          const FogDiscoverySpot(
            id: 'native_recovered_1',
            lat: 37.5446,
            lng: 127.0557,
            dongName: '성수2가3동',
            discoveredAtMs: 5000,
          ),
        );
      addTearDown(bridge.dispose);

      final PassiveExplorationMonitor monitor = PassiveExplorationMonitor(
        dependencies: deps,
        bridge: bridge,
      );
      addTearDown(monitor.dispose);
      await monitor.start();

      expect(monitor.spots.length, 1);
      expect(monitor.spots.first.id, 'native_recovered_1');
      expect(bridge.pendingToDrain, isEmpty);
    });
  });
}

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../fog/fog_models.dart';
import '../fog/fog_spot_overlays.dart';

/// 데모 모드 패시브 발견 시뮬레이션의 발동 유형.
enum DemoPassiveTriggerKind {
  /// 미방문 동네 5분 체류 감지.
  newDongDwell,

  /// 기존 동네 내 미해금 안개 칸 3분 이상 도보 감지.
  fogWalkNudge,
}

/// 패시브 발견 시뮬레이션이 발생시키는 스팟·알림 이벤트.
final class DemoPassiveDiscoveryEvent {
  const DemoPassiveDiscoveryEvent({
    required this.spot,
    required this.triggerKind,
    required this.notificationTitle,
    required this.notificationBody,
  });

  final FogDiscoverySpot spot;
  final DemoPassiveTriggerKind triggerKind;
  final String notificationTitle;
  final String notificationBody;
}

/// 1. 18. 시연 및 오프라인 폴백용 패시브 발견 시뮬레이터 & 추천 샘플 데이터 제공기.
final class DemoPassiveSimulator {
  DemoPassiveSimulator({this.onDiscovered});

  final void Function(DemoPassiveDiscoveryEvent event)? onDiscovered;

  final ValueNotifier<List<FogDiscoverySpot>> discoveredSpotsNotifier =
      ValueNotifier<List<FogDiscoverySpot>>(const <FogDiscoverySpot>[]);
  final ValueNotifier<DemoPassiveDiscoveryEvent?> latestEventNotifier =
      ValueNotifier<DemoPassiveDiscoveryEvent?>(null);

  Timer? _pendingTimer;
  Completer<DemoPassiveDiscoveryEvent?>? _pendingCompleter;
  int _nextPresetIndex = 0;
  bool _disposed = false;

  List<FogDiscoverySpot> get discoveredSpots => discoveredSpotsNotifier.value;

  /// 성수·서울숲·뚝섬 일대 추천 스팟 3단계(`hidden`/`rising`/`hot`) 샘플 목록.
  static List<FogRecommendedSpot> sampleRecommendedSpots() {
    return List<FogRecommendedSpot>.unmodifiable(<FogRecommendedSpot>[
      FogRecommendedSpot(
        id: 'demo_rec_seoul_forest_alley',
        lat: 37.5458,
        lng: 127.0439,
        placeName: '서울숲 작은 골목 벤치',
        pinCount: 1,
        dongName: '성수1가1동',
      ),
      FogRecommendedSpot(
        id: 'demo_rec_ttukseom_rooftop',
        lat: 37.5478,
        lng: 127.0482,
        placeName: '뚝섬역 조용한 전망 쉼터',
        pinCount: 2,
        dongName: '성수1가2동',
      ),
      FogRecommendedSpot(
        id: 'demo_rec_yeonmujang_book',
        lat: 37.5432,
        lng: 127.0534,
        placeName: '연무장길 독립서점',
        pinCount: 3,
        dongName: '성수2가1동',
      ),
      FogRecommendedSpot(
        id: 'demo_rec_seongsu_roastery',
        lat: 37.5469,
        lng: 127.0576,
        placeName: '성수동 골목 로스터리',
        pinCount: 4,
        dongName: '성수2가3동',
      ),
      FogRecommendedSpot(
        id: 'demo_rec_yeonmujang_cafe',
        lat: 37.5446,
        lng: 127.0557,
        placeName: '성수역 앞 카페 거리',
        pinCount: 7,
        dongName: '성수2가3동',
      ),
      FogRecommendedSpot(
        id: 'demo_rec_seoul_forest_plaza',
        lat: 37.5443,
        lng: 127.0462,
        placeName: '서울숲 중앙 잔디 광장',
        pinCount: 5,
        dongName: '성수1가1동',
      ),
      FogRecommendedSpot(
        id: 'demo_rec_songjeong_walk',
        lat: 37.5486,
        lng: 127.0615,
        placeName: '송정동 뚝방길 산책로',
        pinCount: 2,
        dongName: '송정동',
      ),
    ]);
  }

  /// 지정된 Viewport BBox 안의 데모 추천 스팟만 필터링해 반환한다.
  static List<FogRecommendedSpot> sampleRecommendedSpotsInBounds(
    FogBounds bounds,
  ) {
    return sampleRecommendedSpots()
        .where((FogRecommendedSpot spot) => bounds.contains(spot.lat, spot.lng))
        .toList(growable: false);
  }

  /// 데모 시연용 패시브 발견 프리셋 3종.
  static List<DemoPassiveDiscoveryEvent> defaultDiscoveryPresets() {
    return const <DemoPassiveDiscoveryEvent>[
      DemoPassiveDiscoveryEvent(
        spot: FogDiscoverySpot(
          id: 'demo_disc_seongsu1_2',
          lat: 37.5472,
          lng: 127.0475,
          dongName: '성수1가2동',
          title: '새 동네 발견 · 성수1가2동',
        ),
        triggerKind: DemoPassiveTriggerKind.newDongDwell,
        notificationTitle: '새로운 동네를 발견했어요!',
        notificationBody: '성수1가2동에서 5분 체류했어요. 탐험을 켜고 안개를 걷어 보세요.',
      ),
      DemoPassiveDiscoveryEvent(
        spot: FogDiscoverySpot(
          id: 'demo_disc_seongsu2_3_alley',
          lat: 37.5453,
          lng: 127.0588,
          dongName: '성수2가3동',
          title: '미해금 구역 · 연무장 동쪽 골목',
        ),
        triggerKind: DemoPassiveTriggerKind.fogWalkNudge,
        notificationTitle: '안개 속을 걷고 계시네요!',
        notificationBody: '성수2가3동 미해금 골목을 3분 이상 걸었어요. 지금 탐험을 켜볼까요?',
      ),
      DemoPassiveDiscoveryEvent(
        spot: FogDiscoverySpot(
          id: 'demo_disc_songjeong_trail',
          lat: 37.5485,
          lng: 127.0612,
          dongName: '송정동',
          title: '새 동네 발견 · 송정동 뚝방길',
        ),
        triggerKind: DemoPassiveTriggerKind.newDongDwell,
        notificationTitle: '새로운 동네를 발견했어요!',
        notificationBody: '송정동에서 5분 체류했어요. 탐험 모드로 뚝방길 안개를 열어 보세요.',
      ),
    ];
  }

  /// 아직 발견되지 않은 다음 프리셋 스팟을 즉시 발동한다. 모두 발견됐으면 `null`.
  DemoPassiveDiscoveryEvent? triggerNextDiscovery({int? nowMs}) {
    if (_disposed) return null;
    final List<DemoPassiveDiscoveryEvent> presets = defaultDiscoveryPresets();
    final Set<String> existingIds = discoveredSpots
        .map((FogDiscoverySpot spot) => spot.id)
        .toSet();

    while (_nextPresetIndex < presets.length) {
      final DemoPassiveDiscoveryEvent preset = presets[_nextPresetIndex++];
      if (existingIds.contains(preset.spot.id)) {
        continue;
      }
      final int timestampMs = nowMs ?? DateTime.now().millisecondsSinceEpoch;
      final DemoPassiveDiscoveryEvent event = DemoPassiveDiscoveryEvent(
        spot: preset.spot.copyWith(discoveredAtMs: timestampMs),
        triggerKind: preset.triggerKind,
        notificationTitle: preset.notificationTitle,
        notificationBody: preset.notificationBody,
      );
      _recordEvent(event);
      return event;
    }
    return null;
  }

  /// 사용자 지정 스팟을 패시브 발견 마커로 즉시 추가한다. 동일 ID가 이미 있으면 `null`.
  DemoPassiveDiscoveryEvent? triggerCustomDiscovery({
    required FogDiscoverySpot spot,
    DemoPassiveTriggerKind triggerKind = DemoPassiveTriggerKind.newDongDwell,
    String? notificationTitle,
    String? notificationBody,
  }) {
    if (_disposed) return null;
    final bool exists = discoveredSpots.any(
      (FogDiscoverySpot item) => item.id == spot.id,
    );
    if (exists) return null;

    final FogDiscoverySpot stamped = spot.discoveredAtMs == null
        ? spot.copyWith(discoveredAtMs: DateTime.now().millisecondsSinceEpoch)
        : spot;
    final DemoPassiveDiscoveryEvent event = DemoPassiveDiscoveryEvent(
      spot: stamped,
      triggerKind: triggerKind,
      notificationTitle: notificationTitle ?? '새로운 곳을 발견했어요!',
      notificationBody:
          notificationBody ?? '${stamped.dongName}의 안개를 탐험 모드로 걷어 보세요.',
    );
    _recordEvent(event);
    return event;
  }

  /// 지정된 지연 시간 뒤 다음 프리셋 발견 이벤트를 발생시킨다.
  Future<DemoPassiveDiscoveryEvent?> simulateDwellDiscovery({
    Duration delay = const Duration(seconds: 2),
    int? nowMs,
  }) {
    cancelPending();
    if (_disposed) {
      return Future<DemoPassiveDiscoveryEvent?>.value(null);
    }
    final Completer<DemoPassiveDiscoveryEvent?> completer =
        Completer<DemoPassiveDiscoveryEvent?>();
    _pendingCompleter = completer;
    _pendingTimer = Timer(delay, () {
      _pendingTimer = null;
      _pendingCompleter = null;
      final DemoPassiveDiscoveryEvent? event = triggerNextDiscovery(
        nowMs: nowMs,
      );
      if (!completer.isCompleted) {
        completer.complete(event);
      }
    });
    return completer.future;
  }

  /// 탐험 ON으로 해당 스팟을 해금했을 때 발견 마커 목록에서 제거한다.
  bool removeDiscoveredSpot(String spotId) {
    if (_disposed) return false;
    final List<FogDiscoverySpot> current = discoveredSpots;
    final List<FogDiscoverySpot> next = current
        .where((FogDiscoverySpot spot) => spot.id != spotId)
        .toList(growable: false);
    if (next.length == current.length) return false;
    discoveredSpotsNotifier.value = List<FogDiscoverySpot>.unmodifiable(next);
    return true;
  }

  /// 대기 중인 체류 시뮬레이션 타이머를 취소한다.
  void cancelPending() {
    _pendingTimer?.cancel();
    _pendingTimer = null;
    final Completer<DemoPassiveDiscoveryEvent?>? completer = _pendingCompleter;
    _pendingCompleter = null;
    if (completer != null && !completer.isCompleted) {
      completer.complete(null);
    }
  }

  /// 시뮬레이션 상태를 초기화해 프리셋을 처음부터 다시 재생할 수 있게 한다.
  void reset() {
    cancelPending();
    if (_disposed) return;
    _nextPresetIndex = 0;
    discoveredSpotsNotifier.value = const <FogDiscoverySpot>[];
    latestEventNotifier.value = null;
  }

  void _recordEvent(DemoPassiveDiscoveryEvent event) {
    final List<FogDiscoverySpot> next = List<FogDiscoverySpot>.unmodifiable(
      <FogDiscoverySpot>[...discoveredSpots, event.spot],
    );
    discoveredSpotsNotifier.value = next;
    latestEventNotifier.value = event;
    onDiscovered?.call(event);
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    cancelPending();
    discoveredSpotsNotifier.dispose();
    latestEventNotifier.dispose();
  }
}

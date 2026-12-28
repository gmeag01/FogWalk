import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';

import '../app_dependencies.dart';
import '../conquest/conquest_models.dart';
import '../data/models/data_source_mode.dart';
import '../fog/fog_spot_overlays.dart';
import '../unlock/model.dart';

/// 네이티브 패시브 감지기가 전달하는 원시 위치/활동 이벤트.
sealed class PassiveRawEvent {
  const PassiveRawEvent({required this.wallMs});

  final int wallMs;

  static PassiveRawEvent? tryParseJsonLine(String rawLine) {
    try {
      final Object? decoded = jsonDecode(rawLine);
      if (decoded is! Map) return null;
      final String? type = decoded['type'] as String?;
      final int wallMs =
          (decoded['wallMs'] as num?)?.toInt() ??
          DateTime.now().millisecondsSinceEpoch;
      if (type == 'loc') {
        final double? lat = (decoded['lat'] as num?)?.toDouble();
        final double? lng = (decoded['lng'] as num?)?.toDouble();
        final double accuracyM = (decoded['acc'] as num?)?.toDouble() ?? 999.0;
        final bool isMock = (decoded['mock'] as bool?) ?? false;
        if (lat == null || lng == null) return null;
        return PassiveLocationEvent(
          wallMs: wallMs,
          lat: lat,
          lng: lng,
          accuracyM: accuracyM,
          isMock: isMock,
        );
      }
      if (type == 'act') {
        final String? kindRaw = decoded['kind'] as String?;
        final ActivityKind? kind = _parseActivityKind(kindRaw);
        if (kind == null) return null;
        return PassiveActivityEvent(wallMs: wallMs, kind: kind);
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  static ActivityKind? _parseActivityKind(String? raw) {
    return switch (raw) {
      'WALKING' => ActivityKind.walking,
      'ON_FOOT' => ActivityKind.onFoot,
      'RUNNING' => ActivityKind.running,
      'IN_VEHICLE' => ActivityKind.inVehicle,
      'ON_BICYCLE' => ActivityKind.onBicycle,
      'STILL' => ActivityKind.still,
      _ => null,
    };
  }
}

final class PassiveLocationEvent extends PassiveRawEvent {
  const PassiveLocationEvent({
    required super.wallMs,
    required this.lat,
    required this.lng,
    this.accuracyM = 20.0,
    this.isMock = false,
  });

  final double lat;
  final double lng;
  final double accuracyM;
  final bool isMock;
}

final class PassiveActivityEvent extends PassiveRawEvent {
  const PassiveActivityEvent({required super.wallMs, required this.kind});

  final ActivityKind kind;
}

/// Android `fog/passive` 및 `fog/passive_events` 플랫폼 채널 추상화.
abstract interface class PassiveBridge {
  Stream<PassiveRawEvent> get events;

  Future<bool> startPassiveMonitoring();

  Future<void> stopPassiveMonitoring();

  Future<void> notifyDiscovery(FogDiscoverySpot spot);

  Future<void> notifyWalkPrompt({String? dongName});

  Future<List<FogDiscoverySpot>> drainPendingSpots();

  Future<void> syncKnownVisitedDongs(List<String> dongNames);
}

final class MethodChannelPassiveBridge implements PassiveBridge {
  MethodChannelPassiveBridge({
    MethodChannel? methodChannel,
    EventChannel? eventChannel,
  }) : _methodChannel = methodChannel ?? const MethodChannel('fog/passive'),
       _eventChannel = eventChannel ?? const EventChannel('fog/passive_events');

  final MethodChannel _methodChannel;
  final EventChannel _eventChannel;

  @override
  Stream<PassiveRawEvent> get events => _eventChannel
      .receiveBroadcastStream()
      .where((event) => event is String)
      .map((event) => PassiveRawEvent.tryParseJsonLine(event as String))
      .where((event) => event != null)
      .cast<PassiveRawEvent>();

  @override
  Future<bool> startPassiveMonitoring() async {
    try {
      final bool? ok = await _methodChannel.invokeMethod<bool>(
        'startPassiveMonitoring',
      );
      return ok ?? false;
    } on MissingPluginException {
      return false;
    }
  }

  @override
  Future<void> stopPassiveMonitoring() async {
    try {
      await _methodChannel.invokeMethod<void>('stopPassiveMonitoring');
    } on MissingPluginException {
      // 비-Android 환경에서는 무시한다.
    }
  }

  @override
  Future<void> notifyDiscovery(FogDiscoverySpot spot) async {
    try {
      await _methodChannel.invokeMethod<void>(
        'notifyDiscovery',
        <String, Object?>{
          'id': spot.id,
          'dongName': spot.dongName,
          'title': spot.title,
        },
      );
    } on MissingPluginException {
      // 비-Android 환경에서는 무시한다.
    }
  }

  @override
  Future<void> notifyWalkPrompt({String? dongName}) async {
    try {
      await _methodChannel.invokeMethod<void>(
        'notifyWalkPrompt',
        <String, Object?>{'dongName': dongName},
      );
    } on MissingPluginException {
      // 비-Android 환경에서는 무시한다.
    }
  }

  @override
  Future<List<FogDiscoverySpot>> drainPendingSpots() async {
    try {
      final List<Object?>? raw = await _methodChannel.invokeListMethod<Object?>(
        'drainPendingSpots',
      );
      if (raw == null) return const <FogDiscoverySpot>[];
      final List<FogDiscoverySpot> out = <FogDiscoverySpot>[];
      for (final Object? item in raw) {
        if (item is! Map) continue;
        final String? id = item['id'] as String?;
        final double? lat = (item['lat'] as num?)?.toDouble();
        final double? lng = (item['lng'] as num?)?.toDouble();
        final String? dongName = item['dongName'] as String?;
        if (id == null || lat == null || lng == null || dongName == null) {
          continue;
        }
        out.add(
          FogDiscoverySpot(
            id: id,
            lat: lat,
            lng: lng,
            dongName: dongName,
            discoveredAtMs: (item['discoveredAtMs'] as num?)?.toInt(),
            title: item['title'] as String?,
          ),
        );
      }
      return out;
    } on MissingPluginException {
      return const <FogDiscoverySpot>[];
    }
  }

  @override
  Future<void> syncKnownVisitedDongs(List<String> dongNames) async {
    try {
      await _methodChannel.invokeMethod<void>(
        'syncKnownVisitedDongs',
        <String, Object?>{'dongNames': dongNames},
      );
    } on MissingPluginException {
      // 비-Android 환경에서는 무시한다.
    }
  }
}

/// EXP-1 백그라운드 저전력 패시브 감지기 (Flutter 판정 계층).
///
/// - 트리거 ①: 미방문 행정동 5분 체류 -> 발견 스팟 저장 + 알림 (동네 첫 방문 1회 쿨다운)
/// - 트리거 ②: 기존 동네 내 미해금 안개 위 3분 이상 도보 -> 탐험 유도 알림 (무시 시 3시간 쿨다운)
/// - 알림을 무시해도 고정밀 탐험으로 자동 전환하지 않는다.
final class PassiveExplorationMonitor {
  PassiveExplorationMonitor({
    required this.dependencies,
    PassiveBridge? bridge,
    this.onSpotsChanged,
  }) : _bridge = bridge ?? MethodChannelPassiveBridge();

  static const int discoveryStayMs = 5 * 60 * 1000;
  static const int walkPromptMs = 3 * 60 * 1000;
  static const int walkPromptCooldownMs = 3 * 60 * 60 * 1000;

  final AppDependencies dependencies;
  final PassiveBridge _bridge;
  final void Function()? onSpotsChanged;

  final List<FogDiscoverySpot> _spots = <FogDiscoverySpot>[];
  final Set<String> _notifiedDongCodes = <String>{};

  StreamSubscription<PassiveRawEvent>? _subscription;
  bool _running = false;
  bool _nativeActive = false;
  bool _disposed = false;

  String? _stayDongCode;
  int _staySinceMs = 0;

  bool _isWalkingActivity = false;
  int _walkSinceMs = 0;
  int _lastWalkPromptAtMs = 0;
  ({double lat, double lng, String? dongName, bool isUnlockedCell})?
  _lastLocationState;

  bool get isRunning => _running;
  List<FogDiscoverySpot> get spots =>
      List<FogDiscoverySpot>.unmodifiable(_spots);

  Future<void> start() async {
    if (_disposed || _running) return;
    _running = true;

    final List<FogDiscoverySpot> recovered = await _bridge.drainPendingSpots();
    if (recovered.isNotEmpty) {
      for (final FogDiscoverySpot spot in recovered) {
        if (_spots.every((s) => s.id != spot.id)) {
          _spots.add(spot);
        }
      }
      onSpotsChanged?.call();
    }

    await _syncVisitedDongsToNative();
    await _cancelSubscriptionSafely();
    final bool started = await _bridge.startPassiveMonitoring();
    if (!started || _disposed || !_running) {
      _nativeActive = false;
      return;
    }
    _nativeActive = true;
    _subscription = _bridge.events.listen(
      (PassiveRawEvent event) {
        unawaited(processEvent(event));
      },
      onError: (Object _) {
        // 비-Android 환경 또는 채널 종료 시 안전하게 무시한다.
      },
    );
  }

  Future<void> _cancelSubscriptionSafely() async {
    final StreamSubscription<PassiveRawEvent>? sub = _subscription;
    _subscription = null;
    if (sub == null) return;
    try {
      await sub.cancel();
    } on MissingPluginException {
      // 비-Android 환경에서는 무시한다.
    } catch (_) {
      // 채널 해제 오류 무시
    }
  }

  Future<void> stop() async {
    if (!_running) return;
    _running = false;
    final bool wasNativeActive = _nativeActive;
    _nativeActive = false;
    await _cancelSubscriptionSafely();
    _stayDongCode = null;
    _staySinceMs = 0;
    _walkSinceMs = 0;
    _isWalkingActivity = false;
    if (wasNativeActive) {
      await _bridge.stopPassiveMonitoring();
    }
  }

  Future<void> _syncVisitedDongsToNative() async {
    final ConquestSummary summary = await dependencies.conquestService
        .getConquestSummary(DataSourceMode.real);
    final List<String> visitedNames = summary.dongProgress
        .where((d) => d.unlockedReachableCells > 0)
        .map((d) => d.dongName)
        .toList();
    await _bridge.syncKnownVisitedDongs(visitedNames);
  }

  Future<void> processEvent(PassiveRawEvent event) async {
    if (_disposed) return;
    switch (event) {
      case PassiveLocationEvent(:final lat, :final lng, :final isMock):
        if (isMock) return;
        await _handleLocation(lat: lat, lng: lng, wallMs: event.wallMs);
      case PassiveActivityEvent(:final kind):
        await _handleActivity(kind: kind, wallMs: event.wallMs);
    }
  }

  Future<void> _handleLocation({
    required double lat,
    required double lng,
    required int wallMs,
  }) async {
    final DongConquestProgress? dong = await dependencies.conquestService
        .getProgressAtPoint(lat: lat, lng: lng, source: DataSourceMode.real);
    final int cellRes10 = dependencies.cellResolver.cellAt(lat, lng, 10);
    final Set<int> unlocked = await dependencies.cellRepository
        .getAllUnlockedCellIds(DataSourceMode.real);
    final bool isUnlockedCell = unlocked.contains(cellRes10);

    _lastLocationState = (
      lat: lat,
      lng: lng,
      dongName: dong?.dongName,
      isUnlockedCell: isUnlockedCell,
    );

    if (dong != null &&
        dong.unlockedReachableCells == 0 &&
        !_notifiedDongCodes.contains(dong.dongCode)) {
      if (_stayDongCode != dong.dongCode || _staySinceMs <= 0) {
        _stayDongCode = dong.dongCode;
        _staySinceMs = wallMs;
      } else if (wallMs - _staySinceMs >= discoveryStayMs) {
        _notifiedDongCodes.add(dong.dongCode);
        _stayDongCode = null;
        _staySinceMs = 0;
        final FogDiscoverySpot spot = FogDiscoverySpot(
          id: 'passive_${dong.dongCode}_$wallMs',
          lat: lat,
          lng: lng,
          dongName: dong.dongName,
          discoveredAtMs: wallMs,
        );
        _spots.add(spot);
        onSpotsChanged?.call();
        await _bridge.notifyDiscovery(spot);
      }
    } else {
      _stayDongCode = null;
      _staySinceMs = 0;
    }

    await _evaluateWalkPrompt(wallMs: wallMs);
  }

  Future<void> _handleActivity({
    required ActivityKind kind,
    required int wallMs,
  }) async {
    final bool walking =
        kind == ActivityKind.walking || kind == ActivityKind.onFoot;
    if (!walking) {
      _isWalkingActivity = false;
      _walkSinceMs = 0;
      return;
    }
    _isWalkingActivity = true;
    await _evaluateWalkPrompt(wallMs: wallMs);
  }

  Future<void> _evaluateWalkPrompt({required int wallMs}) async {
    final loc = _lastLocationState;
    if (!_isWalkingActivity || loc == null || loc.isUnlockedCell) {
      _walkSinceMs = 0;
      return;
    }
    if (_walkSinceMs <= 0) {
      _walkSinceMs = wallMs;
      return;
    }
    if (wallMs - _walkSinceMs >= walkPromptMs) {
      final bool cooldownPassed =
          _lastWalkPromptAtMs <= 0 ||
          wallMs - _lastWalkPromptAtMs >= walkPromptCooldownMs;
      if (cooldownPassed) {
        _lastWalkPromptAtMs = wallMs;
        _walkSinceMs = 0;
        await _bridge.notifyWalkPrompt(dongName: loc.dongName);
      }
    }
  }

  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    await stop();
  }
}

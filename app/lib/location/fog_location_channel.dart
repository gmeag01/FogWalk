import 'dart:convert';

import 'package:flutter/services.dart';

/// 단발성 현재 위치 측정 결과 (`getCurrentLocation`, 설계 5-7 Step 2).
final class CurrentLocationFix {
  const CurrentLocationFix({
    required this.lat,
    required this.lng,
    required this.accuracyM,
    required this.fixedAtMs,
    required this.elapsedMs,
    required this.isMock,
  });

  final double lat;
  final double lng;
  final double accuracyM;
  final int fixedAtMs;
  final int elapsedMs;
  final bool isMock;

  /// 설계 5-7: 정확도 30m 이하일 때만 자동 확정, 초과 시 100m 오차 원 내 수동 조정 유도.
  bool get meetsPinAccuracy => accuracyM <= 30.0;
}

/// 로드맵 5-1 JSONL 형식(`loc` / `step` / `act`)의 파싱된 네이티브 이벤트.
final class NativeTraceSample {
  const NativeTraceSample({
    required this.type,
    required this.tMs,
    required this.rawJsonLine,
    this.lat,
    this.lng,
    this.accuracyM,
    this.isMock,
    this.stepCount,
    this.activityKind,
  });

  final String type;
  final int tMs;
  final String rawJsonLine;
  final double? lat;
  final double? lng;
  final double? accuracyM;
  final bool? isMock;
  final int? stepCount;
  final String? activityKind;

  static NativeTraceSample? tryParse(String rawLine) {
    try {
      final Object? decoded = jsonDecode(rawLine);
      if (decoded is! Map) {
        return null;
      }
      final String? type = decoded['type'] as String?;
      final num? t = decoded['t'] as num?;
      if (type == null || t == null) {
        return null;
      }
      return NativeTraceSample(
        type: type,
        tMs: t.toInt(),
        rawJsonLine: rawLine,
        lat: (decoded['lat'] as num?)?.toDouble(),
        lng: (decoded['lng'] as num?)?.toDouble(),
        accuracyM: (decoded['acc'] as num?)?.toDouble(),
        isMock: decoded['mock'] as bool?,
        stepCount: (decoded['n'] as num?)?.toInt(),
        activityKind: decoded['kind'] as String?,
      );
    } catch (_) {
      return null;
    }
  }
}

/// 로드맵 5-3 플랫폼 채널 클라이언트 (`fog/trace`, `fog/location`).
class FogLocationChannel {
  FogLocationChannel({MethodChannel? methodChannel, EventChannel? eventChannel})
    : _methodChannel = methodChannel ?? const MethodChannel('fog/location'),
      _eventChannel = eventChannel ?? const EventChannel('fog/trace');

  final MethodChannel _methodChannel;
  final EventChannel _eventChannel;

  /// 포그라운드 위치·걸음 스트림 (`EventChannel("fog/trace")`).
  Stream<NativeTraceSample> get traceStream => _eventChannel
      .receiveBroadcastStream()
      .where((event) => event is String)
      .map((event) => NativeTraceSample.tryParse(event as String))
      .where((sample) => sample != null)
      .cast<NativeTraceSample>();

  Future<bool> startTracking() async {
    final bool? started = await _methodChannel.invokeMethod<bool>(
      'startTracking',
    );
    return started ?? false;
  }

  Future<bool> stopTracking() async {
    final bool? stopped = await _methodChannel.invokeMethod<bool>(
      'stopTracking',
    );
    return stopped ?? false;
  }

  Future<bool> isTracking() async {
    final bool? running = await _methodChannel.invokeMethod<bool>('isTracking');
    return running ?? false;
  }

  /// 설계 5-7 Step 2: 최대 15초 대기로 정밀 현재 위치를 1회 측정한다.
  Future<CurrentLocationFix?> getCurrentLocation({
    int timeoutMs = 15000,
  }) async {
    final Map<Object?, Object?>? raw = await _methodChannel
        .invokeMapMethod<Object?, Object?>(
          'getCurrentLocation',
          <String, Object?>{'timeoutMs': timeoutMs},
        );
    if (raw == null) {
      return null;
    }
    return CurrentLocationFix(
      lat: (raw['lat'] as num).toDouble(),
      lng: (raw['lng'] as num).toDouble(),
      accuracyM: (raw['accuracyM'] as num).toDouble(),
      fixedAtMs: (raw['fixedAtMs'] as num).toInt(),
      elapsedMs: (raw['elapsedMs'] as num).toInt(),
      isMock: (raw['isMock'] as bool?) ?? false,
    );
  }

  /// 삼성 절전 예외 안내 시 시스템 배터리 최적화 설정 화면을 연다.
  Future<void> openBatteryOptimizationSettings() async {
    await _methodChannel.invokeMethod<void>('openBatteryOptimizationSettings');
  }
}

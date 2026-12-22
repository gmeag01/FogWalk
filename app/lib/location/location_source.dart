import 'dart:async';

import 'package:flutter/services.dart';

import '../unlock/model.dart';
import '../unlock/trace_io.dart';
import 'fog_location_channel.dart';

/// 위치·걸음·활동 입력 공통 인터페이스 (설계 5-9: 실제 GPS와 데모 재생을 교체 가능하게 분리).
abstract interface class LocationSource {
  Stream<TraceEvent> get events;
  LocationSample? get latestLocation;
  bool get isRunning;

  Future<void> start();
  Future<void> stop();
  Future<void> dispose();
}

/// Android 네이티브 포그라운드 서비스(`fog/trace`, `fog/location`) 기반 [LocationSource].
final class NativeLocationSource implements LocationSource {
  NativeLocationSource(this._channel);

  final FogLocationChannel _channel;
  final StreamController<TraceEvent> _controller =
      StreamController<TraceEvent>.broadcast();

  StreamSubscription<NativeTraceSample>? _subscription;
  LocationSample? _latestLocation;
  bool _running = false;
  bool _nativeAvailable = true;
  bool _disposed = false;

  @override
  Stream<TraceEvent> get events => _controller.stream;

  @override
  LocationSample? get latestLocation => _latestLocation;

  @override
  bool get isRunning => _running;

  @override
  Future<void> start() async {
    if (_disposed || _running) return;
    _running = true;
    _nativeAvailable = true;
    await _cancelSubscriptionSafely();
    try {
      await _channel.startTracking();
    } on MissingPluginException {
      // 비-Android 위젯 테스트 환경에서는 네이티브 플러그인 없이 계속 진행한다.
      _nativeAvailable = false;
      return;
    }
    if (_disposed || !_running) return;
    _subscription = _channel.traceStream.listen(
      (NativeTraceSample sample) {
        if (_disposed || !_running) return;
        try {
          final TraceEvent event = decodeTraceLine(sample.rawJsonLine);
          if (event is LocationSample) {
            _latestLocation = event;
          }
          _controller.add(event);
        } catch (_) {
          // 형식이 맞지 않는 이벤트 라인은 무시한다.
        }
      },
      onError: (Object error, StackTrace stackTrace) {
        if (error is MissingPluginException) {
          _nativeAvailable = false;
          return;
        }
        if (!_disposed && !_controller.isClosed) {
          _controller.addError(error, stackTrace);
        }
      },
    );
  }

  @override
  Future<void> stop() async {
    if (!_running) return;
    _running = false;
    await _cancelSubscriptionSafely();
    if (!_nativeAvailable) return;
    try {
      await _channel.stopTracking();
    } on MissingPluginException {
      // 비-Android 위젯 테스트 환경에서는 무시한다.
    }
  }

  Future<void> _cancelSubscriptionSafely() async {
    final StreamSubscription<NativeTraceSample>? sub = _subscription;
    _subscription = null;
    if (sub == null) return;
    try {
      await sub.cancel();
    } on MissingPluginException {
      // 비-Android 위젯 테스트 환경에서는 무시한다.
    }
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    await stop();
    await _controller.close();
  }
}

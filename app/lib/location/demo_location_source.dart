import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../unlock/model.dart';
import '../unlock/trace_io.dart';
import 'location_source.dart';

/// 에셋 JSONL(`TraceEvent`)을 배속 재생하는 데모 모드용 [LocationSource] (S10, 설계 5-9).
final class DemoLocationSource implements LocationSource {
  DemoLocationSource.fromEvents(
    List<TraceEvent> events, {
    double speedMultiplier = 20.0,
    this.onCompleted,
  }) : _events = List<TraceEvent>.unmodifiable(events),
       _speedMultiplier = speedMultiplier.clamp(1.0, 100.0);

  static const String defaultAssetPath =
      'assets/demo/seongsu_walk_bus_walk.jsonl';

  final List<TraceEvent> _events;
  final void Function()? onCompleted;
  final StreamController<TraceEvent> _controller =
      StreamController<TraceEvent>.broadcast();
  final ValueNotifier<double> _progressNotifier = ValueNotifier<double>(0.0);

  Timer? _timer;
  final Stopwatch _wallClock = Stopwatch();
  int _anchorTraceMs = 0;
  int _nextIndex = 0;
  int? _lastEmittedMs;
  double _speedMultiplier;
  LocationSample? _latestLocation;
  bool _running = false;
  bool _paused = false;
  bool _disposed = false;

  static Future<DemoLocationSource> fromAsset({
    String assetPath = defaultAssetPath,
    double speedMultiplier = 20.0,
    void Function()? onCompleted,
  }) async {
    final String jsonl = await rootBundle.loadString(assetPath);
    final List<TraceEvent> events = decodeTrace(jsonl);
    return DemoLocationSource.fromEvents(
      events,
      speedMultiplier: speedMultiplier,
      onCompleted: onCompleted,
    );
  }

  @override
  Stream<TraceEvent> get events => _controller.stream;

  @override
  LocationSample? get latestLocation => _latestLocation;

  @override
  bool get isRunning => _running;

  bool get isPaused => _paused;
  double get speedMultiplier => _speedMultiplier;
  double get progress => _progressNotifier.value;
  ValueListenable<double> get progressListenable => _progressNotifier;

  @override
  Future<void> start() async {
    if (_disposed || _running) return;
    _running = true;
    _paused = false;
    _nextIndex = 0;
    _lastEmittedMs = null;
    _latestLocation = null;
    _anchorTraceMs = _events.isEmpty ? 0 : _events.first.tMs;
    _wallClock
      ..reset()
      ..start();
    _progressNotifier.value = 0.0;

    if (_events.isEmpty) {
      _running = false;
      _progressNotifier.value = 1.0;
      onCompleted?.call();
      return;
    }

    _scheduleNext(immediate: true);
  }

  void pause() {
    if (_disposed || !_running || _paused) return;
    _paused = true;
    _timer?.cancel();
    _timer = null;
    _wallClock.stop();
  }

  void resume() {
    if (_disposed || !_running || !_paused) return;
    _paused = false;
    _anchorTraceMs = _lastEmittedMs ?? _anchorTraceMs;
    _wallClock
      ..reset()
      ..start();
    _scheduleNext(immediate: true);
  }

  void setSpeed(double multiplier) {
    final double clamped = multiplier.clamp(1.0, 100.0);
    if (_speedMultiplier == clamped) return;
    _speedMultiplier = clamped;
    if (_running && !_paused) {
      _anchorTraceMs = _lastEmittedMs ?? _anchorTraceMs;
      _wallClock
        ..reset()
        ..start();
      _timer?.cancel();
      _timer = null;
      _scheduleNext(immediate: false);
    }
  }

  void _scheduleNext({required bool immediate}) {
    if (_disposed || !_running || _paused) return;
    if (_nextIndex >= _events.length) {
      _finishNaturalCompletion();
      return;
    }

    final int delayMs;
    if (immediate || _lastEmittedMs == null) {
      delayMs = 0;
    } else {
      final int targetTraceOffset = _events[_nextIndex].tMs - _anchorTraceMs;
      final double elapsedTraceOffset =
          _wallClock.elapsedMicroseconds / 1000.0 * _speedMultiplier;
      final double remainingTraceMs = targetTraceOffset - elapsedTraceOffset;
      delayMs = remainingTraceMs <= 0
          ? 0
          : math.max(1, (remainingTraceMs / _speedMultiplier).round());
    }

    if (delayMs == 0) {
      scheduleMicrotask(_emitBatch);
      return;
    }
    _timer = Timer(Duration(milliseconds: delayMs), _emitBatch);
  }

  void _emitBatch() {
    if (_disposed || !_running || _paused) return;
    if (_nextIndex >= _events.length) {
      _finishNaturalCompletion();
      return;
    }

    final double targetTraceMs =
        _anchorTraceMs +
        (_wallClock.elapsedMicroseconds / 1000.0 * _speedMultiplier);
    final int batchLimitMs = math.max(
      _events[_nextIndex].tMs,
      targetTraceMs.floor(),
    );
    while (_nextIndex < _events.length &&
        _events[_nextIndex].tMs <= batchLimitMs) {
      final TraceEvent event = _events[_nextIndex++];
      _lastEmittedMs = event.tMs;
      if (event is LocationSample) {
        _latestLocation = event;
      }
      _controller.add(event);
    }

    if (_nextIndex >= _events.length) {
      _finishNaturalCompletion();
      return;
    }
    _progressNotifier.value = (_nextIndex / _events.length).clamp(0.0, 1.0);
    _scheduleNext(immediate: false);
  }

  void _finishNaturalCompletion() {
    _timer?.cancel();
    _timer = null;
    _wallClock.stop();
    // _running=false를 먼저 반영해야 progressListenable 리스너가 완료 상태를 즉시 감지한다.
    _running = false;
    _paused = false;
    _progressNotifier.value = 1.0;
    if (!_disposed) {
      onCompleted?.call();
    }
  }

  @override
  Future<void> stop() async {
    _timer?.cancel();
    _timer = null;
    _wallClock.stop();
    _running = false;
    _paused = false;
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    await stop();
    _progressNotifier.dispose();
    await _controller.close();
  }
}

// ignore_for_file: prefer_initializing_formals
import 'dart:math' as math;

import 'package:app/unlock/model.dart';

/// 테스트용 이동 기록(`TraceEvent` 목록)을 생성하는 빌더.
class TraceBuilder {
  TraceBuilder({
    double lat = 37.5,
    double lng = 127.0,
    int t0 = 0,
    int seed = 42,
  }) : _lat = lat,
       _lng = lng,
       _tMs = t0,
       _rng = math.Random(seed);

  static const double _latPerM = 1.0 / 110540.0;
  static final double _lngPerM =
      1.0 / (111320.0 * math.cos(37.5 * math.pi / 180.0));

  double _lat;
  double _lng;
  int _tMs;
  final math.Random _rng;
  final List<TraceEvent> _events = [];

  void _moveBy(double northM, double eastM) {
    _lat += northM * _latPerM;
    _lng += eastM * _lngPerM;
  }

  TraceBuilder _moveSegment({
    required double meters,
    required double headingDeg,
    required double speedMps,
    required double stepsPerSec,
    required double accuracyM,
    required int fixEveryMs,
  }) {
    final durationMs = (meters / speedMps * 1000).round();
    final rad = headingDeg * math.pi / 180.0;
    final northPerMs = (speedMps / 1000.0) * math.cos(rad);
    final eastPerMs = (speedMps / 1000.0) * math.sin(rad);

    final startT = _tMs;
    final endT = startT + durationMs;
    var stepCarry = 0.0;

    for (var t = startT + 1000; t <= endT; t += 1000) {
      if (stepsPerSec > 0) {
        stepCarry += stepsPerSec;
        final count = stepCarry.floor();
        if (count > 0) {
          _events.add(StepSample(tMs: t, count: count));
          stepCarry -= count;
        }
      }
    }

    var lastFixT = startT;
    for (var t = startT + fixEveryMs; t <= endT; t += fixEveryMs) {
      final dt = t - lastFixT;
      _moveBy(northPerMs * dt, eastPerMs * dt);
      _events.add(
        LocationSample(tMs: t, lat: _lat, lng: _lng, accuracyM: accuracyM),
      );
      lastFixT = t;
    }
    if (lastFixT < endT) {
      final dt = endT - lastFixT;
      _moveBy(northPerMs * dt, eastPerMs * dt);
      _events.add(
        LocationSample(tMs: endT, lat: _lat, lng: _lng, accuracyM: accuracyM),
      );
    }

    _tMs = endT;
    return this;
  }

  /// 도보 이동 구간을 추가한다.
  TraceBuilder walk(
    double meters, {
    double headingDeg = 90,
    double speedMps = 1.4,
    double cadence = 1.8,
    double accuracyM = 8,
    int fixEveryMs = 5000,
  }) {
    return _moveSegment(
      meters: meters,
      headingDeg: headingDeg,
      speedMps: speedMps,
      stepsPerSec: cadence,
      accuracyM: accuracyM,
      fixEveryMs: fixEveryMs,
    );
  }

  /// 차량 등 탑승 이동 구간을 추가한다.
  TraceBuilder ride(
    double meters, {
    double headingDeg = 90,
    double speedMps = 10,
    double stepsPerSec = 0,
    double accuracyM = 8,
    int fixEveryMs = 5000,
  }) {
    return _moveSegment(
      meters: meters,
      headingDeg: headingDeg,
      speedMps: speedMps,
      stepsPerSec: stepsPerSec,
      accuracyM: accuracyM,
      fixEveryMs: fixEveryMs,
    );
  }

  /// 제자리 정지 구간을 추가한다.
  TraceBuilder stay(
    int durationMs, {
    double jitterM = 0,
    double stepsPerSec = 0,
    double accuracyM = 8,
    int fixEveryMs = 5000,
  }) {
    final startT = _tMs;
    final endT = startT + durationMs;
    var stepCarry = 0.0;

    for (var t = startT + 1000; t <= endT; t += 1000) {
      if (stepsPerSec > 0) {
        stepCarry += stepsPerSec;
        final count = stepCarry.floor();
        if (count > 0) {
          _events.add(StepSample(tMs: t, count: count));
          stepCarry -= count;
        }
      }
    }

    for (var t = startT + fixEveryMs; t <= endT; t += fixEveryMs) {
      final angle = _rng.nextDouble() * 2 * math.pi;
      final r = jitterM * math.sqrt(_rng.nextDouble());
      final lat = _lat + r * math.cos(angle) * _latPerM;
      final lng = _lng + r * math.sin(angle) * _lngPerM;
      _events.add(
        LocationSample(tMs: t, lat: lat, lng: lng, accuracyM: accuracyM),
      );
    }

    _tMs = endT;
    return this;
  }

  /// 활동 인식 이벤트를 추가한다.
  TraceBuilder activity(ActivityKind kind) {
    _events.add(ActivitySample(tMs: _tMs, kind: kind));
    return this;
  }

  /// 시간 순서로 정렬된 이벤트 목록을 반환한다.
  List<TraceEvent> build() {
    final sorted = List<TraceEvent>.of(_events)
      ..sort((a, b) => a.tMs.compareTo(b.tMs));
    return sorted;
  }
}

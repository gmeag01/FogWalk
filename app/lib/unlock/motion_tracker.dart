import 'geo.dart';
import 'model.dart';
import 'rules.dart';

/// 위치·걸음·활동 이벤트를 바탕으로 도보·차량·정지 상태를 판정한다.
class MotionTracker {
  MotionTracker(this._rules);

  final UnlockRules _rules;
  final List<LocationSample> _fixes = [];
  final List<StepSample> _steps = [];
  bool _latched = false;
  int _latchedAtMs = -1;
  bool _pendingVehicleActivity = false;
  bool _pendingWalkActivity = false;
  ActivityKind? _lastActivityKind;
  int? _zeroStepGraceStartMs;

  /// 현재 차량 잠금 상태인지 여부.
  bool get latched => _latched;

  /// 유효한 위치 샘플을 추가한다.
  void addFix(LocationSample s) {
    _fixes.add(s);
    if (_fixes.length >= 2 && _fixes[_fixes.length - 2].tMs > s.tMs) {
      _fixes.sort((a, b) => a.tMs.compareTo(b.tMs));
    }
  }

  /// 걸음 수 샘플을 추가한다.
  void addSteps(StepSample s) {
    _steps.add(s);
    if (_steps.length >= 2 && _steps[_steps.length - 2].tMs > s.tMs) {
      _steps.sort((a, b) => a.tMs.compareTo(b.tMs));
    }
  }

  /// 활동 인식 이벤트를 추가한다.
  void addActivity(ActivitySample s) {
    _lastActivityKind = s.kind;
    switch (s.kind) {
      case ActivityKind.inVehicle:
      case ActivityKind.onBicycle:
        _pendingVehicleActivity = true;
        _zeroStepGraceStartMs = null;
      case ActivityKind.walking:
      case ActivityKind.onFoot:
        _pendingWalkActivity = true;
      case ActivityKind.running:
      case ActivityKind.still:
        break;
    }
  }

  List<LocationSample> _fixesIn(int windowMs, int tMs) {
    final start = tMs - windowMs;
    return [
      for (final f in _fixes)
        if (f.tMs > start && f.tMs <= tMs) f,
    ];
  }

  double _pathDistanceM(List<LocationSample> fixes) {
    var total = 0.0;
    for (var i = 1; i < fixes.length; i++) {
      final a = fixes[i - 1];
      final b = fixes[i];
      total += distanceM(a.lat, a.lng, b.lat, b.lng);
    }
    return total;
  }

  /// `(tMs - windowMs, tMs]` 구간의 걸음 수 합계를 반환한다.
  int stepsIn(int windowMs, int tMs) {
    return stepsBetween(tMs - windowMs, tMs);
  }

  /// `(startMs, endMs]` 구간의 걸음 수 합계를 반환한다.
  int stepsBetween(int startMs, int endMs) {
    if (endMs <= startMs) return 0;
    var sum = 0;
    for (final s in _steps) {
      if (s.tMs > startMs && s.tMs <= endMs) {
        sum += s.count;
      }
    }
    return sum;
  }

  /// `(tMs - windowMs, tMs]` 구간의 평균 속도(m/s)를 반환한다.
  double avgSpeedMps(int windowMs, int tMs) {
    final fixes = _fixesIn(windowMs, tMs);
    if (fixes.length < 2) return 0.0;
    final dtSec = (fixes.last.tMs - fixes.first.tMs) / 1000.0;
    if (dtSec <= 0) return 0.0;
    return _pathDistanceM(fixes) / dtSec;
  }

  bool _withinStillRadius(List<LocationSample> fixes) {
    var sumLat = 0.0;
    var sumLng = 0.0;
    for (final f in fixes) {
      sumLat += f.lat;
      sumLng += f.lng;
    }
    final meanLat = sumLat / fixes.length;
    final meanLng = sumLng / fixes.length;

    for (final f in fixes) {
      if (distanceM(f.lat, f.lng, meanLat, meanLng) > _rules.stillRadiusM) {
        return false;
      }
    }
    return true;
  }

  /// 최근 [UnlockRules.stillWindowMs] 동안 정지 상태인지 판정한다.
  bool isStill(int tMs) {
    final fixes = _fixesIn(_rules.stillWindowMs, tMs);
    if (fixes.length < 2) return false;
    if (fixes.first.tMs > tMs - (_rules.stillWindowMs - 5000)) {
      return false;
    }
    return _withinStillRadius(fixes);
  }

  /// [tMs] 시점의 이동 상태를 평가하고 차량 잠금을 갱신한다.
  MotionMode evaluate(int tMs) {
    final steps30 = stepsIn(_rules.stepWindowMs, tMs);
    final fixes30 = _fixesIn(_rules.stepWindowMs, tMs);
    final speed30 = avgSpeedMps(_rules.stepWindowMs, tMs);
    final speed60 = avgSpeedMps(_rules.vehicleWindowMs, tMs);
    final still = isStill(tMs);
    final window30Filled =
        fixes30.length >= 2 &&
        fixes30.first.tMs <= tMs - (_rules.stepWindowMs - 5000);

    final shouldLatch =
        speed60 > _rules.vehicleSpeedMps ||
        _pendingVehicleActivity ||
        (!still &&
            window30Filled &&
            !_withinStillRadius(fixes30) &&
            steps30 == 0 &&
            speed30 >= _rules.walkMaxSpeedMps);
    _pendingVehicleActivity = false;

    final stepsSinceLatch = _latchedAtMs < 0
        ? steps30
        : stepsIn((tMs - _latchedAtMs).clamp(0, _rules.stepWindowMs), tMs);
    final shouldRelease =
        (stepsSinceLatch >= _rules.releaseSteps || _pendingWalkActivity) &&
        speed30 <= _rules.walkMaxSpeedMps;
    _pendingWalkActivity = false;

    if (shouldLatch) {
      if (!_latched) {
        _latched = true;
        _latchedAtMs = tMs;
      }
    } else if (_latched && shouldRelease) {
      _latched = false;
      _latchedAtMs = -1;
    }

    if (_latched) {
      _zeroStepGraceStartMs = null;
      return MotionMode.vehicle;
    }
    if (still) {
      _zeroStepGraceStartMs = null;
      return MotionMode.still;
    }

    if (steps30 > 0) {
      _zeroStepGraceStartMs = null;
      if (fixes30.length >= 2 && speed30 <= _rules.walkMaxSpeedMps) {
        final int spanStartMs = fixes30.first.tMs;
        final int spanEndMs = fixes30.last.tMs;
        // 분자(이동 거리)와 분모(걸음 수)를 동일한 위치 구간 시간 창으로 맞춘다.
        final int spanSteps = stepsBetween(spanStartMs, spanEndMs);
        if (spanSteps > 0) {
          final distSpan = _pathDistanceM(fixes30);
          final stride = distSpan / spanSteps;
          if (stride >= _rules.strideMinM && stride <= _rules.strideMaxM) {
            return MotionMode.walking;
          }
        }
      }
    } else if (_rules.zeroStepGraceMs > 0 &&
        (_lastActivityKind == ActivityKind.walking ||
            _lastActivityKind == ActivityKind.onFoot) &&
        speed30 >= _rules.zeroStepMinSpeedMps &&
        speed30 <= _rules.zeroStepMaxSpeedMps) {
      _zeroStepGraceStartMs ??= tMs;
      if (tMs - _zeroStepGraceStartMs! <= _rules.zeroStepGraceMs) {
        return MotionMode.walking;
      }
    } else {
      _zeroStepGraceStartMs = null;
    }

    return MotionMode.unknown;
  }

  /// [tMs]보다 오래된 위치·걸음 기록을 정리한다.
  void pruneBefore(int tMs) {
    _fixes.removeWhere((f) => f.tMs < tMs);
    _steps.removeWhere((s) => s.tMs < tMs);
  }

  /// 모든 기록과 잠금 상태를 초기화한다.
  void reset() {
    _fixes.clear();
    _steps.clear();
    _latched = false;
    _latchedAtMs = -1;
    _pendingVehicleActivity = false;
    _pendingWalkActivity = false;
    _lastActivityKind = null;
    _zeroStepGraceStartMs = null;
  }
}

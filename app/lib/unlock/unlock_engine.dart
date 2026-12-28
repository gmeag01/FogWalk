import 'dart:math' as math;

import 'cell_evidence.dart';
import 'cell_index.dart';
import 'fix_filter.dart';
import 'geo.dart';
import 'model.dart';
import 'motion_tracker.dart';
import 'rules.dart';

/// 위치·걸음·활동 이벤트를 받아 해금 칸과 지나친 칸을 판정하는 순수 Dart 엔진.
class UnlockEngine {
  UnlockEngine({
    required CellIndex cells,
    UnlockRules rules = const UnlockRules(),
    Set<int> alreadyUnlocked = const {},
    Set<int> alreadyPassed = const {},
  }) : _cells = cells,
       _rules = rules,
       _filter = FixFilter(rules),
       _motion = MotionTracker(rules),
       _evidence = CellEvidence(cells, rules),
       _unlocked = Set<int>.of(alreadyUnlocked),
       _passed = Set<int>.of(alreadyPassed);

  final CellIndex _cells;
  final UnlockRules _rules;
  final FixFilter _filter;
  final MotionTracker _motion;
  final CellEvidence _evidence;
  final Set<int> _unlocked;
  final Set<int> _passed;

  final Map<int, ({int addedAtMs, int requiredMs})> _pending = {};
  late int _initialPendingRemaining = _rules.initialPendingCells;
  LocationSample? _lastAcceptedFix;
  MotionMode _lastMode = MotionMode.unknown;
  int? _lastEventMs;

  double _walkMeters = 0.0;
  int _walkDurationMs = 0;
  int _walkSteps = 0;

  /// 내부 버퍼 크기(테스트 점검용).
  int get debugBufferSize => _evidence.trackedCells + _pending.length;

  void _resetAll() {
    _filter.reset();
    _motion.reset();
    for (final cell in _pending.keys.toList()) {
      _evidence.forget(cell);
    }
    _pending.clear();
    _initialPendingRemaining = _rules.initialPendingCells;
    _lastAcceptedFix = null;
    _lastMode = MotionMode.unknown;
    _walkMeters = 0.0;
    _walkDurationMs = 0;
    _walkSteps = 0;
  }

  void _handleModeTransition(MotionMode mode, int tMs, List<UnlockEvent> out) {
    if (mode != _lastMode) {
      if (_lastMode == MotionMode.vehicle && mode == MotionMode.walking) {
        _initialPendingRemaining = _rules.initialPendingCells;
      }
      _lastMode = mode;
      out.add(ModeChanged(mode, tMs));
    }
    if (_motion.latched && _pending.isNotEmpty) {
      for (final cell in _pending.keys) {
        out.add(PendingCleared(cell, tMs));
        _evidence.forget(cell);
        final res9 = _cells.parent(cell, 9);
        if (_passed.add(res9)) {
          out.add(CellPassed(res9, tMs));
        }
      }
      _pending.clear();
    }
  }

  void _tryPend(int cell, int tMs, List<UnlockEvent> out) {
    if (_unlocked.contains(cell) || _pending.containsKey(cell)) return;
    if (_evidence.satisfied(cell)) {
      final int requiredMs = _initialPendingRemaining > 0
          ? _rules.initialPendingMs
          : _rules.pendingMs;
      if (_initialPendingRemaining > 0) {
        _initialPendingRemaining--;
      }
      _pending[cell] = (addedAtMs: tMs, requiredMs: requiredMs);
      out.add(CellPending(cell, tMs));
    }
  }

  void _addPathEvidence(
    double lat1,
    double lng1,
    double lat2,
    double lng2,
    int tMs,
    List<UnlockEvent> out,
  ) {
    final dist = distanceM(lat1, lng1, lat2, lng2);
    if (dist <= 0) return;
    final segments = math.max(1, (dist / 5.0).ceil());
    final segLen = dist / segments;
    for (var i = 0; i < segments; i++) {
      final frac = (i + 0.5) / segments;
      final midLat = lat1 + (lat2 - lat1) * frac;
      final midLng = lng1 + (lng2 - lng1) * frac;
      final cell = _cells.cellAt(midLat, midLng, 10);
      _evidence.addPath(cell, segLen);
      _tryPend(cell, tMs, out);
    }
  }

  void _flushPending(int tMs, List<UnlockEvent> out) {
    if (_motion.latched || _pending.isEmpty) return;
    final matured = <int>[];
    for (final entry in _pending.entries) {
      if (tMs - entry.value.addedAtMs >= entry.value.requiredMs) {
        matured.add(entry.key);
      }
    }
    for (final cell in matured) {
      _pending.remove(cell);
      _evidence.forget(cell);
      if (_unlocked.add(cell)) {
        out.add(CellUnlocked(cell, tMs));
      }
    }
  }

  /// 입력 이벤트 하나를 처리하고 발생한 [UnlockEvent] 목록을 반환한다.
  List<UnlockEvent> add(TraceEvent e) {
    final out = <UnlockEvent>[];
    if (_lastEventMs != null && e.tMs < _lastEventMs! - 1000) {
      _resetAll();
    }
    _lastEventMs = e.tMs;

    switch (e) {
      case StepSample():
        _motion.addSteps(e);
        if (_lastMode == MotionMode.walking) {
          _walkSteps += e.count;
        }
        _handleModeTransition(_motion.evaluate(e.tMs), e.tMs, out);
      case ActivitySample():
        _motion.addActivity(e);
        _handleModeTransition(_motion.evaluate(e.tMs), e.tMs, out);
      case LocationSample():
        final accepted = _filter.accept(e);
        if (accepted != null) {
          _motion.addFix(accepted);
          final mode = _motion.evaluate(accepted.tMs);
          _handleModeTransition(mode, accepted.tMs, out);

          final prev = _lastAcceptedFix;
          final dist = prev == null
              ? 0.0
              : distanceM(prev.lat, prev.lng, accepted.lat, accepted.lng);
          final dtMs = prev == null ? 0 : accepted.tMs - prev.tMs;

          final withinWalkGap =
              prev != null &&
              mode == MotionMode.walking &&
              dist <= _rules.walkGapMaxM &&
              dtMs <= _rules.walkGapMaxMs;
          final withinVehicleGap =
              prev != null &&
              mode == MotionMode.vehicle &&
              dist <= _rules.vehicleGapMaxM &&
              dtMs <= _rules.vehicleGapMaxMs;

          final points = (withinWalkGap || withinVehicleGap)
              ? interpolate(
                  prev.lat,
                  prev.lng,
                  accepted.lat,
                  accepted.lng,
                  _rules.interpStepM,
                )
              : [(lat: accepted.lat, lng: accepted.lng)];

          switch (mode) {
            case MotionMode.walking:
              final fixCell = _cells.cellAt(accepted.lat, accepted.lng, 10);
              _evidence.addFix(fixCell, accepted);
              _tryPend(fixCell, accepted.tMs, out);

              if (withinWalkGap) {
                _addPathEvidence(
                  prev.lat,
                  prev.lng,
                  accepted.lat,
                  accepted.lng,
                  accepted.tMs,
                  out,
                );
                _walkMeters += dist;
                _walkDurationMs += dtMs;
              }
              out.add(
                WalkProgress(
                  _walkMeters,
                  _walkDurationMs,
                  _walkSteps,
                  accepted.tMs,
                ),
              );
            case MotionMode.vehicle:
              final speedOk =
                  prev == null ||
                  (dtMs > 0 &&
                      dist / (dtMs / 1000.0) <= _rules.passedMaxSpeedMps);
              if (speedOk) {
                for (final p in points) {
                  final res9 = _cells.cellAt(p.lat, p.lng, 9);
                  if (_passed.add(res9)) {
                    out.add(CellPassed(res9, accepted.tMs));
                  }
                }
              }
            case MotionMode.still:
            case MotionMode.unknown:
              break;
          }

          _lastAcceptedFix = accepted;
          _motion.pruneBefore(accepted.tMs - _rules.stillWindowMs);
        }
    }

    _flushPending(e.tMs, out);
    return out;
  }

  /// 시간 경과에 따라 보류 중인 칸의 해금 확정을 처리한다.
  List<UnlockEvent> tick(int tMs) {
    final out = <UnlockEvent>[];
    _flushPending(tMs, out);
    return out;
  }

  /// 탐험 종료 시 남은 보류 칸을 최종 처리한다.
  List<UnlockEvent> finish(int tMs) {
    final out = <UnlockEvent>[];
    if (_lastMode == MotionMode.walking) {
      for (final cell in _pending.keys) {
        _evidence.forget(cell);
        if (_unlocked.add(cell)) {
          out.add(CellUnlocked(cell, tMs));
        }
      }
    } else {
      for (final cell in _pending.keys) {
        _evidence.forget(cell);
        out.add(PendingCleared(cell, tMs));
      }
    }
    _pending.clear();
    return out;
  }
}

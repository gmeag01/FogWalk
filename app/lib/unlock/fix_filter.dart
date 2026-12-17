import 'geo.dart';
import 'model.dart';
import 'rules.dart';

/// 정확도, mock 여부, 초기 워밍업, 급격한 위치 튐을 걸러내는 필터.
class FixFilter {
  FixFilter(this._rules);

  final UnlockRules _rules;
  int _validSeen = 0;
  final List<LocationSample> _recentAccepted = [];
  final List<LocationSample> _jumpCluster = [];

  /// [s]가 유효하면 그대로 반환하고, 버려야 하면 `null`을 반환한다.
  LocationSample? accept(LocationSample s) {
    if (s.isMock || s.accuracyM > _rules.maxAccuracyM) {
      return null;
    }

    _validSeen++;
    if (_validSeen <= _rules.skipFirstFixes) {
      return null;
    }

    if (_recentAccepted.isEmpty) {
      _recordAccepted(s);
      return s;
    }

    final last = _recentAccepted.last;
    final dtSec = (s.tMs - last.tMs) / 1000.0;
    // 시각이 같거나 거꾸로 온 위치는 속도를 잴 수 없어 튐을 거를 수 없으므로 버린다.
    if (dtSec <= 0) return null;

    final speedMps = distanceM(last.lat, last.lng, s.lat, s.lng) / dtSec;
    final isAbsJump = speedMps > _rules.jumpAbsSpeedMps;
    final recentAvg = _recentAvgSpeedMps();
    final isRelJump =
        _recentAccepted.length < 2 ||
        speedMps >= _rules.jumpSpeedFactor * recentAvg;

    if (isAbsJump && isRelJump) {
      if (_jumpCluster.isEmpty ||
          distanceM(
                _jumpCluster.first.lat,
                _jumpCluster.first.lng,
                s.lat,
                s.lng,
              ) <=
              _rules.jumpRebaseRadiusM) {
        _jumpCluster.add(s);
      } else {
        _jumpCluster
          ..clear()
          ..add(s);
      }

      if (_jumpCluster.length >= _rules.jumpRebaseCount) {
        _jumpCluster.clear();
        _recentAccepted
          ..clear()
          ..add(s);
        return s;
      }
      return null;
    }

    _jumpCluster.clear();
    _recordAccepted(s);
    return s;
  }

  double _recentAvgSpeedMps() {
    if (_recentAccepted.length < 2) return 0.0;
    final dtSec =
        (_recentAccepted.last.tMs - _recentAccepted.first.tMs) / 1000.0;
    if (dtSec <= 0) return 0.0;
    var dist = 0.0;
    for (var i = 1; i < _recentAccepted.length; i++) {
      final a = _recentAccepted[i - 1];
      final b = _recentAccepted[i];
      dist += distanceM(a.lat, a.lng, b.lat, b.lng);
    }
    return dist / dtSec;
  }

  void _recordAccepted(LocationSample s) {
    _recentAccepted.add(s);
    final cutoff = s.tMs - _rules.vehicleWindowMs;
    _recentAccepted.removeWhere((e) => e.tMs < cutoff);
  }

  /// 필터 상태를 초기화한다.
  void reset() {
    _validSeen = 0;
    _recentAccepted.clear();
    _jumpCluster.clear();
  }
}

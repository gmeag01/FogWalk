import 'cell_index.dart';
import 'geo.dart';
import 'model.dart';
import 'rules.dart';

class _CellRecord {
  int fixCount = 0;
  double pathM = 0.0;
  bool containedFix = false;
}

/// 칸 해금 조건 (a)(b)(c)의 충족 여부를 칸별로 추적한다.
class CellEvidence {
  CellEvidence(this._cells, this._rules);

  final CellIndex _cells;
  final UnlockRules _rules;
  final Map<int, _CellRecord> _records = {};

  _CellRecord _recordFor(int cell) =>
      _records.putIfAbsent(cell, _CellRecord.new);

  /// [cell] 안에서 관측된 유효 위치를 기록한다.
  void addFix(int cell, LocationSample s) {
    final rec = _recordFor(cell);
    rec.fixCount++;
    if (!rec.containedFix) {
      final c = _cells.center(cell);
      final dist = distanceM(s.lat, s.lng, c.lat, c.lng);
      if (dist + s.accuracyM <= _cells.inradiusM(cell)) {
        rec.containedFix = true;
      }
    }
  }

  /// [cell] 안을 지난 도보 경로 길이(미터)를 누적한다.
  void addPath(int cell, double meters) {
    if (meters <= 0) return;
    _recordFor(cell).pathM += meters;
  }

  /// [cell]이 해금 조건 (a)(b)(c) 중 하나라도 만족하는지 반환한다.
  bool satisfied(int cell) {
    final rec = _records[cell];
    if (rec == null) return false;
    return rec.fixCount >= _rules.minFixesPerCell ||
        rec.pathM >= _rules.minPathInCellM ||
        rec.containedFix;
  }

  /// [cell]의 누적 증거 기록을 삭제한다.
  void forget(int cell) {
    _records.remove(cell);
  }

  /// 현재 증거를 추적 중인 칸 수.
  int get trackedCells => _records.length;
}

import 'package:app/unlock/cell_evidence.dart';
import 'package:app/unlock/model.dart';
import 'package:app/unlock/rules.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_cell_index.dart';

LocationSample _fixAt(double lat, double lng, {double acc = 8}) =>
    LocationSample(tMs: 1000, lat: lat, lng: lng, accuracyM: acc);

void main() {
  test('(a) 위치 2개면 충족, 1개면 미충족', () {
    final cells = FakeCellIndex();
    final ev = CellEvidence(cells, const UnlockRules());
    final c = cells.cellAt(37.5, 127.0, 10);
    // 중심(50m, 50m)에서 45m 떨어진 곳 -> (c) 미충족(45 + 8 > 50)
    final edge = _fixAt(37.5 + 5 / 110540, 127.0 + 50 / 88290);
    ev.addFix(c, edge);
    expect(ev.satisfied(c), isFalse);

    ev.addFix(c, edge);
    expect(ev.satisfied(c), isTrue);
  });

  test('(b) 경로 29m는 미충족, 30m는 충족', () {
    final cells = FakeCellIndex();
    final ev = CellEvidence(cells, const UnlockRules());
    final c = cells.cellAt(37.5, 127.0, 10);
    ev.addPath(c, 29);
    expect(ev.satisfied(c), isFalse);

    ev.addPath(c, 1);
    expect(ev.satisfied(c), isTrue);
  });

  test('(c) 중심에서 10m, 정확도 8m 위치 1개 → 충족 (FakeCellIndex 내접원 50m)', () {
    final cells = FakeCellIndex();
    final ev = CellEvidence(cells, const UnlockRules());
    final c = cells.cellAt(37.5, 127.0, 10);
    final center = cells.center(c);
    ev.addFix(c, _fixAt(center.lat + 10 / 110540, center.lng, acc: 8));
    expect(ev.satisfied(c), isTrue);
  });

  test('(c) 중심에서 45m, 정확도 8m 위치 1개 → 미충족', () {
    final cells = FakeCellIndex();
    final ev = CellEvidence(cells, const UnlockRules());
    final c = cells.cellAt(37.5, 127.0, 10);
    final center = cells.center(c);
    ev.addFix(c, _fixAt(center.lat + 45 / 110540, center.lng, acc: 8));
    expect(ev.satisfied(c), isFalse);
  });

  test('forget 후에는 기록이 사라진다', () {
    final cells = FakeCellIndex();
    final ev = CellEvidence(cells, const UnlockRules());
    final c = cells.cellAt(37.5, 127.0, 10);
    ev.addPath(c, 30);
    expect(ev.trackedCells, 1);

    ev.forget(c);
    expect(ev.trackedCells, 0);
    expect(ev.satisfied(c), isFalse);
  });
}

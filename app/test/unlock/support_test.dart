import 'package:app/unlock/model.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_cell_index.dart';
import 'support/trace_builder.dart';

void main() {
  test('FakeCellIndex: 동쪽 150m 지점은 기준 칸과 다른 res10 칸, 같은 res9 칸', () {
    final idx = FakeCellIndex();
    final a = idx.cellAt(37.5, 127.0, 10);
    final b = idx.cellAt(37.5, 127.0 + 150 / 88290, 10);
    expect(a, isNot(b));
    expect(idx.parent(a, 9), idx.parent(b, 9));
  });

  test('TraceBuilder.walk(100)은 1.4m/s로 약 71초, 걸음 약 128보', () {
    final ev = TraceBuilder().walk(100).build();
    final steps = ev.whereType<StepSample>().fold<int>(
      0,
      (s, e) => s + e.count,
    );
    expect(ev.last.tMs, closeTo(71000, 1000));
    expect(steps, closeTo(128, 3));
  });
}

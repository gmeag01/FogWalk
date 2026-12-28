import 'package:app/unlock/model.dart';
import 'package:app/unlock/unlock_engine.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_cell_index.dart';
import 'support/trace_builder.dart';

List<UnlockEvent> run(
  List<TraceEvent> ev, {
  Set<int> alreadyUnlocked = const {},
}) {
  final e = UnlockEngine(
    cells: FakeCellIndex(),
    alreadyUnlocked: alreadyUnlocked,
  );
  final out = <UnlockEvent>[];
  for (final x in ev) {
    out.addAll(e.add(x));
  }
  out.addAll(e.finish(ev.last.tMs));
  return out;
}

int unlocked(List<UnlockEvent> o) => o.whereType<CellUnlocked>().length;

void main() {
  test('동쪽으로 1km 걸으면 100m 칸 9~11개 해금, 지나친 칸 없음', () {
    final o = run(TraceBuilder().walk(1000).build());
    expect(unlocked(o), inInclusiveRange(9, 11));
    expect(o.whereType<CellPassed>(), isEmpty);
  });

  test('해금은 초반 2칸 30초, 이후 도보 확정 상태에서는 15초가 지나야 나온다', () {
    final e = UnlockEngine(cells: FakeCellIndex());
    final ev = TraceBuilder().walk(150).build();
    final early = ev.where((x) => x.tMs < 30000).expand(e.add).toList();
    expect(early.whereType<CellUnlocked>(), isEmpty);
  });

  test('보류 중에 차량 잠금이 걸리면 보류 칸은 해금되지 않고 지나친 칸이 된다', () {
    final o = run(
      (TraceBuilder()
            ..walk(45)
            ..activity(ActivityKind.inVehicle)
            ..ride(500))
          .build(),
    );
    expect(unlocked(o), 0);
    final firstCell = FakeCellIndex().cellAt(37.5, 127.0, 10);
    expect(
      o.whereType<CellPassed>().map((x) => x.cellRes9),
      contains(FakeCellIndex().parent(firstCell, 9)),
    );
  });

  test('버스 구간의 칸은 해금되지 않고 지나친 칸으로만 나온다', () {
    final o = run(TraceBuilder().walk(500).ride(2000).build());
    final busCell = FakeCellIndex().cellAt(37.5, 127.0 + 1500 / 88290, 10);
    expect(
      o.whereType<CellUnlocked>().map((x) => x.cellRes10),
      isNot(contains(busCell)),
    );
    expect(
      o.whereType<CellPassed>().map((x) => x.cellRes9),
      contains(FakeCellIndex().parent(busCell, 9)),
    );
  });

  test('버스 정차 3분 + 서행 2분 동안 새 해금 없음', () {
    final o = run(
      TraceBuilder()
          .ride(1000)
          .stay(180000, jitterM: 3)
          .ride(180, speedMps: 1.5)
          .build(),
    );
    expect(unlocked(o), 0);
  });

  test('하차 후 500m 걸으면 다시 해금된다', () {
    final o = run(TraceBuilder().ride(2000).walk(500).build());
    expect(unlocked(o), inInclusiveRange(3, 6));
  });

  test('카페 10분(15m 흔들림)은 새 칸을 열지 않는다', () {
    final a = unlocked(run(TraceBuilder().walk(250).build()));
    final b = unlocked(
      run(TraceBuilder().walk(250).stay(600000, jitterM: 15).build()),
    );
    expect(b, a);
  });

  test('[점검 1] 걸음 이벤트가 전혀 없으면 1km를 걸어도 해금 0, 예외 없음', () {
    final ev = TraceBuilder()
        .walk(1000)
        .build()
        .where((x) => x is! StepSample)
        .toList();
    expect(unlocked(run(ev)), 0);
  });

  test('[점검 3] 시간이 거꾸로 가면 초기화하고 이어서 해금한다', () {
    final first = TraceBuilder().walk(300).build();
    final second = TraceBuilder(
      t0: 0,
      lng: 127.0 + 2000 / 88290,
    ).walk(300).build();
    expect(() => run([...first, ...second]), returnsNormally);
    expect(
      unlocked(run([...first, ...second])),
      greaterThan(unlocked(run(first))),
    );
  });

  test('[점검 4] 3시간 걸어도 내부 버퍼가 2000 이하', () {
    final e = UnlockEngine(cells: FakeCellIndex());
    for (final x in TraceBuilder().walk(15000).build()) {
      e.add(x);
    }
    expect(e.debugBufferSize, lessThanOrEqualTo(2000));
  });

  test('보류에 들어간 초반 칸은 CellPending이 먼저, 30초 뒤 CellUnlocked가 나온다', () {
    final o = run(TraceBuilder().walk(300).build());
    final c = o.whereType<CellUnlocked>().first.cellRes10;
    final iPending = o.indexWhere((x) => x is CellPending && x.cellRes10 == c);
    final iUnlocked = o.indexWhere(
      (x) => x is CellUnlocked && x.cellRes10 == c,
    );
    expect(iPending, lessThan(iUnlocked));
    expect(
      (o[iUnlocked] as CellUnlocked).tMs - (o[iPending] as CellPending).tMs,
      greaterThanOrEqualTo(30000),
    );
  });

  test('도보 확정 이후 3번째 칸부터는 15초 보류로 단축된다', () {
    final o = run(TraceBuilder().walk(450).build());
    final unlockedEvents = o.whereType<CellUnlocked>().toList();
    expect(unlockedEvents.length, greaterThanOrEqualTo(3));
    final thirdCell = unlockedEvents[2].cellRes10;
    final pendingEvent = o.whereType<CellPending>().firstWhere(
      (x) => x.cellRes10 == thirdCell,
    );
    expect(
      unlockedEvents[2].tMs - pendingEvent.tMs,
      inInclusiveRange(15000, 25000),
    );
  });

  test('보류 중 차량 잠금이 걸리면 보류 칸마다 PendingCleared가 나온다', () {
    final o = run(
      (TraceBuilder()
            ..walk(45)
            ..activity(ActivityKind.inVehicle)
            ..ride(500))
          .build(),
    );
    final pending = o.whereType<CellPending>().map((x) => x.cellRes10).toSet();
    final cleared = o
        .whereType<PendingCleared>()
        .map((x) => x.cellRes10)
        .toSet();
    expect(pending, isNotEmpty);
    expect(cleared, pending);
  });

  test('finish: 걷는 중 종료하면 보류 칸도 해금된다', () {
    final e = UnlockEngine(cells: FakeCellIndex());
    final ev = TraceBuilder().walk(120).build();
    final out = <UnlockEvent>[];
    for (final x in ev) {
      out.addAll(e.add(x));
    }
    final finished = e.finish(ev.last.tMs);
    expect(finished.whereType<CellUnlocked>(), isNotEmpty);
  });

  test('alreadyUnlocked에 있는 칸은 다시 CellUnlocked를 내지 않는다', () {
    final firstCell = FakeCellIndex().cellAt(37.5, 127.0, 10);
    final o = run(
      TraceBuilder().walk(300).build(),
      alreadyUnlocked: {firstCell},
    );
    expect(
      o.whereType<CellUnlocked>().map((x) => x.cellRes10),
      isNot(contains(firstCell)),
    );
  });
}

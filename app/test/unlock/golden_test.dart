import 'dart:convert';
import 'dart:io';

import 'package:app/unlock/model.dart';
import 'package:app/unlock/trace_io.dart';
import 'package:app/unlock/unlock_engine.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_cell_index.dart';

List<UnlockEvent> run(List<TraceEvent> ev) {
  final e = UnlockEngine(cells: FakeCellIndex());
  final out = <UnlockEvent>[];
  for (final x in ev) {
    out.addAll(e.add(x));
  }
  if (ev.isNotEmpty) {
    out.addAll(e.finish(ev.last.tMs));
  }
  return out;
}

List<String> modeSequence(List<UnlockEvent> out) {
  final modes = <String>[];
  for (final e in out.whereType<ModeChanged>()) {
    if (e.mode == MotionMode.unknown || e.mode == MotionMode.still) continue;
    final name = e.mode.name;
    if (modes.isEmpty || modes.last != name) {
      modes.add(name);
    }
  }
  return modes;
}

void main() {
  test('traces 폴더의 모든 기록이 기대값과 같다', () {
    final files = Directory('test/unlock/traces')
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.jsonl'))
        .toList();
    expect(files, isNotEmpty);

    for (final f in files) {
      final out = run(decodeTrace(f.readAsStringSync()));
      final expPath = f.path.replaceAll('.jsonl', '.expected.json');
      final exp =
          jsonDecode(File(expPath).readAsStringSync()) as Map<String, dynamic>;
      expect(
        out.whereType<CellUnlocked>().length,
        exp['unlocked'],
        reason: f.path,
      );
      expect(out.whereType<CellPassed>().length, exp['passed'], reason: f.path);
      expect(modeSequence(out), exp['modes'], reason: f.path);
    }
  });

  test('[점검 5] 같은 기록을 두 번 재생하면 결과가 완전히 같다', () {
    final ev = decodeTrace(
      File('test/unlock/traces/walk_bus_walk.jsonl').readAsStringSync(),
    );
    expect(run(ev), run(ev));
  });
}

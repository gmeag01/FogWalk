import 'package:app/unlock/model.dart';
import 'package:app/unlock/motion_tracker.dart';
import 'package:app/unlock/rules.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/trace_builder.dart';

MotionTracker feed(List<TraceEvent> ev) {
  final m = MotionTracker(const UnlockRules());
  for (final e in ev) {
    switch (e) {
      case LocationSample():
        m.addFix(e);
      case StepSample():
        m.addSteps(e);
      case ActivitySample():
        m.addActivity(e);
    }
    m.evaluate(e.tMs);
  }
  return m;
}

void main() {
  test('1.4m/s로 걷고 걸음이 있으면 walking', () {
    final ev = TraceBuilder().walk(200).build();
    expect(feed(ev).evaluate(ev.last.tMs), MotionMode.walking);
  });

  test('10m/s로 60초 넘게 달리면 vehicle', () {
    final ev = TraceBuilder().ride(1000).build();
    expect(feed(ev).evaluate(ev.last.tMs), MotionMode.vehicle);
  });

  test('버스가 3분 정차해도 잠금이 유지된다', () {
    final ev = TraceBuilder().ride(1000).stay(180000, jitterM: 3).build();
    expect(feed(ev).evaluate(ev.last.tMs), MotionMode.vehicle);
  });

  test('정체 구간 1.5m/s 서행, 걸음 없음 → 잠금 유지', () {
    final ev = TraceBuilder().ride(1000).ride(150, speedMps: 1.5).build();
    expect(feed(ev).evaluate(ev.last.tMs), MotionMode.vehicle);
  });

  test('하차 후 30초 안 20보 이상 + 2.5m/s 이하 → 해제', () {
    final ev = TraceBuilder().ride(1000).walk(60).build();
    expect(feed(ev).evaluate(ev.last.tMs), MotionMode.walking);
  });

  test('달리는 KTX 통로를 걸으면(80m/s, 걸음 있음) 잠금 유지', () {
    final ev = TraceBuilder()
        .ride(5000, speedMps: 80, stepsPerSec: 1.8)
        .build();
    expect(feed(ev).evaluate(ev.last.tMs), MotionMode.vehicle);
  });

  test('걷는 중 IN_VEHICLE 이벤트가 오면 즉시 잠금', () {
    final ev =
        (TraceBuilder()
              ..walk(200)
              ..activity(ActivityKind.inVehicle))
            .build();
    expect(feed(ev).evaluate(ev.last.tMs), MotionMode.vehicle);
  });

  test('카페에서 10분, 15m 흔들림, 걸음 없음 → still', () {
    final ev = TraceBuilder().stay(600000, jitterM: 15).build();
    expect(feed(ev).evaluate(ev.last.tMs), MotionMode.still);
  });

  test('[점검 2] 늦게 도착한 걸음 이벤트도 타임스탬프 기준으로 센다', () {
    final m = MotionTracker(const UnlockRules());
    m.addFix(LocationSample(tMs: 30000, lat: 37.5, lng: 127.0, accuracyM: 8));
    m.addSteps(StepSample(tMs: 27000, count: 5));
    expect(m.stepsIn(30000, 30000), 5);
  });
}

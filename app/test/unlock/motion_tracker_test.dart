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

  test('[PR #42 버그1] 걷기 시작 직후 2번째 유효 위치 수신 시 35초 지연 없이 walking 판정된다', () {
    final m = MotionTracker(const UnlockRules());
    // FixFilter에서 t=0, 5000이 버려진 뒤 t=10000, 15000이 들어오는 상황을 재현한다.
    for (int t = 1000; t <= 15000; t += 1000) {
      m.addSteps(StepSample(tMs: t, count: 2));
    }
    m.addFix(LocationSample(tMs: 10000, lat: 37.5, lng: 127.0, accuracyM: 8));
    m.addFix(
      LocationSample(
        tMs: 15000,
        lat: 37.5,
        lng: 127.0 + 7.0 / 88290,
        accuracyM: 8,
      ),
    );
    expect(m.evaluate(15000), MotionMode.walking);
  });

  test('[PR #42 버그2] 보폭 0.59m일 때 5초 간격 위치에서도 동일 시간 창으로 계산해 walking 판정된다', () {
    final m = MotionTracker(const UnlockRules());
    // 5초 간격 위치(25초 구간 = 29.5m)와 초당 2보(30초 전체 60보, 25초 구간 50보 -> 0.59m)
    for (int t = 1000; t <= 30000; t += 1000) {
      m.addSteps(StepSample(tMs: t, count: 2));
    }
    for (int i = 0; i < 6; i++) {
      final int t = 5000 + i * 5000;
      final double eastM = i * 5.9; // 5초당 5.9m = 1.18m/s, 2보/s -> 보폭 0.59m
      m.addFix(
        LocationSample(
          tMs: t,
          lat: 37.5,
          lng: 127.0 + eastM / 88290,
          accuracyM: 8,
        ),
      );
    }
    expect(m.evaluate(30000), MotionMode.walking);
  });

  test('3.2m/s 빠른 걸음·조깅은 walking, ON_BICYCLE 이벤트는 즉시 vehicle 잠금', () {
    final fastWalk = TraceBuilder()
        .walk(150, speedMps: 3.2, cadence: 3.0)
        .build();
    expect(feed(fastWalk).evaluate(fastWalk.last.tMs), MotionMode.walking);

    final bike =
        (TraceBuilder()
              ..walk(150, speedMps: 3.2, cadence: 3.0)
              ..activity(ActivityKind.onBicycle))
            .build();
    expect(feed(bike).evaluate(bike.last.tMs), MotionMode.vehicle);
  });

  test('하차 후 15보 + 3.0m/s 이하이면 잠금이 해제된다', () {
    final m = feed(TraceBuilder().ride(1000).build());
    expect(m.latched, isTrue);
    final int baseT = 1000000;
    m.addFix(LocationSample(tMs: baseT, lat: 37.5, lng: 127.05, accuracyM: 8));
    m.addSteps(StepSample(tMs: baseT + 5000, count: 15));
    m.addFix(
      LocationSample(
        tMs: baseT + 5000,
        lat: 37.5,
        lng: 127.05 + 10.0 / 88290,
        accuracyM: 8,
      ),
    );
    expect(m.evaluate(baseT + 5000), MotionMode.walking);
  });

  test('걸음 0 단기 유예: 0.6~2.5m/s + WALKING 활동 시 45초까지 walking, 초과 시 만료', () {
    final m = MotionTracker(const UnlockRules());
    m.addActivity(const ActivitySample(tMs: 0, kind: ActivityKind.walking));
    // 5초 간격으로 1.4m/s 이동 (t=0 ~ t=70s)
    for (int t = 0; t <= 70000; t += 5000) {
      m.addFix(
        LocationSample(
          tMs: t,
          lat: 37.5,
          lng: 127.0 + (t / 1000.0 * 1.4) / 88290,
          accuracyM: 8,
        ),
      );
      // 첫 2개 위치가 쌓인 t=5000부터 45초 유예 시작 (t=50000까지 유효, t=55000 만료)
      if (t == 20000 || t == 50000) {
        expect(m.evaluate(t), MotionMode.walking);
      } else if (t == 55000) {
        expect(m.evaluate(t), isNot(MotionMode.walking));
      } else {
        m.evaluate(t);
      }
    }
  });
}

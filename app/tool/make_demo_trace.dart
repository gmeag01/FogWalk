import 'dart:io';
import 'dart:math' as math;

import 'package:app/unlock/model.dart';
import 'package:app/unlock/trace_io.dart';

typedef _Point = ({double lat, double lng});

double _distanceM(_Point a, _Point b) {
  final double avgLatRad = ((a.lat + b.lat) / 2.0) * math.pi / 180.0;
  final double dx = (b.lng - a.lng) * 111320.0 * math.cos(avgLatRad);
  final double dy = (b.lat - a.lat) * 110540.0;
  return math.sqrt(dx * dx + dy * dy);
}

_Point _lerp(_Point a, _Point b, double t) {
  return (lat: a.lat + (b.lat - a.lat) * t, lng: a.lng + (b.lng - a.lng) * t);
}

_Point _offsetM(_Point base, double eastM, double northM) {
  final double latRad = base.lat * math.pi / 180.0;
  return (
    lat: base.lat + northM / 110540.0,
    lng: base.lng + eastM / (111320.0 * math.cos(latRad)),
  );
}

/// 성수2가3동 도보 → 영동대교 버스(정차 포함) → 청담 하차 후 도보 시연용 JSONL을 생성한다.
///
/// 로드맵 5-1(`TraceEvent`) 규격을 그대로 사용하며, 실행 시
/// `app/assets/demo/seongsu_walk_bus_walk.jsonl` 파일을 생성한다.
void main() {
  final List<TraceEvent> events = <TraceEvent>[];
  int tMs = 1000;

  void addWalkSegment(
    _Point start,
    _Point end, {
    double speedMps = 1.35,
    int locIntervalMs = 3000,
    int stepIntervalMs = 1100,
    int stepsPerTick = 2,
    double accuracyM = 6.0,
  }) {
    final double distM = _distanceM(start, end);
    final int durationMs = (distM / speedMps * 1000.0).round();
    final int startMs = tMs;

    int nextLoc = startMs;
    int nextStep = startMs + 500;
    int nextAct = startMs;

    while (tMs <= startMs + durationMs) {
      if (tMs >= nextAct) {
        events.add(ActivitySample(tMs: tMs, kind: ActivityKind.walking));
        nextAct += 60000;
      }
      if (tMs >= nextStep) {
        events.add(StepSample(tMs: tMs, count: stepsPerTick));
        nextStep += stepIntervalMs;
      }
      if (tMs >= nextLoc) {
        final double ratio = durationMs == 0
            ? 1.0
            : ((tMs - startMs) / durationMs).clamp(0.0, 1.0);
        final _Point pt = _lerp(start, end, ratio);
        events.add(
          LocationSample(
            tMs: tMs,
            lat: double.parse(pt.lat.toStringAsFixed(6)),
            lng: double.parse(pt.lng.toStringAsFixed(6)),
            accuracyM: accuracyM,
            isMock: false,
          ),
        );
        nextLoc += locIntervalMs;
      }
      tMs += 100;
    }
    tMs = startMs + durationMs + 100;
  }

  void addVehicleSegment(
    _Point start,
    _Point end, {
    double speedMps = 9.5,
    int locIntervalMs = 3000,
    double accuracyM = 8.0,
    bool emitActivityAtStart = false,
  }) {
    final double distM = _distanceM(start, end);
    final int durationMs = (distM / speedMps * 1000.0).round();
    final int startMs = tMs;

    if (emitActivityAtStart) {
      events.add(ActivitySample(tMs: startMs, kind: ActivityKind.inVehicle));
    }

    int nextLoc = startMs;
    while (tMs <= startMs + durationMs) {
      if (tMs >= nextLoc) {
        final double ratio = durationMs == 0
            ? 1.0
            : ((tMs - startMs) / durationMs).clamp(0.0, 1.0);
        final _Point pt = _lerp(start, end, ratio);
        events.add(
          LocationSample(
            tMs: tMs,
            lat: double.parse(pt.lat.toStringAsFixed(6)),
            lng: double.parse(pt.lng.toStringAsFixed(6)),
            accuracyM: accuracyM,
            isMock: false,
          ),
        );
        nextLoc += locIntervalMs;
      }
      tMs += 500;
    }
    tMs = startMs + durationMs + 500;
  }

  void addTrafficStop(_Point point, {int durationMs = 45000}) {
    final int startMs = tMs;
    final math.Random rng = math.Random(42);
    int nextLoc = startMs;
    while (tMs <= startMs + durationMs) {
      if (tMs >= nextLoc) {
        final double eastJit = (rng.nextDouble() - 0.5) * 3.0;
        final double northJit = (rng.nextDouble() - 0.5) * 3.0;
        final _Point pt = _offsetM(point, eastJit, northJit);
        events.add(
          LocationSample(
            tMs: tMs,
            lat: double.parse(pt.lat.toStringAsFixed(6)),
            lng: double.parse(pt.lng.toStringAsFixed(6)),
            accuracyM: 9.0,
            isMock: false,
          ),
        );
        nextLoc += 5000;
      }
      tMs += 500;
    }
    tMs = startMs + durationMs + 500;
  }

  // 워밍업: FixFilter가 시작 직후 1~2개 위치를 버리므로 성수2가3동 시작점에 3개 고정 샘플을 넣는다.
  const _Point seongsuStart = (lat: 37.5446, lng: 127.0557);
  events.add(ActivitySample(tMs: tMs, kind: ActivityKind.walking));
  for (int i = 0; i < 3; i++) {
    events.add(
      LocationSample(
        tMs: tMs,
        lat: seongsuStart.lat,
        lng: seongsuStart.lng,
        accuracyM: 6.0,
        isMock: false,
      ),
    );
    events.add(StepSample(tMs: tMs + 500, count: 2));
    tMs += 3000;
  }

  // 1구간: 도보 (성수2가3동 -> 성수역 -> 영동대교 북단, 약 710m)
  const _Point seongsuCorner = (lat: 37.5446, lng: 127.0600);
  const _Point yeongdongNorth = (lat: 37.5416, lng: 127.0600);
  addWalkSegment(seongsuStart, seongsuCorner);
  addWalkSegment(seongsuCorner, yeongdongNorth);

  // 2구간: 버스 이동 (영동대교 횡단 -> 청담사거리 45초 신호 대기 -> 청담 하차)
  const _Point cheongdamSignal = (lat: 37.5290, lng: 127.0568);
  const _Point cheongdamStop = (lat: 37.5225, lng: 127.0538);
  addVehicleSegment(yeongdongNorth, cheongdamSignal, emitActivityAtStart: true);
  addTrafficStop(cheongdamSignal, durationMs: 45000);
  addVehicleSegment(cheongdamSignal, cheongdamStop);

  // 3구간: 하차 후 도보 (청담 -> 봉은사/삼성 일대, 약 580m)
  // 30초 내 20보 이상 & 속도 2.5m/s 이하 조건을 확실히 만족하도록 stepIntervalMs=1000ms로 발행한다.
  const _Point samseongEnd = (lat: 37.5180, lng: 127.0570);
  addWalkSegment(
    cheongdamStop,
    samseongEnd,
    speedMps: 1.35,
    stepIntervalMs: 1000,
    stepsPerTick: 2,
  );

  // 시간순 정렬 보장 (같은 시각이면 원본 삽입 순서 유지)
  final List<({int idx, TraceEvent event})> indexed =
      List<({int idx, TraceEvent event})>.generate(
        events.length,
        (int i) => (idx: i, event: events[i]),
      )..sort((a, b) {
        final int cmp = a.event.tMs.compareTo(b.event.tMs);
        return cmp != 0 ? cmp : a.idx.compareTo(b.idx);
      });

  final Directory dir = Directory('assets/demo');
  if (!dir.existsSync()) {
    dir.createSync(recursive: true);
  }
  final File outFile = File('${dir.path}/seongsu_walk_bus_walk.jsonl');
  outFile.writeAsStringSync(
    '${indexed.map((e) => encodeTraceLine(e.event)).join('\n')}\n',
  );
  stdout.writeln(
    'Generated ${outFile.path} (${indexed.length} events, '
    'duration=${(indexed.last.event.tMs - indexed.first.event.tMs) / 1000.0}s)',
  );
}

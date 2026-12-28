import 'dart:async';
import 'dart:io';

import 'package:app/app_dependencies.dart';
import 'package:app/data/database/app_database.dart';
import 'package:app/data/models/data_source_mode.dart';
import 'package:app/location/location_source.dart';
import 'package:app/location/real_exploration_runner.dart';
import 'package:app/location/trace_recorder.dart';
import 'package:app/unlock/model.dart';
import 'package:app/unlock/trace_io.dart';
import 'package:app/unlock/unlock_engine.dart';
import 'package:flutter_test/flutter_test.dart';

import '../unlock/support/fake_cell_index.dart';
import '../unlock/support/trace_builder.dart';

class _FakeLocationSource implements LocationSource {
  _FakeLocationSource({this.failOnStart = false});

  final bool failOnStart;
  final StreamController<TraceEvent> _controller =
      StreamController<TraceEvent>.broadcast();

  LocationSample? _latestLocation;
  bool _running = false;
  int startCalls = 0;
  int stopCalls = 0;

  @override
  Stream<TraceEvent> get events => _controller.stream;

  @override
  LocationSample? get latestLocation => _latestLocation;

  @override
  bool get isRunning => _running;

  @override
  Future<void> start() async {
    startCalls++;
    if (failOnStart) {
      throw StateError('location start failed');
    }
    _running = true;
  }

  void emit(TraceEvent event) {
    if (!_running) return;
    if (event is LocationSample) {
      _latestLocation = event;
    }
    _controller.add(event);
  }

  @override
  Future<void> stop() async {
    stopCalls++;
    _running = false;
  }

  @override
  Future<void> dispose() async {
    _running = false;
    await _controller.close();
  }
}

void main() {
  group('RealExplorationRunner S10 파이프라인 통합', () {
    test(
      '네이티브 이벤트 → 해금 엔진 → DB(visited/passed/track_point) → 정복률·세션 저장까지 연결된다',
      () async {
        final File assetFile = File('assets/demo/seongsu_walk_bus_walk.jsonl');
        final List<TraceEvent> events = decodeTrace(
          assetFile.readAsStringSync(),
        );

        final AppDependencies deps = AppDependencies.inMemory();
        addTearDown(deps.dispose);

        final _FakeLocationSource source = _FakeLocationSource();
        addTearDown(source.dispose);

        // 24시간 지난 track_point가 start() 시 자동 정리되는지 확인한다.
        final DateTime now = DateTime.fromMillisecondsSinceEpoch(1767000000000);
        await deps.trackPointRepository.insertTrackPoint(
          source: DataSourceMode.real,
          recordedAtMs: now
              .subtract(const Duration(hours: 25))
              .millisecondsSinceEpoch,
          lat: 37.54,
          lng: 127.05,
          accuracyM: 8.0,
        );

        int cellChangeCallbacks = 0;
        int locationCallbacks = 0;
        final RealExplorationRunner runner = RealExplorationRunner(
          dependencies: deps,
          locationSourceOverride: source,
          clock: () => now,
          onCellsChanged: () => cellChangeCallbacks++,
          onLocationUpdated: (_) => locationCallbacks++,
        );
        addTearDown(runner.dispose);

        await runner.start();
        expect(runner.isRunning, isTrue);
        expect(source.startCalls, 1);

        for (final TraceEvent event in events) {
          source.emit(event);
        }
        // 브로드캐스트 스트림 이벤트 전달을 대기한다.
        await Future<void>.delayed(Duration.zero);

        final String? sessionId = await runner.stopAndFinish(saveSession: true);
        expect(sessionId, isNotNull);
        expect(runner.isRunning, isFalse);
        expect(source.stopCalls, 1);
        expect(runner.sessionUnlockedCount, greaterThanOrEqualTo(6));
        expect(runner.sessionPassedCount, greaterThanOrEqualTo(3));
        expect(cellChangeCallbacks, greaterThan(0));
        expect(locationCallbacks, greaterThan(0));

        // REAL 데이터만 저장되고 DEMO와 완전히 격리된다.
        final List<VisitedCell> realUnlocked = await deps.cellRepository
            .getAllUnlockedCells(DataSourceMode.real);
        final List<PassedCell> realPassed = await deps.cellRepository
            .getAllPassedCells(DataSourceMode.real);
        final List<VisitedCell> demoUnlocked = await deps.cellRepository
            .getAllUnlockedCells(DataSourceMode.demo);
        final List<TrackPoint> recentPoints = await deps.trackPointRepository
            .getRecentTrackPoints(source: DataSourceMode.real, limit: 10);

        expect(realUnlocked.length, runner.sessionUnlockedCount);
        expect(realPassed.length, runner.sessionPassedCount);
        expect(demoUnlocked, isEmpty);
        expect(recentPoints, isNotEmpty);
        // 25시간 전 원시 위치는 정리되어 남아 있지 않아야 한다.
        expect(
          recentPoints.every(
            (p) =>
                p.recordedAt >=
                now.subtract(const Duration(hours: 24)).millisecondsSinceEpoch,
          ),
          isTrue,
        );

        // 세션과 경로가 REAL 소스로 저장된다.
        final sessionWithRoute = await deps.sessionRepository
            .getSessionWithRoute(sessionId!);
        expect(sessionWithRoute, isNotNull);
        expect(sessionWithRoute!.session.source, DataSourceMode.real.dbValue);
        expect(
          sessionWithRoute.session.newCells,
          equals(runner.sessionUnlockedCount),
        );
        expect(sessionWithRoute.session.walkDistanceM, greaterThan(500.0));
        expect(sessionWithRoute.session.steps, greaterThan(0));
        expect(sessionWithRoute.routePoints, isNotEmpty);
      },
    );

    test('위치가 5초마다 와도 시간·거리·걸음 수는 걸을 때마다 늘고, 위치가 오면 엔진 값과 맞는다', () async {
      final AppDependencies deps = AppDependencies.inMemory();
      addTearDown(deps.dispose);
      final _FakeLocationSource source = _FakeLocationSource();
      addTearDown(source.dispose);
      final RealExplorationRunner runner = RealExplorationRunner(
        dependencies: deps,
        locationSourceOverride: source,
      );
      addTearDown(runner.dispose);
      await runner.start();

      // 초속 1.4m로 3분 걷고, 1분 서 있다가 다시 걷는다
      final List<TraceEvent> events =
          (TraceBuilder()
                ..walk(252)
                ..stay(60000)
                ..walk(126))
              .build();
      WalkProgress last = const WalkProgress(0, 0, 0, 0);
      WalkProgress? lastStep;
      int walkingSteps = 0;
      for (final TraceEvent event in events) {
        final bool walking = runner.motionMode == MotionMode.walking;
        source.emit(event);
        await Future<void>.delayed(Duration.zero);
        final WalkProgress? now = deps.sessionRecorder.progress;
        if (now == null) continue;
        expect(now.meters, greaterThanOrEqualTo(last.meters));
        expect(now.durationMs, greaterThanOrEqualTo(last.durationMs));
        if (event is StepSample && walking && event.tMs <= 180000) {
          // TraceBuilder는 걸음을 1초에 한 번 낸다
          if (lastStep != null) {
            walkingSteps++;
            expect(now.durationMs - lastStep.durationMs, 1000);
            expect(now.meters - lastStep.meters, closeTo(1.4, 0.05));
            expect(now.steps, greaterThan(lastStep.steps));
          }
          lastStep = now;
        }
        last = now;
      }
      expect(walkingSteps, greaterThan(100));

      // 어림한 값이 쌓이지 않고 엔진이 센 값으로 끝난다
      final UnlockEngine engine = UnlockEngine(cells: FakeCellIndex());
      final WalkProgress exact = <UnlockEvent>[
        for (final TraceEvent event in events) ...engine.add(event),
      ].whereType<WalkProgress>().last;
      expect(last.meters, closeTo(exact.meters, 0.5));
      expect(last.durationMs, exact.durationMs);
      expect(last.steps, exact.steps);
    });

    test('일시정지하면 그동안의 이동을 빼고, 다시 시작하면 누적값을 이어 간다', () async {
      final List<TraceEvent> events = decodeTrace(
        File('assets/demo/seongsu_walk_bus_walk.jsonl').readAsStringSync(),
      );
      final AppDependencies deps = AppDependencies.inMemory();
      addTearDown(deps.dispose);
      final _FakeLocationSource source = _FakeLocationSource();
      addTearDown(source.dispose);
      final RealExplorationRunner runner = RealExplorationRunner(
        dependencies: deps,
        locationSourceOverride: source,
      );
      addTearDown(runner.dispose);

      Future<void> walk(Iterable<TraceEvent> part) async {
        part.forEach(source.emit);
        await Future<void>.delayed(Duration.zero);
      }

      await runner.start();
      final int startMs = events.first.tMs;
      Iterable<TraceEvent> between(int fromS, int toS) => events.where(
        (TraceEvent e) =>
            e.tMs >= startMs + fromS * 1000 && e.tMs < startMs + toS * 1000,
      );

      await walk(between(0, 150));
      expect(runner.pendingPoints, isNotEmpty);
      runner.pause();
      expect(runner.isPaused, isTrue);
      expect(runner.isRunning, isTrue);
      expect(runner.motionMode, MotionMode.unknown);
      // 멈추기 전까지 걸은 칸은 확정한다
      expect(runner.pendingPoints, isEmpty);
      expect(runner.sessionUnlockedCount, greaterThan(0));
      final double metersAtPause = runner.walkMeters;
      final int unlockedAtPause = runner.sessionUnlockedCount;
      final int routeAtPause = deps.sessionRecorder.route.length;
      expect(metersAtPause, greaterThan(50));

      await walk(between(150, 200));
      expect(runner.walkMeters, metersAtPause);
      expect(runner.sessionUnlockedCount, unlockedAtPause);
      expect(deps.sessionRecorder.route, hasLength(routeAtPause));

      await runner.resume();
      expect(runner.isPaused, isFalse);
      expect(runner.walkMeters, metersAtPause);
      await walk(between(200, 300));
      expect(runner.walkMeters, greaterThan(metersAtPause));
      expect(deps.sessionRecorder.progress!.meters, runner.walkMeters);

      // 멈춘 채로 끝내도 기록이 남는다
      runner.pause();
      final double metersAtEnd = runner.walkMeters;
      final String? id = await runner.stopAndFinish();
      final saved = await deps.sessionRepository.getSessionWithRoute(id!);
      expect(saved!.session.walkDistanceM, metersAtEnd);
      expect(saved.session.newCells, runner.sessionUnlockedCount);
    });

    test('TraceRecorder가 연결되어 있으면 수신한 TraceEvent를 JSONL 파일로 기록한다', () async {
      final Directory tempDir = await Directory.systemTemp.createTemp(
        'fogwalk_real_runner_test_',
      );
      addTearDown(() => tempDir.delete(recursive: true));

      final AppDependencies deps = AppDependencies.inMemory();
      addTearDown(deps.dispose);

      final _FakeLocationSource source = _FakeLocationSource();
      addTearDown(source.dispose);

      final TraceRecorder recorder = TraceRecorder();
      final File outFile = File('${tempDir.path}/trace.jsonl');
      await recorder.start(outFile);
      addTearDown(recorder.stop);

      final RealExplorationRunner runner = RealExplorationRunner(
        dependencies: deps,
        locationSourceOverride: source,
        traceRecorder: recorder,
      );
      addTearDown(runner.dispose);

      await runner.start();
      source.emit(const ActivitySample(tMs: 1000, kind: ActivityKind.walking));
      source.emit(
        const LocationSample(
          tMs: 2000,
          lat: 37.5446,
          lng: 127.0557,
          accuracyM: 6.0,
        ),
      );
      source.emit(const StepSample(tMs: 3000, count: 4));
      await Future<void>.delayed(Duration.zero);

      await runner.stopAndFinish(saveSession: true);
      await recorder.stop();

      final List<TraceEvent> recorded = decodeTrace(
        await outFile.readAsString(),
      );
      expect(recorded.length, 3);
      expect(recorded[0], isA<ActivitySample>());
      expect(recorded[1], isA<LocationSample>());
      expect(recorded[2], isA<StepSample>());
    });

    test('displayDurationMs와 displaySteps는 일시정지를 제외하고 실시간으로 갱신된다', () async {
      final AppDependencies deps = AppDependencies.inMemory();
      addTearDown(deps.dispose);
      final _FakeLocationSource source = _FakeLocationSource();
      addTearDown(source.dispose);
      DateTime now = DateTime.fromMillisecondsSinceEpoch(1767000000000);
      final RealExplorationRunner runner = RealExplorationRunner(
        dependencies: deps,
        locationSourceOverride: source,
        clock: () => now,
      );
      addTearDown(runner.dispose);

      await runner.start();
      now = now.add(const Duration(seconds: 7));
      expect(runner.displayDurationMs, 7000);

      // 차량 상태가 아닐 때 들어온 걸음은 즉시 표시된다
      source.emit(const StepSample(tMs: 1000, count: 5));
      await Future<void>.delayed(Duration.zero);
      expect(runner.displaySteps, 5);

      // 일시정지 중에는 경과 시간이 늘어나지 않는다
      runner.pause();
      now = now.add(const Duration(seconds: 15));
      expect(runner.displayDurationMs, 7000);

      await runner.resume();
      now = now.add(const Duration(seconds: 3));
      expect(runner.displayDurationMs, 10000);

      await runner.stopAndFinish(saveSession: false);
    });

    test('위치 소스 시작이 실패하면 실행 상태와 세션을 남기지 않고 예외를 전달한다', () async {
      final AppDependencies deps = AppDependencies.inMemory();
      addTearDown(deps.dispose);

      final _FakeLocationSource failingSource = _FakeLocationSource(
        failOnStart: true,
      );
      addTearDown(failingSource.dispose);

      final RealExplorationRunner runner = RealExplorationRunner(
        dependencies: deps,
        locationSourceOverride: failingSource,
      );
      addTearDown(runner.dispose);

      await expectLater(runner.start(), throwsStateError);
      expect(runner.isRunning, isFalse);
      expect(deps.sessionRecorder.isRecording, isFalse);
    });

    test('still 30분 지속 시 자동 pause, 이후 1시간 추가 무응답 시 자동 저장·종료된다', () async {
      final AppDependencies deps = AppDependencies.inMemory();
      addTearDown(deps.dispose);
      final _FakeLocationSource source = _FakeLocationSource();
      addTearDown(source.dispose);

      DateTime now = DateTime.fromMillisecondsSinceEpoch(1767000000000);
      String? autoStoppedSessionId;
      final RealExplorationRunner runner = RealExplorationRunner(
        dependencies: deps,
        locationSourceOverride: source,
        clock: () => now,
        onAutoStopped: (String? id) => autoStoppedSessionId = id,
      );
      addTearDown(runner.dispose);

      await runner.start();
      // stillWindowMs(60초) 이상 같은 위치에 머물러 MotionMode.still 진입 유도
      for (int i = 0; i <= 15; i++) {
        source.emit(
          LocationSample(
            tMs: i * 5000,
            lat: 37.5446,
            lng: 127.0557,
            accuracyM: 6.0,
          ),
        );
      }
      await Future<void>.delayed(Duration.zero);
      expect(runner.motionMode, MotionMode.still);

      // 29분 경과 -> 아직 일시정지 아님
      now = now.add(const Duration(minutes: 29));
      await runner.checkSafeguards();
      expect(runner.isPaused, isFalse);

      // 30분 경과 -> 자동 pause
      now = now.add(const Duration(minutes: 1));
      await runner.checkSafeguards();
      expect(runner.isPaused, isTrue);
      expect(runner.isAutoPaused, isTrue);
      expect(runner.isRunning, isTrue);

      // 추가 59분 경과 -> 아직 자동 종료 아님
      now = now.add(const Duration(minutes: 59));
      await runner.checkSafeguards();
      expect(runner.isRunning, isTrue);
      expect(autoStoppedSessionId, isNull);

      // 추가 1시간(총 90분) 경과 -> 자동 저장·종료
      now = now.add(const Duration(minutes: 1));
      await runner.checkSafeguards();
      expect(runner.isRunning, isFalse);
      expect(autoStoppedSessionId, isNotNull);

      final saved = await deps.sessionRepository.getSessionWithRoute(
        autoStoppedSessionId!,
      );
      expect(saved, isNotNull);
    });

    test('자동 pause 후 1시간 이내에 resume하면 자동 종료되지 않는다', () async {
      final AppDependencies deps = AppDependencies.inMemory();
      addTearDown(deps.dispose);
      final _FakeLocationSource source = _FakeLocationSource();
      addTearDown(source.dispose);

      DateTime now = DateTime.fromMillisecondsSinceEpoch(1767000000000);
      String? autoStoppedSessionId;
      final RealExplorationRunner runner = RealExplorationRunner(
        dependencies: deps,
        locationSourceOverride: source,
        clock: () => now,
        onAutoStopped: (String? id) => autoStoppedSessionId = id,
      );
      addTearDown(runner.dispose);

      await runner.start();
      for (int i = 0; i <= 15; i++) {
        source.emit(
          LocationSample(
            tMs: i * 5000,
            lat: 37.5446,
            lng: 127.0557,
            accuracyM: 6.0,
          ),
        );
      }
      await Future<void>.delayed(Duration.zero);

      now = now.add(const Duration(minutes: 30));
      await runner.checkSafeguards();
      expect(runner.isAutoPaused, isTrue);

      // 40분 뒤 사용자가 다시 시작
      now = now.add(const Duration(minutes: 40));
      await runner.resume();
      expect(runner.isPaused, isFalse);
      expect(runner.isAutoPaused, isFalse);

      // 이후 30분 더 지나도(최초 자동 pause 기준 70분) 자동 종료되지 않음
      now = now.add(const Duration(minutes: 30));
      await runner.checkSafeguards();
      expect(runner.isRunning, isTrue);
      expect(autoStoppedSessionId, isNull);

      await runner.stopAndFinish(saveSession: false);
    });

    test('vehicle 25분 지속 시 탐험 끝내기 유도 알림 콜백을 1회만 호출한다', () async {
      final AppDependencies deps = AppDependencies.inMemory();
      addTearDown(deps.dispose);
      final _FakeLocationSource source = _FakeLocationSource();
      addTearDown(source.dispose);

      DateTime now = DateTime.fromMillisecondsSinceEpoch(1767000000000);
      int promptCount = 0;
      final RealExplorationRunner runner = RealExplorationRunner(
        dependencies: deps,
        locationSourceOverride: source,
        clock: () => now,
        onVehicleStopPrompt: () => promptCount++,
      );
      addTearDown(runner.dispose);

      await runner.start();
      source.emit(
        const ActivitySample(tMs: 1000, kind: ActivityKind.inVehicle),
      );
      await Future<void>.delayed(Duration.zero);
      expect(runner.motionMode, MotionMode.vehicle);

      now = now.add(const Duration(minutes: 24));
      await runner.checkSafeguards();
      expect(promptCount, 0);

      now = now.add(const Duration(minutes: 1));
      await runner.checkSafeguards();
      expect(promptCount, 1);

      // 동일 차량 구간에서 중복 발송되지 않아야 한다.
      now = now.add(const Duration(minutes: 10));
      await runner.checkSafeguards();
      expect(promptCount, 1);

      await runner.stopAndFinish(saveSession: false);
    });
  });
}

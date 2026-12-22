import 'dart:async';
import 'dart:io';

import 'package:app/app_dependencies.dart';
import 'package:app/data/database/app_database.dart';
import 'package:app/data/models/data_source_mode.dart';
import 'package:app/location/demo_exploration_runner.dart';
import 'package:app/location/demo_location_source.dart';
import 'package:app/unlock/model.dart';
import 'package:app/unlock/trace_io.dart';
import 'package:app/unlock/unlock_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('S10 데모 경로 에셋 (seongsu_walk_bus_walk.jsonl)', () {
    test('도보 -> 버스(신호 대기 포함) -> 도보 전환과 해금·지나친 칸을 모두 만들어낸다', () {
      final File assetFile = File('assets/demo/seongsu_walk_bus_walk.jsonl');
      expect(assetFile.existsSync(), isTrue);

      final List<TraceEvent> events = decodeTrace(assetFile.readAsStringSync());
      expect(events, isNotEmpty);

      final AppDependencies deps = AppDependencies.inMemory();
      addTearDown(deps.dispose);

      final UnlockEngine engine = UnlockEngine(
        cells: CellHierarchyIndexAdapter(deps.cellResolver),
      );
      final List<MotionMode> modes = <MotionMode>[];
      int pendingCount = 0;
      int unlockedCount = 0;
      int passedCount = 0;
      double maxWalkMeters = 0.0;

      void collect(List<UnlockEvent> emitted) {
        for (final UnlockEvent e in emitted) {
          switch (e) {
            case ModeChanged(:final mode):
              if (modes.isEmpty || modes.last != mode) {
                modes.add(mode);
              }
            case CellPending():
              pendingCount++;
            case CellUnlocked():
              unlockedCount++;
            case CellPassed():
              passedCount++;
            case WalkProgress(:final meters):
              if (meters > maxWalkMeters) {
                maxWalkMeters = meters;
              }
            case PendingCleared():
              break;
          }
        }
      }

      for (final TraceEvent event in events) {
        collect(engine.add(event));
      }
      collect(engine.finish(events.last.tMs));

      expect(
        modes,
        containsAllInOrder(<MotionMode>[
          MotionMode.walking,
          MotionMode.vehicle,
          MotionMode.walking,
        ]),
      );
      expect(pendingCount, greaterThan(0));
      expect(unlockedCount, greaterThanOrEqualTo(6));
      expect(passedCount, greaterThanOrEqualTo(3));
      expect(maxWalkMeters, greaterThan(500.0));
    });
  });

  group('DemoLocationSource 배속 재생', () {
    test('일시정지·재개·배속 변경·완료 콜백이 정상 동작한다', () async {
      final List<TraceEvent> sampleEvents = <TraceEvent>[
        const ActivitySample(tMs: 1000, kind: ActivityKind.walking),
        const LocationSample(
          tMs: 1000,
          lat: 37.5446,
          lng: 127.0557,
          accuracyM: 5.0,
        ),
        const StepSample(tMs: 2000, count: 2),
        const LocationSample(
          tMs: 4000,
          lat: 37.5448,
          lng: 127.0560,
          accuracyM: 5.0,
        ),
        const LocationSample(
          tMs: 7000,
          lat: 37.5450,
          lng: 127.0564,
          accuracyM: 5.0,
        ),
      ];

      final Completer<void> done = Completer<void>();
      final DemoLocationSource source = DemoLocationSource.fromEvents(
        sampleEvents,
        speedMultiplier: 100.0,
        onCompleted: () {
          if (!done.isCompleted) done.complete();
        },
      );
      addTearDown(source.dispose);

      final List<TraceEvent> received = <TraceEvent>[];
      final StreamSubscription<TraceEvent> sub = source.events.listen(
        received.add,
      );
      addTearDown(sub.cancel);

      await source.start();
      source.pause();
      expect(source.isPaused, isTrue);

      source.setSpeed(50.0);
      expect(source.speedMultiplier, 50.0);

      source.resume();
      expect(source.isPaused, isFalse);

      await done.future.timeout(const Duration(seconds: 5));
      expect(received.length, sampleEvents.length);
      expect(source.progress, 1.0);
      expect(source.latestLocation?.lat, 37.5450);
    });
  });

  group('DemoExplorationRunner 통합', () {
    test('DEMO 해금/지나친 칸을 REAL과 격리 저장하고 탐험 기록 저장 및 초기화가 된다', () async {
      final File assetFile = File('assets/demo/seongsu_walk_bus_walk.jsonl');
      final List<TraceEvent> events = decodeTrace(assetFile.readAsStringSync());
      final AppDependencies deps = AppDependencies.inMemory();
      addTearDown(deps.dispose);

      final Completer<String?> completed = Completer<String?>();
      final DemoLocationSource source = DemoLocationSource.fromEvents(
        events,
        speedMultiplier: 100.0,
      );
      addTearDown(source.dispose);

      final DemoExplorationRunner runner = DemoExplorationRunner(
        dependencies: deps,
        demoSourceOverride: source,
        initialSpeedMultiplier: 100.0,
        onSessionCompleted: (String? sessionId) {
          if (!completed.isCompleted) completed.complete(sessionId);
        },
      );
      addTearDown(runner.dispose);

      await runner.start();
      final String? sessionId = await completed.future.timeout(
        const Duration(seconds: 25),
      );

      expect(sessionId, isNotNull);
      expect(runner.sessionUnlockedCount, greaterThanOrEqualTo(6));
      expect(runner.sessionPassedCount, greaterThanOrEqualTo(3));

      final List<VisitedCell> demoUnlocked = await deps.cellRepository
          .getAllUnlockedCells(DataSourceMode.demo);
      final List<PassedCell> demoPassed = await deps.cellRepository
          .getAllPassedCells(DataSourceMode.demo);
      final List<VisitedCell> realUnlocked = await deps.cellRepository
          .getAllUnlockedCells(DataSourceMode.real);
      final List<PassedCell> realPassed = await deps.cellRepository
          .getAllPassedCells(DataSourceMode.real);

      expect(demoUnlocked, isNotEmpty);
      expect(demoPassed, isNotEmpty);
      expect(realUnlocked, isEmpty);
      expect(realPassed, isEmpty);

      final sessionWithRoute = await deps.sessionRepository.getSessionWithRoute(
        sessionId!,
      );
      expect(sessionWithRoute, isNotNull);
      expect(sessionWithRoute!.session.source, DataSourceMode.demo.dbValue);
      expect(sessionWithRoute.session.walkDistanceM, greaterThan(500.0));
      expect(sessionWithRoute.session.steps, greaterThan(0));

      await deps.demoDataManager.resetAllDemoData();
      expect(
        await deps.cellRepository.getAllUnlockedCells(DataSourceMode.demo),
        isEmpty,
      );
      expect(
        await deps.cellRepository.getAllPassedCells(DataSourceMode.demo),
        isEmpty,
      );
    });
  });
}

import 'dart:async';
import 'dart:io';

import 'package:app/app_dependencies.dart';
import 'package:app/fog/fog.dart';
import 'package:app/location/location_source.dart';
import 'package:app/main.dart';
import 'package:app/onboarding/onboarding_models.dart';
import 'package:app/onboarding/permission_channel.dart';
import 'package:app/unlock/model.dart';
import 'package:app/unlock/trace_io.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'explore_actions.dart';

class _TestRealLocationSource implements LocationSource {
  final StreamController<TraceEvent> _controller =
      StreamController<TraceEvent>.broadcast();

  LocationSample? _latest;
  bool _running = false;

  @override
  Stream<TraceEvent> get events => _controller.stream;

  @override
  LocationSample? get latestLocation => _latest;

  @override
  bool get isRunning => _running;

  @override
  Future<void> start() async {
    _running = true;
  }

  void emit(TraceEvent event) {
    if (!_running) return;
    if (event is LocationSample) {
      _latest = event;
    }
    _controller.add(event);
  }

  @override
  Future<void> stop() async {
    _running = false;
  }

  @override
  Future<void> dispose() async {
    _running = false;
    await _controller.close();
  }
}

void main() {
  testWidgets(
    'S10 REAL 모드 전체 흐름: 탐험 시작 → 위치·걸음 해금 → 상태 배지·정복률 갱신 → 탐험 끝내기 → 요약 화면',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final FakePermissionBridge permissions = FakePermissionBridge(
        initialStates: <AppPermissionKind, PermissionGrantState>{
          for (final AppPermissionKind kind in AppPermissionKind.values)
            kind: PermissionGrantState.granted,
        },
        ignoringBatteryOptimizations: true,
        manufacturer: 'google',
      );
      final AppDependencies deps = AppDependencies.inMemory(
        permissionBridge: permissions,
      );
      final _TestRealLocationSource fakeSource = _TestRealLocationSource();
      addTearDown(fakeSource.dispose);

      await tester.pumpWidget(
        FogExplorerApp(
          dependencies: deps,
          realLocationSourceFactory: () => fakeSource,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      // 기본 REAL 모드 확인 후 탐험 시작
      await tester.openDevTools();
      expect(find.text('REAL'), findsOneWidget);
      await tester.tap(find.text('탐험 시작'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('길게 눌러 끝내기'), findsOneWidget);
      expect(fakeSource.isRunning, isTrue);

      // 성수동 도보 → 버스 → 도보 트레이스 전체 주입
      final File assetFile = File('assets/demo/seongsu_walk_bus_walk.jsonl');
      final List<TraceEvent> events = decodeTrace(assetFile.readAsStringSync());
      for (final TraceEvent event in events) {
        fakeSource.emit(event);
      }
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // 마지막 구간은 도보 상태이고, 방금 들어선 칸은 해금 확인을 기다린다.
      expect(find.text('해금 확인 중 (2칸)'), findsOneWidget);
      expect(find.text('오늘 새 칸 +13'), findsOneWidget);

      // 탐험 끝내기 → 세션 저장 후 요약 화면으로 이동
      await tester.holdToEnd();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 400)),
      );
      await tester.pumpAndSettle();

      expect(find.text('공유 카드 만들기'), findsOneWidget);
      expect(fakeSource.isRunning, isFalse);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
      await deps.dispose();
    },
  );
  testWidgets('알림에서 일시정지·다시 시작하고, 화면이 닫힌 채 끝내도 다시 열면 요약이 보인다', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    const MethodChannel channel = MethodChannel('fog/notification');
    final List<MethodCall> sent = <MethodCall>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (MethodCall call) async {
      sent.add(call);
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    Future<void> tapAction(String action) async {
      await messenger.handlePlatformMessage(
        channel.name,
        channel.codec.encodeMethodCall(MethodCall(action)),
        (_) {},
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 400)),
      );
      await tester.pump();
    }

    final AppDependencies deps = AppDependencies.inMemory(
      permissionBridge: FakePermissionBridge(
        initialStates: <AppPermissionKind, PermissionGrantState>{
          for (final AppPermissionKind kind in AppPermissionKind.values)
            kind: PermissionGrantState.granted,
        },
        ignoringBatteryOptimizations: true,
        manufacturer: 'google',
      ),
    );
    final _TestRealLocationSource source = _TestRealLocationSource();
    addTearDown(source.dispose);
    await tester.pumpWidget(
      FogExplorerApp(
        dependencies: deps,
        realLocationSourceFactory: () => source,
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.text('탐험 시작'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    decodeTrace(
      File('assets/demo/seongsu_walk_bus_walk.jsonl').readAsStringSync(),
    ).forEach(source.emit);
    await tester.pump(const Duration(seconds: 1));
    expect(sent.last.arguments['title'], '탐험 중 · 해금 확인 중 (2칸)');
    expect(sent.last.arguments['text'], contains('걸음 · 새 칸 +'));
    expect(sent.last.arguments['demo'], isFalse);

    await tapAction('pause');
    expect(sent.last.arguments['title'], '탐험 일시정지');
    expect(find.text('일시정지'), findsOneWidget);
    await tapAction('resume');
    expect(sent.last.arguments['paused'], isFalse);
    expect(find.text('다시 시작'), findsNothing);

    for (final AppLifecycleState state in <AppLifecycleState>[
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.detached,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pump();
    expect(find.byType(FogMapView), findsNothing);
    await tapAction('stop');
    expect(sent.last.method, 'clear');
    expect(source.isRunning, isFalse);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('공유 카드 만들기'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
    await deps.dispose();
  });
}

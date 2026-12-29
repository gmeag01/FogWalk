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
      expect(find.text('해금 확인 중 (1칸)'), findsOneWidget);
      expect(find.text('오늘 새 칸 +14'), findsOneWidget);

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
  testWidgets('지도 화면의 종료 버튼을 짧게 누르면 일시정지하고, 다시 누르면 이어 간다', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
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
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.text('탐험 시작'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    // 화면 읽기 도구에서는 두 번 탭하면 일시정지, 길게 누르면 끝내기 확인이다
    expect(
      tester.getSemantics(find.bySemanticsLabel('탐험 일시정지')),
      isSemantics(hasTapAction: true, hasLongPressAction: true),
    );

    await tester.tapPauseButton();
    expect(find.text('일시정지'), findsOneWidget);
    expect(find.text('눌러서 다시 시작'), findsOneWidget);

    // 0.2초를 넘긴 중간 홀드(0.3초)는 다시 시작으로 처리하지 않고 안내만 띄운다
    await tester.holdToEnd(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(find.text('길게 누르면 탐험이 끝나요.'), findsOneWidget);
    expect(find.text('일시정지'), findsOneWidget);
    ScaffoldMessenger.of(tester.element(find.text('일시정지')))
        .removeCurrentSnackBar();
    await tester.pumpAndSettle();

    // 끝내려다 일찍 떼면 안내만 하고 멈춘 채로 둔다
    await tester.holdToEnd(const Duration(milliseconds: 700));
    await tester.pumpAndSettle();
    expect(find.text('길게 누르면 탐험이 끝나요.'), findsOneWidget);
    expect(find.text('일시정지'), findsOneWidget);
    ScaffoldMessenger.of(tester.element(find.text('일시정지')))
        .removeCurrentSnackBar();
    await tester.pumpAndSettle();

    await tester.tapPauseButton();
    expect(find.text('일시정지'), findsNothing);
    expect(find.text('눌러서 일시정지'), findsOneWidget);

    // 멈춘 채로도 길게 누르면 끝난다
    await tester.tapPauseButton();
    await tester.holdToEnd();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 400)),
    );
    await tester.pumpAndSettle();
    expect(find.text('공유 카드 만들기'), findsOneWidget);
    expect(source.isRunning, isFalse);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
    await deps.dispose();
  });

  testWidgets('탐험 중 하단 시트를 접고 펼칠 수 있고 다이어리·지역 정복률로 바로 이동한다', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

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
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.text('탐험 시작'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    // 탐험 중에도 다이어리·지역 정복률·설정 바로가기가 보인다
    expect(find.text('다이어리'), findsOneWidget);
    expect(find.text('지역 정복률'), findsOneWidget);
    expect(find.text('설정'), findsOneWidget);

    // 핸들 탭으로 접기 → 미니 바로 전환
    await tester.tap(find.bySemanticsLabel('탐험 패널 접기'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('탐험 패널 펼치기'), findsOneWidget);
    expect(find.text('길게 눌러 끝내기'), findsNothing);
    expect(find.byTooltip('핀 남기기'), findsOneWidget);
    expect(find.byTooltip('탐험 일시정지'), findsOneWidget);

    // 미니 바 위로 스와이프해 다시 펼치기
    await tester.drag(
      find.bySemanticsLabel('탐험 패널 펼치기'),
      const Offset(0, -100),
    );
    await tester.pumpAndSettle();
    expect(find.text('길게 눌러 끝내기'), findsOneWidget);

    // 아래로 스와이프해 다시 접기
    await tester.drag(find.bySemanticsLabel('탐험 패널 접기'), const Offset(0, 100));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('탐험 패널 펼치기'), findsOneWidget);

    // 다시 펼친 뒤 다이어리와 지역 정복률 화면에 진입할 수 있다
    await tester.tap(find.bySemanticsLabel('탐험 패널 펼치기'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('다이어리'));
    await tester.pumpAndSettle();
    expect(find.text('아직 탐험 기록이 없어요.'), findsOneWidget);
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('지역 정복률'));
    await tester.pumpAndSettle();
    expect(find.text('지역 정복률'), findsWidgets);
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
    await deps.dispose();
  });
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
    expect(sent.last.arguments['title'], '탐험 중 · 해금 확인 중 (1칸)');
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

  testWidgets('DEMO 개발 도구에서 패시브 발견 시뮬레이션·추천 보기 토글·초기화가 동작한다', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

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

    await tester.pumpWidget(FogExplorerApp(dependencies: deps));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    await tester.openDevTools();
    await tester.tap(find.text('REAL'));
    await tester.pumpAndSettle();
    expect(find.text('DEMO'), findsNWidgets(2));
    expect(find.text('패시브 발견 시뮬'), findsOneWidget);
    expect(find.text('추천 보기 OFF'), findsOneWidget);

    await tester.tap(find.text('패시브 발견 시뮬'));
    await tester.pumpAndSettle();
    expect(find.textContaining('새로운 동네를 발견했어요!'), findsOneWidget);
    final FogMapView afterDiscovery = tester.widget<FogMapView>(
      find.byType(FogMapView),
    );
    expect(afterDiscovery.discoverySpots, hasLength(1));

    ScaffoldMessenger.of(tester.element(find.byType(FogMapView)))
        .removeCurrentSnackBar();
    await tester.pumpAndSettle();

    await tester.tap(find.text('추천 보기 OFF'));
    await tester.pumpAndSettle();
    expect(find.text('추천 보기 ON'), findsOneWidget);
    final FogMapView afterRec = tester.widget<FogMapView>(
      find.byType(FogMapView),
    );
    expect(afterRec.showRecommendations, isTrue);
    expect(afterRec.recommendedSpots, hasLength(7));

    await tester.tap(find.text('DEMO 초기화'));
    await tester.pumpAndSettle();
    final FogMapView afterReset = tester.widget<FogMapView>(
      find.byType(FogMapView),
    );
    expect(afterReset.discoverySpots, isEmpty);
    expect(afterReset.showRecommendations, isFalse);
    expect(find.text('추천 보기 OFF'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
    await deps.dispose();
  });
}

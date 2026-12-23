import 'dart:async';

import 'package:app/app_dependencies.dart';
import 'package:app/conquest/conquest_models.dart';
import 'package:app/conquest/widgets/conquest_level_up_banner.dart';
import 'package:app/location/fog_location_channel.dart';
import 'package:app/location/location_source.dart';
import 'package:app/main.dart';
import 'package:app/onboarding/onboarding_models.dart';
import 'package:app/onboarding/permission_channel.dart';
import 'package:app/pins/widgets/pin_adjust_screen.dart';
import 'package:app/theme/app_icons.dart';
import 'package:app/unlock/geo.dart';
import 'package:app/unlock/model.dart';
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

class _FakePinLocationChannel extends FogLocationChannel {
  _FakePinLocationChannel(this._nextFix);

  final CurrentLocationFix? _nextFix;

  @override
  Future<CurrentLocationFix?> getCurrentLocation({
    int timeoutMs = 15000,
  }) async {
    return _nextFix;
  }
}

void main() {
  testWidgets('#22 권한 거부(#ready-denied): 설정 열기 및 복귀 시 자동 재확인', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final FakePermissionBridge permissions = FakePermissionBridge(
      initialStates: <AppPermissionKind, PermissionGrantState>{
        AppPermissionKind.preciseLocation: PermissionGrantState.denied,
      },
      nextRequestResults: <AppPermissionKind, PermissionGrantState>{
        AppPermissionKind.preciseLocation: PermissionGrantState.denied,
      },
      ignoringBatteryOptimizations: true,
    );
    final AppDependencies deps = AppDependencies.inMemory(
      permissionBridge: permissions,
    );

    await tester.pumpWidget(FogExplorerApp(dependencies: deps));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('탐험을 시작할까요?'), findsOneWidget);
    expect(find.text('탐험 시작'), findsOneWidget);

    await tester.tap(find.text('탐험 시작'));
    await tester.pumpAndSettle();

    // 정밀 위치 설명 시트 진행 -> 시스템 요청에서 거부 반환
    await tester.tap(find.text('권한 허용하기'));
    await tester.pumpAndSettle();

    expect(find.text('위치 권한이 꺼져 있어요'), findsOneWidget);
    expect(find.text('탐험하려면 정밀 위치가 필요해요.'), findsOneWidget);
    expect(find.text('설정 열기'), findsOneWidget);

    await tester.tap(find.text('설정 열기'));
    await tester.pump();
    expect(permissions.appSettingsOpenCount, 1);

    // 설정에서 권한을 허용하고 앱으로 복귀(resumed)하면 #ready로 돌아온다.
    permissions.setState(
      AppPermissionKind.preciseLocation,
      PermissionGrantState.granted,
    );
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('탐험을 시작할까요?'), findsOneWidget);
    expect(find.text('탐험 시작'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
    await deps.dispose();
  });

  testWidgets('EXP-6 걸음 권한만 거부: 탐험은 시작되고 안내 문구 표시 후 허용 복귀 시 제거', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final FakePermissionBridge permissions = FakePermissionBridge(
      initialStates: <AppPermissionKind, PermissionGrantState>{
        AppPermissionKind.preciseLocation: PermissionGrantState.granted,
        AppPermissionKind.activityRecognition: PermissionGrantState.denied,
        AppPermissionKind.notifications: PermissionGrantState.granted,
      },
      nextRequestResults: <AppPermissionKind, PermissionGrantState>{
        AppPermissionKind.activityRecognition: PermissionGrantState.denied,
      },
      ignoringBatteryOptimizations: true,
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

    await tester.tap(find.text('탐험 시작'));
    await tester.pumpAndSettle();

    // 신체 활동 설명 시트 진행 -> 거부되어도 탐험은 시작된다.
    await tester.tap(find.text('권한 허용하기'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(fakeSource.isRunning, isTrue);
    expect(find.text('걸음 권한이 꺼져 있어 칸이 열리지 않아요.'), findsOneWidget);

    permissions.setState(
      AppPermissionKind.activityRecognition,
      PermissionGrantState.granted,
    );
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('걸음 권한이 꺼져 있어 칸이 열리지 않아요.'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
    await deps.dispose();
  });

  testWidgets('#23 정복률 단계 돌파(#levelup): 4초 자동 닫힘 및 [정복률 보기] 이동', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final AppDependencies deps = AppDependencies.inMemory();

    await tester.pumpWidget(FogExplorerApp(dependencies: deps));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    await tester.openDevTools();
    final Finder unlockBtn = find.text('성수2가3동 도보 칸 1개 해금 테스트');

    // 3/10칸 (30.0%) -> 25% 단계 돌파
    for (int i = 0; i < 3; i++) {
      await tester.tap(unlockBtn);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
    }

    expect(find.text('성수2가3동 25% 달성'), findsOneWidget);
    expect(find.text('50%까지 2칸 남았어요'), findsOneWidget);
    expect(find.text('정복률 보기'), findsOneWidget);

    // 4초 뒤 자동 닫힘
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    expect(find.text('성수2가3동 25% 달성'), findsNothing);

    // 5/10칸 (50.0%) -> 50% 단계 돌파 후 [정복률 보기] 이동
    for (int i = 0; i < 2; i++) {
      await tester.tap(unlockBtn);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
    }

    expect(find.text('성수2가3동 50% 달성'), findsOneWidget);
    await tester.tap(find.text('정복률 보기'));
    await tester.pumpAndSettle();

    expect(find.text('지역 정복률'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
    await deps.dispose();
  });

  testWidgets('#23 백그라운드 단계 돌파는 화면 복귀 시 1회 표시한다', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final AppDependencies deps = AppDependencies.inMemory();

    await tester.pumpWidget(FogExplorerApp(dependencies: deps));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    await tester.openDevTools();
    final Finder unlockBtn = find.text('성수2가3동 도보 칸 1개 해금 테스트');

    // 2/10칸 (20.0%)까지 먼저 해금
    for (int i = 0; i < 2; i++) {
      await tester.tap(unlockBtn);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(find.text('성수2가3동 25% 달성'), findsNothing);

    // 화면을 끈(paused) 상태에서 3번째 칸 해금 -> 배너 미표시
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.tap(unlockBtn);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('성수2가3동 25% 달성'), findsNothing);

    // 화면 복귀(resumed) 시 대기 중인 배너가 1회 표시된다.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('성수2가3동 25% 달성'), findsOneWidget);

    // 4초 뒤 타이머를 정리하고 언마운트한다.
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
    await deps.dispose();
  });

  testWidgets('#23 100% 정복 배너는 정복 문구와 정복 배지를 표시한다', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ConquestLevelUpBanner(
            event: const ConquestLevelUpEvent(
              dongCode: '1120069000',
              dongName: '성수2가3동',
              achievedTier: ConquestBadgeTier.conquered,
              previousRatePercent: 90.0,
              ratePercent: 100.0,
              nextMilestone: null,
            ),
            onViewRegions: () {},
          ),
        ),
      ),
    );

    expect(find.text('성수2가3동 정복'), findsOneWidget);
    expect(find.text('정복 배지를 받았어요'), findsOneWidget);
    expect(find.text('정복'), findsOneWidget);
  });

  test('clampPinToErrorRadius는 반경 이내는 유지하고 초과는 100m 경계에 고정한다', () {
    const double anchorLat = 37.5446;
    const double anchorLng = 127.0557;

    final inside = clampPinToErrorRadius(
      anchorLat: anchorLat,
      anchorLng: anchorLng,
      targetLat: anchorLat + 0.0003,
      targetLng: anchorLng,
      maxRadiusMeters: 100.0,
    );
    expect(inside.clamped, isFalse);
    expect(inside.lat, closeTo(anchorLat + 0.0003, 1e-9));

    final outside = clampPinToErrorRadius(
      anchorLat: anchorLat,
      anchorLng: anchorLng,
      targetLat: anchorLat + 0.003,
      targetLng: anchorLng,
      maxRadiusMeters: 100.0,
    );
    expect(outside.clamped, isTrue);
    final double clampedDist = distanceM(
      anchorLat,
      anchorLng,
      outside.lat,
      outside.lng,
    );
    expect(clampedDist, closeTo(100.0, 1.0));
  });

  testWidgets('#24 핀 위치 직접 옮기기(#pin-adjust): 오차 원 경계 제한, 확정 및 취소', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    PinAdjustResult? confirmed;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (BuildContext context) => Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: () async {
                  confirmed = await Navigator.of(context).push<PinAdjustResult>(
                    MaterialPageRoute<PinAdjustResult>(
                      builder: (_) => const PinAdjustScreen(
                        anchorLat: 37.5446,
                        anchorLng: 127.0557,
                        radiusMeters: 100.0,
                      ),
                    ),
                  );
                },
                child: const Text('열기'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();

    expect(find.text('위치를 정확히 잡지 못했어요'), findsOneWidget);
    expect(find.text('핀을 끌어 실제 위치에 맞춰 주세요.'), findsOneWidget);
    expect(find.text('오차 범위 안에서만 옮길 수 있어요 · 반경 100m'), findsOneWidget);
    expect(find.text('취소'), findsOneWidget);
    expect(find.text('이 위치로 정하기'), findsOneWidget);

    // 반경 96px 밖으로 크게 드래그하면 경계 문구로 바뀌고 좌표가 100m 이내로 제한된다.
    await tester.drag(find.byType(PinAdjustScreen), const Offset(240, 0));
    await tester.pump();
    expect(find.text('오차 범위 안에서만 옮길 수 있어요.'), findsOneWidget);

    await tester.tap(find.text('이 위치로 정하기'));
    await tester.pumpAndSettle();
    expect(confirmed, isNotNull);
    expect(
      distanceM(37.5446, 127.0557, confirmed!.lat, confirmed!.lng),
      lessThanOrEqualTo(101.0),
    );

    // 취소 시 null 반환
    confirmed = const PinAdjustResult(lat: 0, lng: 0);
    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('취소'));
    await tester.pumpAndSettle();
    expect(confirmed, isNull);
  });

  testWidgets('#24 PIN-3 통합: 30m 초과 측정 실패 시 #pin-adjust를 거쳐 핀 추가로 이동한다', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final FakePermissionBridge permissions = FakePermissionBridge(
      initialStates: <AppPermissionKind, PermissionGrantState>{
        for (final AppPermissionKind kind in AppPermissionKind.values)
          kind: PermissionGrantState.granted,
      },
      ignoringBatteryOptimizations: true,
    );
    final _FakePinLocationChannel fakeLocation = _FakePinLocationChannel(
      CurrentLocationFix(
        lat: 37.5446,
        lng: 127.0557,
        accuracyM: 65.0,
        fixedAtMs: DateTime.now().millisecondsSinceEpoch,
        elapsedMs: 12000,
        isMock: false,
      ),
    );
    final AppDependencies deps = AppDependencies.inMemory(
      permissionBridge: permissions,
      locationChannel: fakeLocation,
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

    await tester.tap(find.text('탐험 시작'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    await tester.tap(find.byIcon(AppIcons.pin));
    await tester.pumpAndSettle();

    expect(find.text('위치를 정확히 잡지 못했어요'), findsOneWidget);
    await tester.tap(find.text('이 위치로 정하기'));
    await tester.pumpAndSettle();

    expect(find.text('핀 저장'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
    await deps.dispose();
  });

  testWidgets('#24 PIN-3 mock 위치 차단: 가짜 위치면 안내 스낵바만 띄우고 핀 화면을 열지 않는다', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final FakePermissionBridge permissions = FakePermissionBridge(
      initialStates: <AppPermissionKind, PermissionGrantState>{
        for (final AppPermissionKind kind in AppPermissionKind.values)
          kind: PermissionGrantState.granted,
      },
      ignoringBatteryOptimizations: true,
    );
    final _FakePinLocationChannel fakeLocation = _FakePinLocationChannel(
      CurrentLocationFix(
        lat: 37.5446,
        lng: 127.0557,
        accuracyM: 5.0,
        fixedAtMs: DateTime.now().millisecondsSinceEpoch,
        elapsedMs: 500,
        isMock: true,
      ),
    );
    final AppDependencies deps = AppDependencies.inMemory(
      permissionBridge: permissions,
      locationChannel: fakeLocation,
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

    await tester.tap(find.text('탐험 시작'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    await tester.tap(find.byIcon(AppIcons.pin));
    await tester.pumpAndSettle();

    expect(find.text('가짜 위치에서는 핀을 저장할 수 없어요.'), findsOneWidget);
    expect(find.text('위치를 정확히 잡지 못했어요'), findsNothing);
    expect(find.text('핀 저장'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
    await deps.dispose();
  });

  testWidgets('#28 다이어리 빈 상태(#diary-empty): 점선 육각형 안내와 [탐험 시작하기]로 지도 복귀', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final AppDependencies deps = AppDependencies.inMemory();

    await tester.pumpWidget(FogExplorerApp(dependencies: deps));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    await tester.tap(find.text('다이어리'));
    await tester.pumpAndSettle();

    expect(find.text('아직 탐험 기록이 없어요.'), findsOneWidget);
    expect(find.text('걸으면 여기에 쌓여요.'), findsOneWidget);
    expect(find.text('탐험 시작하기'), findsOneWidget);
    expect(find.text('지도로 돌아가기'), findsNothing);

    await tester.tap(find.text('탐험 시작하기'));
    await tester.pumpAndSettle();
    expect(find.text('탐험을 시작할까요?'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
    await deps.dispose();
  });
}

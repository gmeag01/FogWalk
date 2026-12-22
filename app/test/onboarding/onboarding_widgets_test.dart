import 'package:app/app_dependencies.dart';
import 'package:app/main.dart';
import 'package:app/onboarding/onboarding_models.dart';
import 'package:app/onboarding/permission_channel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('와이어프레임 03(#intro) 첫 실행 화면에서 [지도 둘러보기] 후 #ready 진입(권한 미요청)', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final FakePermissionBridge bridge = FakePermissionBridge();
    final AppDependencies deps = AppDependencies.inMemory(
      permissionBridge: bridge,
    );

    await tester.pumpWidget(
      FogExplorerApp(dependencies: deps, initialOnboardingCompleted: false),
    );
    await tester.pumpAndSettle();

    // 와이어프레임 03 첫 실행 화면 확인 (ONB-1: 권한 미요청)
    expect(find.text('F O G W A L K'), findsOneWidget);
    expect(find.text('지도 둘러보기'), findsOneWidget);
    expect(bridge.requestLog, isEmpty);

    await tester.tap(find.text('지도 둘러보기'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(await deps.onboardingService.isOnboardingCompleted(), isTrue);
    expect(find.text('탐험을 시작할까요?'), findsOneWidget);
    expect(find.text('탐험 시작'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
    await deps.dispose();
  });

  testWidgets('#ready에서 [탐험 시작] 탭 시 정밀 위치->걸음->알림 순차 요청 및 삼성 절전 안내 후 #map 전환', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final FakePermissionBridge bridge = FakePermissionBridge(
      ignoringBatteryOptimizations: false,
      manufacturer: 'samsung',
    );
    final AppDependencies deps = AppDependencies.inMemory(
      permissionBridge: bridge,
    );

    await tester.pumpWidget(FogExplorerApp(dependencies: deps));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    // 탐험 시작 탭 -> 정밀 위치 -> 신체 활동 -> 알림 -> 삼성 절전 안내 -> #map 전환
    await tester.tap(find.text('탐험 시작'));
    await tester.pumpAndSettle();

    expect(find.text('정밀 위치 권한 안내'), findsOneWidget);
    await tester.tap(find.text('권한 허용하기'));
    await tester.pumpAndSettle();

    expect(find.text('신체 활동 (걸음 감지) 권한 안내'), findsOneWidget);
    await tester.tap(find.text('권한 허용하기'));
    await tester.pumpAndSettle();

    expect(find.text('알림 권한 안내'), findsOneWidget);
    await tester.tap(find.text('권한 허용하기'));
    await tester.pumpAndSettle();

    expect(find.text('삼성 절전 예외 안내'), findsOneWidget);
    await tester.tap(find.text('배터리 설정 열기'));
    await tester.pumpAndSettle();
    expect(bridge.batterySettingsOpenCount, 1);

    await tester.tap(find.text('확인했어요'));
    await tester.pumpAndSettle();

    // 와이어프레임 01(#map) 탐험 중 HUD 확인
    expect(find.text('위치 확인 중'), findsOneWidget);
    expect(find.text('길게 눌러 끝내기'), findsOneWidget);
    expect(find.text('핀 남기기'), findsOneWidget);
    expect(bridge.requestLog, const <AppPermissionKind>[
      AppPermissionKind.preciseLocation,
      AppPermissionKind.activityRecognition,
      AppPermissionKind.notifications,
    ]);
    expect(await deps.onboardingService.isSamsungBatteryGuideShown(), isTrue);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
    await deps.dispose();
  });
}

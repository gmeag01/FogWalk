import 'package:app/app_dependencies.dart';
import 'package:app/main.dart';
import 'package:app/onboarding/onboarding_models.dart';
import 'package:app/onboarding/permission_channel.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  const MethodChannel locationChannel = MethodChannel('fog/location');

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(locationChannel, null);
  });

  testWidgets(
    '초기 실행 시 정밀 위치 권한이 이미 허용되어 있으면 팝업 없이 getCurrentLocation()을 1회 호출한다',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      int getCurrentLocationCalls = 0;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(locationChannel, (MethodCall call) async {
            if (call.method == 'getCurrentLocation') {
              getCurrentLocationCalls++;
              return <String, Object?>{
                'lat': 37.5480,
                'lng': 127.0580,
                'accuracyM': 6.0,
                'fixedAtMs': 1767000000000,
                'elapsedMs': 1000,
                'isMock': false,
              };
            }
            return null;
          });

      final FakePermissionBridge bridge = FakePermissionBridge(
        initialStates: const <AppPermissionKind, PermissionGrantState>{
          AppPermissionKind.preciseLocation: PermissionGrantState.granted,
        },
        ignoringBatteryOptimizations: true,
      );
      final AppDependencies deps = AppDependencies.inMemory(
        permissionBridge: bridge,
      );

      await tester.pumpWidget(FogExplorerApp(dependencies: deps));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(getCurrentLocationCalls, 1);
      // ONB-1: 권한 요청 팝업을 띄우지 않아야 한다.
      expect(bridge.requestLog, isEmpty);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
      await deps.dispose();
    },
  );

  testWidgets('초기 실행 시 정밀 위치 권한이 없으면 getCurrentLocation()을 호출하지 않는다 (ONB-1)', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    int getCurrentLocationCalls = 0;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(locationChannel, (MethodCall call) async {
          if (call.method == 'getCurrentLocation') {
            getCurrentLocationCalls++;
          }
          return null;
        });

    final FakePermissionBridge bridge = FakePermissionBridge(
      initialStates: const <AppPermissionKind, PermissionGrantState>{
        AppPermissionKind.preciseLocation: PermissionGrantState.denied,
      },
    );
    final AppDependencies deps = AppDependencies.inMemory(
      permissionBridge: bridge,
    );

    await tester.pumpWidget(FogExplorerApp(dependencies: deps));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(getCurrentLocationCalls, 0);
    expect(bridge.requestLog, isEmpty);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
    await deps.dispose();
  });

  testWidgets('위치 권한 미허용 상태에서 내 위치 버튼 탭 시 안내 스낵바와 권한 허용 액션을 표시한다', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    int getCurrentLocationCalls = 0;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(locationChannel, (MethodCall call) async {
          if (call.method == 'getCurrentLocation') {
            getCurrentLocationCalls++;
          }
          return null;
        });

    final FakePermissionBridge bridge = FakePermissionBridge(
      initialStates: const <AppPermissionKind, PermissionGrantState>{
        AppPermissionKind.preciseLocation: PermissionGrantState.denied,
      },
    );
    final AppDependencies deps = AppDependencies.inMemory(
      permissionBridge: bridge,
    );

    await tester.pumpWidget(FogExplorerApp(dependencies: deps));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.byTooltip('내 위치'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(getCurrentLocationCalls, 0);
    expect(find.text('내 위치를 보려면 정밀 위치 권한이 필요합니다.'), findsOneWidget);
    expect(find.text('권한 허용'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
    await deps.dispose();
  });

  testWidgets('위치 권한이 영구 거부된 상태에서 내 위치 버튼 탭 시 설정 열기 액션을 표시한다', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final FakePermissionBridge bridge = FakePermissionBridge(
      initialStates: const <AppPermissionKind, PermissionGrantState>{
        AppPermissionKind.preciseLocation:
            PermissionGrantState.permanentlyDenied,
      },
    );
    final AppDependencies deps = AppDependencies.inMemory(
      permissionBridge: bridge,
    );

    await tester.pumpWidget(FogExplorerApp(dependencies: deps));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.byTooltip('내 위치'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('내 위치를 보려면 정밀 위치 권한이 필요합니다.'), findsOneWidget);
    expect(
      find.descendant(of: find.byType(SnackBar), matching: find.text('설정 열기')),
      findsOneWidget,
    );

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
    await deps.dispose();
  });

  testWidgets('위치 조회가 타임아웃/실패하면 성수역 이동 대신 위치 조회 실패 스낵바를 표시한다', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(locationChannel, (MethodCall call) async {
          if (call.method == 'getCurrentLocation') {
            throw PlatformException(
              code: 'LOCATION_TIMEOUT',
              message: 'timeout',
            );
          }
          return null;
        });

    final FakePermissionBridge bridge = FakePermissionBridge(
      initialStates: const <AppPermissionKind, PermissionGrantState>{
        AppPermissionKind.preciseLocation: PermissionGrantState.granted,
      },
      ignoringBatteryOptimizations: true,
    );
    final AppDependencies deps = AppDependencies.inMemory(
      permissionBridge: bridge,
    );

    await tester.pumpWidget(FogExplorerApp(dependencies: deps));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.byTooltip('내 위치'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(
      find.text('현재 위치를 가져오지 못했습니다. GPS 상태를 확인한 뒤 다시 시도해 주세요.'),
      findsOneWidget,
    );

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
    await deps.dispose();
  });
}

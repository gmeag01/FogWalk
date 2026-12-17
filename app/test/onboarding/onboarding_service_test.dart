import 'package:app/data/database/app_database.dart';
import 'package:app/data/repositories/settings_repository.dart';
import 'package:app/onboarding/onboarding_models.dart';
import 'package:app/onboarding/onboarding_service.dart';
import 'package:app/onboarding/permission_channel.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late SettingsRepository settingsRepo;

  setUp(() {
    db = AppDatabase.inMemory();
    settingsRepo = SettingsRepository(db);
  });

  tearDown(() async {
    await db.close();
  });

  test(
    '탐험 시작 시 정밀 위치 -> 신체 활동 -> 알림 순서로 하나씩 요청하고 삼성 절전 안내를 1회만 노출한다',
    () async {
      final FakePermissionBridge bridge = FakePermissionBridge(
        ignoringBatteryOptimizations: false,
        manufacturer: 'samsung',
      );
      final OnboardingService service = OnboardingService(
        settingsRepository: settingsRepo,
        permissionBridge: bridge,
      );

      final List<AppPermissionKind> promptedOrder = <AppPermissionKind>[];
      final ExplorationPermissionResult first = await service
          .ensureExplorationPermissions(
            onRationale:
                (PermissionStepSpec spec, PermissionGrantState _) async {
                  promptedOrder.add(spec.kind);
                  return true;
                },
          );

      expect(first.canStartTracking, isTrue);
      expect(first.stoppedAt, isNull);
      expect(first.shouldShowBatteryGuide, isTrue);
      expect(promptedOrder, const <AppPermissionKind>[
        AppPermissionKind.preciseLocation,
        AppPermissionKind.activityRecognition,
        AppPermissionKind.notifications,
      ]);
      expect(bridge.requestLog, AppPermissionKind.explorationOrder);

      // 삼성 절전 안내 완료 표시 후에는 다시 띄우지 않는다.
      await service.markSamsungBatteryGuideShown();
      final ExplorationPermissionResult second = await service
          .ensureExplorationPermissions();
      expect(second.canStartTracking, isTrue);
      expect(second.shouldShowBatteryGuide, isFalse);
    },
  );

  test('정밀 위치가 거부되거나 대략적 위치만 허용되면 다음 권한을 묻지 않고 탐험을 중단한다', () async {
    final FakePermissionBridge bridge = FakePermissionBridge(
      nextRequestResults: const <AppPermissionKind, PermissionGrantState>{
        AppPermissionKind.preciseLocation: PermissionGrantState.approximateOnly,
      },
    );
    final OnboardingService service = OnboardingService(
      settingsRepository: settingsRepo,
      permissionBridge: bridge,
    );

    final ExplorationPermissionResult result = await service
        .ensureExplorationPermissions();

    expect(result.canStartTracking, isFalse);
    expect(result.stoppedAt, AppPermissionKind.preciseLocation);
    expect(result.shouldShowBatteryGuide, isFalse);
    expect(bridge.requestLog, const <AppPermissionKind>[
      AppPermissionKind.preciseLocation,
    ]);
  });

  test('신체 활동이나 알림을 거부해도 정밀 위치가 허용되면 탐험 시작은 가능하다', () async {
    final FakePermissionBridge bridge = FakePermissionBridge(
      nextRequestResults: const <AppPermissionKind, PermissionGrantState>{
        AppPermissionKind.preciseLocation: PermissionGrantState.granted,
        AppPermissionKind.activityRecognition: PermissionGrantState.denied,
        AppPermissionKind.notifications: PermissionGrantState.denied,
      },
      ignoringBatteryOptimizations: true,
    );
    final OnboardingService service = OnboardingService(
      settingsRepository: settingsRepo,
      permissionBridge: bridge,
    );

    final ExplorationPermissionResult result = await service
        .ensureExplorationPermissions();

    expect(result.canStartTracking, isTrue);
    expect(result.shouldShowBatteryGuide, isFalse);
    expect(
      result.finalStates[AppPermissionKind.activityRecognition],
      PermissionGrantState.denied,
    );
    expect(
      result.finalStates[AppPermissionKind.notifications],
      PermissionGrantState.denied,
    );
  });

  test('카메라 권한은 촬영 시점에만 단독 요청하며 영구 거부 상태에서는 앱 설정을 연다', () async {
    final FakePermissionBridge bridge = FakePermissionBridge(
      initialStates: const <AppPermissionKind, PermissionGrantState>{
        AppPermissionKind.camera: PermissionGrantState.permanentlyDenied,
      },
    );
    final OnboardingService service = OnboardingService(
      settingsRepository: settingsRepo,
      permissionBridge: bridge,
    );

    final PermissionGrantState state = await service.ensureCameraPermission(
      onRationale:
          (PermissionStepSpec spec, PermissionGrantState current) async {
            expect(spec.kind, AppPermissionKind.camera);
            expect(current, PermissionGrantState.permanentlyDenied);
            return true;
          },
    );

    expect(state, PermissionGrantState.permanentlyDenied);
    expect(bridge.appSettingsOpenCount, 1);
    expect(bridge.requestLog, isEmpty);
  });

  test('온보딩 완료 상태는 settings 테이블에 영속화된다', () async {
    final OnboardingService service = OnboardingService(
      settingsRepository: settingsRepo,
      permissionBridge: FakePermissionBridge(),
    );

    expect(await service.isOnboardingCompleted(), isFalse);
    await service.completeOnboarding();
    expect(await service.isOnboardingCompleted(), isTrue);

    await service.resetOnboardingForDemo();
    expect(await service.isOnboardingCompleted(), isFalse);
  });
}

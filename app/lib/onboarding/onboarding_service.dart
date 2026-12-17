import '../data/repositories/settings_repository.dart';
import 'onboarding_models.dart';
import 'permission_channel.dart';

/// 권한 요청 전 사용자에게 설명 UI를 보여주고 진행 여부를 묻는 콜백.
///
/// `true`를 반환하면 실제 시스템 권한 요청을 실행하고, `false`면 해당 단계를 건너뛴다.
typedef PermissionRationalePrompt = Future<bool> Function(
  PermissionStepSpec spec,
  PermissionGrantState currentState,
);

/// S10 권한 온보딩(G7) 비즈니스 로직 서비스.
///
/// - 첫 실행 소개 완료 상태(`onboarding_completed`) 관리
/// - 필요한 시점에 권한을 하나씩 요청(탐험 ON: 정밀 위치 -> 신체 활동 -> 알림 / 핀 촬영: 카메라)
/// - 삼성 절전 예외 안내 표시 여부(`samsung_battery_guide_shown`) 관리
class OnboardingService {
  const OnboardingService({
    required this.settingsRepository,
    required this.permissionBridge,
  });

  final SettingsRepository settingsRepository;
  final PermissionBridge permissionBridge;

  Future<bool> isOnboardingCompleted() {
    return settingsRepository.isOnboardingCompleted();
  }

  Future<void> completeOnboarding() {
    return settingsRepository.setOnboardingCompleted(true);
  }

  Future<void> resetOnboardingForDemo() async {
    await settingsRepository.setOnboardingCompleted(false);
    await settingsRepository.setBool(
      AppSettingKeys.samsungBatteryGuideShown,
      false,
    );
  }

  Future<bool> isSamsungBatteryGuideShown() {
    return settingsRepository.getBool(AppSettingKeys.samsungBatteryGuideShown);
  }

  Future<void> markSamsungBatteryGuideShown() {
    return settingsRepository.setBool(
      AppSettingKeys.samsungBatteryGuideShown,
      true,
    );
  }

  Future<PermissionOverviewSnapshot> loadOverview() async {
    final Map<AppPermissionKind, PermissionGrantState> states =
        await permissionBridge.checkAllPermissions();
    final bool ignoringBattery = await permissionBridge
        .isIgnoringBatteryOptimizations();
    final String manufacturer = await permissionBridge.getDeviceManufacturer();
    final bool completed = await isOnboardingCompleted();
    final bool batteryGuideShown = await isSamsungBatteryGuideShown();

    return PermissionOverviewSnapshot(
      states: states,
      ignoringBatteryOptimizations: ignoringBattery,
      manufacturer: manufacturer,
      onboardingCompleted: completed,
      samsungBatteryGuideShown: batteryGuideShown,
    );
  }

  /// 단일 권한을 시점별로 확인·요청한다.
  Future<PermissionGrantState> ensurePermission(
    AppPermissionKind kind, {
    PermissionRationalePrompt? onRationale,
  }) async {
    final PermissionGrantState current = await permissionBridge.checkPermission(
      kind,
    );
    if (current.isGranted) {
      return current;
    }

    if (onRationale != null) {
      final bool proceed = await onRationale(
        PermissionStepSpec.of(kind),
        current,
      );
      if (!proceed) {
        return current;
      }
    }

    if (current == PermissionGrantState.permanentlyDenied) {
      await permissionBridge.openAppSettings();
      return permissionBridge.checkPermission(kind);
    }

    return permissionBridge.requestPermission(kind);
  }

  /// 탐험 ON 시점에 정밀 위치 -> 신체 활동 -> 알림을 하나씩 순서대로 요청한다.
  ///
  /// - 정밀 위치가 허용되지 않으면 나머지 권한을 묻지 않고 즉시 중단한다.
  /// - 신체 활동·알림은 선택 안내 후 요청하며 거부해도 탐험 자체는 차단하지 않는다.
  /// - 정밀 위치 확보 후 절전 예외가 꺼져 있고 아직 안내를 본 적 없으면 삼성 절전 안내 플래그를 켠다.
  Future<ExplorationPermissionResult> ensureExplorationPermissions({
    PermissionRationalePrompt? onRationale,
  }) async {
    final Map<AppPermissionKind, PermissionGrantState> results =
        <AppPermissionKind, PermissionGrantState>{};

    for (final AppPermissionKind kind in AppPermissionKind.explorationOrder) {
      final PermissionGrantState state = await ensurePermission(
        kind,
        onRationale: onRationale,
      );
      results[kind] = state;

      if (kind == AppPermissionKind.preciseLocation && !state.isGranted) {
        return ExplorationPermissionResult(
          canStartTracking: false,
          finalStates:
              Map<AppPermissionKind, PermissionGrantState>.unmodifiable(
                results,
              ),
          shouldShowBatteryGuide: false,
          stoppedAt: AppPermissionKind.preciseLocation,
        );
      }
    }

    final bool shouldShowBatteryGuide = await shouldPromptSamsungBatteryGuide();
    return ExplorationPermissionResult(
      canStartTracking: true,
      finalStates: Map<AppPermissionKind, PermissionGrantState>.unmodifiable(
        results,
      ),
      shouldShowBatteryGuide: shouldShowBatteryGuide,
    );
  }

  /// 보물 핀 카메라 촬영 시점에 카메라 권한만 요청한다.
  Future<PermissionGrantState> ensureCameraPermission({
    PermissionRationalePrompt? onRationale,
  }) {
    return ensurePermission(AppPermissionKind.camera, onRationale: onRationale);
  }

  /// 삼성 기기(또는 절전 예외 미설정)에서 아직 안내를 보지 않았는지 판정한다.
  Future<bool> shouldPromptSamsungBatteryGuide() async {
    final bool alreadyShown = await isSamsungBatteryGuideShown();
    if (alreadyShown) {
      return false;
    }
    final bool ignoring = await permissionBridge
        .isIgnoringBatteryOptimizations();
    return !ignoring;
  }

  Future<void> openBatteryOptimizationSettings() {
    return permissionBridge.openBatteryOptimizationSettings();
  }

  Future<void> openAppSettings() {
    return permissionBridge.openAppSettings();
  }
}

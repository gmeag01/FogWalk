/// S10 권한 온보딩(G7)에서 시점별로 요청하는 권한 4종.
///
/// 설계 3장 제약: 백그라운드 위치 권한(ACCESS_BACKGROUND_LOCATION)은 절대 포함하지 않는다.
enum AppPermissionKind {
  preciseLocation('preciseLocation'),
  activityRecognition('activityRecognition'),
  notifications('notifications'),
  camera('camera');

  const AppPermissionKind(this.channelKey);

  final String channelKey;

  /// 탐험 ON 시 순서대로 하나씩 요청하는 권한 목록 (정밀 위치 -> 신체 활동 -> 알림).
  static const List<AppPermissionKind> explorationOrder = <AppPermissionKind>[
    AppPermissionKind.preciseLocation,
    AppPermissionKind.activityRecognition,
    AppPermissionKind.notifications,
  ];
}

/// 런타임 권한 상태.
enum PermissionGrantState {
  granted,
  denied,
  permanentlyDenied,
  approximateOnly;

  bool get isGranted => this == PermissionGrantState.granted;

  static PermissionGrantState fromChannelValue(String? raw) {
    return switch (raw) {
      'granted' => PermissionGrantState.granted,
      'permanentlyDenied' => PermissionGrantState.permanentlyDenied,
      'approximateOnly' => PermissionGrantState.approximateOnly,
      _ => PermissionGrantState.denied,
    };
  }
}

/// 권한별 사용자 안내 메타데이터(설명 시트·권한 허브 공통).
final class PermissionStepSpec {
  const PermissionStepSpec({
    required this.kind,
    required this.title,
    required this.triggerContext,
    required this.rationale,
    required this.requiredForFeature,
    required this.deniedImpact,
  });

  final AppPermissionKind kind;
  final String title;
  final String triggerContext;
  final String rationale;
  final bool requiredForFeature;
  final String deniedImpact;

  static PermissionStepSpec of(AppPermissionKind kind) {
    return switch (kind) {
      AppPermissionKind.preciseLocation => const PermissionStepSpec(
        kind: AppPermissionKind.preciseLocation,
        title: '정밀 위치',
        triggerContext: '탐험 ON · 내 위치 핀 저장 시',
        rationale:
            '걸어간 골목의 H3 칸(약 150m)을 정확히 해금하기 위해 정밀 위치 권한이 필요합니다. '
            '항상 허용(백그라운드) 권한은 요청하지 않으며, 탐험 ON 상태에서만 측정합니다.',
        requiredForFeature: true,
        deniedImpact: '정밀 위치가 없으면 탐험 기록과 안개 해금을 시작할 수 없습니다.',
      ),
      AppPermissionKind.activityRecognition => const PermissionStepSpec(
        kind: AppPermissionKind.activityRecognition,
        title: '신체 활동 (걸음 감지)',
        triggerContext: '탐험 ON 시 (정밀 위치 다음)',
        rationale:
            '실제 도보 이동만 안개를 걷어내고 차량·지하철 이동은 지나친 칸으로 구분하기 위해 '
            '걸음 수와 활동 인식 신호를 사용합니다.',
        requiredForFeature: false,
        deniedImpact: '허용하지 않으면 걸음 신호 기반 도보 판정 정확도가 떨어질 수 있습니다.',
      ),
      AppPermissionKind.notifications => const PermissionStepSpec(
        kind: AppPermissionKind.notifications,
        title: '알림',
        triggerContext: '탐험 ON 시 (신체 활동 다음)',
        rationale:
            '화면을 끄고 걸을 때도 포그라운드 위치 측정이 안정적으로 유지되도록 '
            '상단 상태바에 탐험 진행 알림을 표시합니다.',
        requiredForFeature: false,
        deniedImpact: '알림을 끄면 탐험 중 상태 확인이 어렵고 시스템이 서비스를 조기 종료할 수 있습니다.',
      ),
      AppPermissionKind.camera => const PermissionStepSpec(
        kind: AppPermissionKind.camera,
        title: '카메라',
        triggerContext: '보물 핀에서 카메라 촬영 시',
        rationale: '발견한 장소의 사진을 찍어 보물 핀과 다이어리에 남기기 위해 카메라 권한이 필요합니다.',
        requiredForFeature: true,
        deniedImpact: '카메라 권한이 없으면 갤러리에서 사진을 선택하거나 사진 없이 핀을 저장할 수 있습니다.',
      ),
    };
  }
}

/// 권한 4종과 삼성 절전 예외 상태를 묶은 스냅샷.
final class PermissionOverviewSnapshot {
  const PermissionOverviewSnapshot({
    required this.states,
    required this.ignoringBatteryOptimizations,
    required this.manufacturer,
    required this.onboardingCompleted,
    required this.samsungBatteryGuideShown,
  });

  final Map<AppPermissionKind, PermissionGrantState> states;
  final bool ignoringBatteryOptimizations;
  final String manufacturer;
  final bool onboardingCompleted;
  final bool samsungBatteryGuideShown;

  PermissionGrantState stateOf(AppPermissionKind kind) =>
      states[kind] ?? PermissionGrantState.denied;

  bool get isSamsungDevice => manufacturer.toLowerCase().contains('samsung');

  bool get canStartExploration =>
      stateOf(AppPermissionKind.preciseLocation).isGranted;
}

/// 탐험 시작 시점 순차 권한 요청 결과.
final class ExplorationPermissionResult {
  const ExplorationPermissionResult({
    required this.canStartTracking,
    required this.finalStates,
    required this.shouldShowBatteryGuide,
    this.stoppedAt,
  });

  /// 정밀 위치 권한이 확보되어 포그라운드 탐험을 시작할 수 있는지 여부.
  final bool canStartTracking;

  /// 각 단계 완료 후 권한 상태 스냅샷.
  final Map<AppPermissionKind, PermissionGrantState> finalStates;

  /// 삼성 절전 예외 안내를 띄워야 하는지 여부.
  final bool shouldShowBatteryGuide;

  /// 필수 권한 미충족 등으로 중단된 권한(정상이면 null).
  final AppPermissionKind? stoppedAt;
}

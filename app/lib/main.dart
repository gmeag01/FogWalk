import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'app_dependencies.dart';
import 'conquest/conquest_models.dart';
import 'conquest/widgets/conquest_level_up_banner.dart';
import 'conquest/widgets/current_dong_conquest_banner.dart';
import 'conquest/widgets/regions_screen.dart';
import 'data/database/app_database.dart';
import 'data/models/data_source_mode.dart';
import 'flavor.dart';
import 'fog/fog.dart';
import 'home/map_sheet.dart';
import 'home/settings_screen.dart';
import 'location/demo_exploration_runner.dart';
import 'location/demo_passive_simulator.dart';
import 'location/exploration_notification.dart';
import 'location/fog_location_channel.dart';
import 'location/location_source.dart';
import 'location/passive_exploration_monitor.dart';
import 'location/real_exploration_runner.dart';
import 'account/widgets/confirm_sheet.dart';
import 'onboarding/onboarding_models.dart';
import 'onboarding/widgets/onboarding_intro_screen.dart';
import 'onboarding/widgets/permission_rationale_sheet.dart';
import 'onboarding/widgets/samsung_battery_guide_sheet.dart';
import 'pins/naver_map_launcher.dart';
import 'pins/widgets/diary_screen.dart';
import 'pins/widgets/pin_adjust_screen.dart';
import 'pins/widgets/pin_editor_sheet.dart';
import 'sessions/session_recorder.dart' show LatLng;
import 'sessions/widgets/session_summary_screen.dart';
import 'theme/app_icons.dart';
import 'theme/app_theme.dart';
import 'theme/app_tokens.dart';
import 'theme/fold_constrained_layout.dart';
import 'unlock/model.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // PoC 4 & 설계 5-10: 전 화면 세로 고정
  await SystemChrome.setPreferredOrientations(const <DeviceOrientation>[
    DeviceOrientation.portraitUp,
  ]);
  await NaverMapBootstrap.initialize();
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(const <String>[
      'Barlow Condensed',
    ], await rootBundle.loadString('assets/fonts/BarlowCondensed-OFL.txt'));
  });
  final AppDependencies deps = await AppDependencies.initializeLocal();
  final bool onboardingCompleted = await deps.onboardingService
      .isOnboardingCompleted();
  runApp(
    FogExplorerApp(
      dependencies: deps,
      initialOnboardingCompleted: onboardingCompleted,
    ),
  );
}

class FogExplorerApp extends StatefulWidget {
  const FogExplorerApp({
    super.key,
    required this.dependencies,
    this.initialOnboardingCompleted = true,
    this.realLocationSourceFactory,
  });

  final AppDependencies dependencies;
  final bool initialOnboardingCompleted;
  final LocationSource Function()? realLocationSourceFactory;

  @override
  State<FogExplorerApp> createState() => _FogExplorerAppState();
}

class _FogExplorerAppState extends State<FogExplorerApp> {
  late bool _onboardingCompleted;

  @override
  void initState() {
    super.initState();
    _onboardingCompleted = widget.initialOnboardingCompleted;
  }

  Future<void> _completeOnboarding() async {
    await widget.dependencies.onboardingService.completeOnboarding();
    if (!mounted) return;
    setState(() => _onboardingCompleted = true);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '안개 탐험 지도',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      builder: (context, child) {
        // 앱 바가 없는 지도와 요약 화면에서도 상태 표시줄 글자를 어둡게 한다
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: SystemUiOverlayStyle.dark,
          child: child ?? const SizedBox.shrink(),
        );
      },
      home: _onboardingCompleted
          ? FogExplorerHomeShell(
              dependencies: widget.dependencies,
              realLocationSourceFactory: widget.realLocationSourceFactory,
            )
          : OnboardingIntroScreen(onCompleted: _completeOnboarding),
    );
  }
}

/// 와이어프레임 `04 지도 · 시작 전 (#ready)` ↔ `01 지도 · 팀 명세 (#map)` 메인 셸.
class FogExplorerHomeShell extends StatefulWidget {
  const FogExplorerHomeShell({
    super.key,
    required this.dependencies,
    this.realLocationSourceFactory,
  });

  final AppDependencies dependencies;
  final LocationSource Function()? realLocationSourceFactory;

  @override
  State<FogExplorerHomeShell> createState() => _FogExplorerHomeShellState();
}

class _FogExplorerHomeShellState extends State<FogExplorerHomeShell>
    with WidgetsBindingObserver {
  final FogMapController _fogMapController = FogMapController();
  late final ExplorationNotification _notification = ExplorationNotification(
    onPause: _pauseExploration,
    onResume: _resumeExploration,
    onStop: () {
      if (_isExploring) unawaited(_stopExploration());
    },
  );

  /// 최근 앱에서 화면만 닫으면 false. 탐험은 이어지고 지도는 다시 열 때 새로 만든다.
  bool _hasActivity = true;

  DataSourceMode _sourceMode = isDemoBuild
      ? DataSourceMode.demo
      : DataSourceMode.real;

  bool _isExploring = false;
  bool _isSaving = false;
  bool _showDevTools = false;
  int _sessionNewCells = 0;

  DemoExplorationRunner? _demoRunner;
  RealExplorationRunner? _realRunner;
  late final PassiveExplorationMonitor _passiveMonitor =
      PassiveExplorationMonitor(
        dependencies: widget.dependencies,
        onSpotsChanged: () {
          if (mounted) setState(() {});
        },
      );
  late final DemoPassiveSimulator _demoPassiveSimulator = DemoPassiveSimulator(
    onDiscovered: _handleDemoPassiveDiscovered,
  );
  bool _showDemoRecommendations = false;
  bool _followDemoCamera = true;
  bool _followRealCamera = true;
  DateTime? _lastCameraMoveAt;
  DateTime? _lastHudRefreshAt;
  int _lastRecordedUnlockedCount = 0;

  MotionMode? get _activeMotionMode =>
      _demoRunner?.motionMode ?? _realRunner?.motionMode;

  Set<({double lat, double lng})> get _activePendingPoints {
    final DemoExplorationRunner? demo = _demoRunner;
    if (demo != null) return demo.pendingPoints;
    final RealExplorationRunner? real = _realRunner;
    if (real != null) return real.pendingPoints;
    return const <({double lat, double lng})>{};
  }

  // 샘플 시뮬레이션 기준 위치 (성수2가3동)
  double _currentLat = 37.5446;
  double _currentLng = 127.0557;
  int _simStepCounter = 0;

  DongConquestProgress? _currentDongProgress;
  late Stream<int> _newCellsToday = _watchNewCellsToday();

  // 상태·예외 화면 #22(권한 거부)·EXP-6(걸음 권한 거부)
  bool _locationPermissionDenied = false;
  bool _activityPermissionDenied = false;

  // 상태·예외 화면 #24(핀 위치 직접 옮기기, PIN-3)
  int? _lastLiveLocationWallMs;
  bool _isResolvingPinLocation = false;

  // 상태·예외 화면 #23(정복률 단계 돌파 배너)
  bool _isForeground = true;
  final Map<String, ConquestBadgeTier> _knownDongTiers =
      <String, ConquestBadgeTier>{};
  ConquestLevelUpEvent? _activeLevelUp;
  ConquestLevelUpEvent? _pendingLevelUp;
  Timer? _levelUpTimer;
  double? _levelUpAnimateFromRate;
  int _levelUpAnimationToken = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadModeAndStats();
    unawaited(widget.dependencies.backupService.retryPending());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _isForeground = state == AppLifecycleState.resumed;
    if (state == AppLifecycleState.detached) {
      // 네이버 지도는 닫힌 화면에 묶여 있어 다시 쓸 수 없다. 지도가 있는 화면을 걷어 낸다
      Navigator.of(context).popUntil((Route<void> route) => route.isFirst);
      setState(() => _hasActivity = false);
      WidgetsBinding.instance.scheduleForcedFrame();
    } else if (state == AppLifecycleState.resumed) {
      if (!_hasActivity) {
        setState(() => _hasActivity = true);
        unawaited(_refreshConquestHud());
        unawaited(widget.dependencies.backupService.retryPending());
      }
      unawaited(_recheckPermissionsAfterResume());
      final ConquestLevelUpEvent? pending = _pendingLevelUp;
      if (pending != null) {
        _pendingLevelUp = null;
        _presentLevelUp(pending);
      }
    }
  }

  Future<void> _recheckPermissionsAfterResume() async {
    if (!_locationPermissionDenied && !_activityPermissionDenied) {
      return;
    }
    bool locationDenied = _locationPermissionDenied;
    bool activityDenied = _activityPermissionDenied;
    if (locationDenied) {
      final PermissionGrantState state = await widget
          .dependencies
          .onboardingService
          .permissionBridge
          .checkPermission(AppPermissionKind.preciseLocation);
      if (state.isGranted) {
        locationDenied = false;
      }
    }
    if (activityDenied) {
      final PermissionGrantState state = await widget
          .dependencies
          .onboardingService
          .permissionBridge
          .checkPermission(AppPermissionKind.activityRecognition);
      if (state.isGranted) {
        activityDenied = false;
      }
    }
    if (!mounted) return;
    if (locationDenied != _locationPermissionDenied ||
        activityDenied != _activityPermissionDenied) {
      final bool locationNewlyGranted =
          _locationPermissionDenied && !locationDenied;
      setState(() {
        _locationPermissionDenied = locationDenied;
        _activityPermissionDenied = activityDenied;
      });
      if (locationNewlyGranted &&
          _sourceMode == DataSourceMode.real &&
          !_isExploring) {
        unawaited(_syncInitialRealLocationIfGranted());
      }
    }
  }

  void _presentLevelUp(ConquestLevelUpEvent event) {
    _levelUpTimer?.cancel();
    unawaited(HapticFeedback.lightImpact());
    setState(() {
      _activeLevelUp = event;
      _levelUpAnimateFromRate = event.previousRatePercent;
      _levelUpAnimationToken++;
    });
    _levelUpTimer = Timer(const Duration(seconds: 4), _dismissLevelUp);
  }

  void _dismissLevelUp() {
    _levelUpTimer?.cancel();
    _levelUpTimer = null;
    if (!mounted || _activeLevelUp == null) return;
    setState(() => _activeLevelUp = null);
  }

  void _clearLevelUpState() {
    _levelUpTimer?.cancel();
    _levelUpTimer = null;
    _activeLevelUp = null;
    _pendingLevelUp = null;
    _levelUpAnimateFromRate = null;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _levelUpTimer?.cancel();
    _notification.dispose();
    final DemoExplorationRunner? demo = _demoRunner;
    _demoRunner = null;
    if (demo != null) {
      unawaited(demo.dispose());
    }
    final RealExplorationRunner? real = _realRunner;
    _realRunner = null;
    if (real != null) {
      unawaited(real.dispose());
    }
    unawaited(_passiveMonitor.dispose());
    _demoPassiveSimulator.dispose();
    _fogMapController.dispose();
    super.dispose();
  }

  Future<void> _loadModeAndStats() async {
    final bool savedDemo = await widget.dependencies.settingsRepository
        .isDemoModeEnabled();
    if (mounted) {
      setState(() {
        _sourceMode = (isDemoBuild || savedDemo)
            ? DataSourceMode.demo
            : DataSourceMode.real;
        _newCellsToday = _watchNewCellsToday();
      });
    }
    await _refreshConquestHud();
    if (_sourceMode == DataSourceMode.real) {
      unawaited(_syncInitialRealLocationIfGranted());
      unawaited(_syncPassiveMonitoringState());
    }
  }

  Future<void> _syncPassiveMonitoringState() async {
    if (!mounted || _sourceMode != DataSourceMode.real || _isExploring) {
      await _passiveMonitor.stop();
      return;
    }
    final PermissionGrantState locationState = await widget
        .dependencies
        .onboardingService
        .permissionBridge
        .checkPermission(AppPermissionKind.preciseLocation);
    if (locationState.isGranted &&
        mounted &&
        _sourceMode == DataSourceMode.real &&
        !_isExploring) {
      await _passiveMonitor.start();
    }
  }

  /// ONB-1 준수: 이미 정밀 위치 권한이 허용된 상태에서만 팝업 없이 1회 현위치를 조회해
  /// 좌표·상단 동 정복률 배너·지도 카메라를 동기화한다.
  Future<void> _syncInitialRealLocationIfGranted() async {
    if (!mounted || _sourceMode != DataSourceMode.real || _isExploring) {
      return;
    }
    final PermissionGrantState state = await widget
        .dependencies
        .onboardingService
        .permissionBridge
        .checkPermission(AppPermissionKind.preciseLocation);
    if (!state.isGranted ||
        !mounted ||
        _sourceMode != DataSourceMode.real ||
        _isExploring) {
      return;
    }
    try {
      final CurrentLocationFix? fix = await widget.dependencies.locationChannel
          .getCurrentLocation(timeoutMs: 5000);
      if (fix == null ||
          !mounted ||
          _sourceMode != DataSourceMode.real ||
          _isExploring) {
        return;
      }
      setState(() {
        _currentLat = fix.lat;
        _currentLng = fix.lng;
        _lastLiveLocationWallMs = fix.fixedAtMs;
      });
      await _refreshConquestHud();
      await _fogMapController.moveToLocation(fix.lat, fix.lng, zoom: 15.6);
    } catch (_) {
      // 초기 1회 조회 실패는 조용히 무시하고 기본 화면을 유지한다.
    }
  }

  Stream<int> _watchNewCellsToday() {
    final DataSourceMode source = _sourceMode;
    return widget.dependencies.cellRepository
        .watchUnlockedCount(source)
        .asyncMap((_) async {
          final DateTime now = DateTime.now();
          final List<VisitedCell> cells = await widget
              .dependencies
              .sessionRepository
              .getCellsFirstVisitedBetween(
                source: source.dbValue,
                fromMs: DateTime(
                  now.year,
                  now.month,
                  now.day,
                ).millisecondsSinceEpoch,
                toMs: now.millisecondsSinceEpoch,
              );
          return cells.length;
        });
  }

  Future<void> _refreshConquestHud() async {
    final DongConquestProgress? previousDong = _currentDongProgress;
    final DongConquestProgress? dong = await widget.dependencies.conquestService
        .getProgressAtPoint(
          lat: _currentLat,
          lng: _currentLng,
          source: _sourceMode,
        );
    if (!mounted) return;
    ConquestLevelUpEvent? levelUpEvent;
    if (dong != null) {
      final String key = '${_sourceMode.dbValue}:${dong.dongCode}';
      final ConquestBadgeTier? prevTier = _knownDongTiers[key];
      _knownDongTiers[key] = dong.badgeTier;
      if (prevTier != null &&
          dong.badgeTier.thresholdPercent > prevTier.thresholdPercent) {
        final double previousRate = previousDong?.dongCode == dong.dongCode
            ? previousDong!.ratePercent
            : prevTier.thresholdPercent.toDouble();
        levelUpEvent = ConquestLevelUpEvent(
          dongCode: dong.dongCode,
          dongName: dong.dongName,
          achievedTier: dong.badgeTier,
          previousRatePercent: previousRate,
          ratePercent: dong.ratePercent,
          nextMilestone: dong.nextMilestone,
        );
      }
    }
    setState(() {
      _currentDongProgress = dong;
    });
    if (levelUpEvent != null) {
      if (_isForeground) {
        _presentLevelUp(levelUpEvent);
      } else {
        _pendingLevelUp = levelUpEvent;
      }
    }
  }

  Future<void> _toggleSourceMode(DataSourceMode nextMode) async {
    // 기록은 시작할 때의 모드로 저장하므로 탐험 중에는 바꾸지 않는다
    if (_isExploring) return;
    await widget.dependencies.settingsRepository.setDemoModeEnabled(
      nextMode == DataSourceMode.demo,
    );
    _clearLevelUpState();
    setState(() {
      _sourceMode = nextMode;
      _newCellsToday = _watchNewCellsToday();
      if (nextMode != DataSourceMode.demo) {
        _showDemoRecommendations = false;
      }
    });
    await _refreshConquestHud();
    _fogMapController.refreshFog(immediate: true);
    unawaited(_syncPassiveMonitoringState());
  }

  /// 와이어프레임 `04 (#ready)` -> `[탐험 시작]`:
  /// - `DEMO` 모드: S10 데모 경로 배속 재생기 + 실제 `UnlockEngine` 구동
  /// - `REAL` 모드: `ONB-2` 권한 순차 요청 후 `#map` 진입
  Future<void> _startExploration() async {
    if (_sourceMode == DataSourceMode.demo) {
      unawaited(_passiveMonitor.stop());
      await _startDemoExploration();
      return;
    }

    final ExplorationPermissionResult result = await widget
        .dependencies
        .onboardingService
        .ensureExplorationPermissions(
          onRationale: (spec, currentState) {
            return showPermissionRationaleSheet(
              context,
              spec: spec,
              currentState: currentState,
            );
          },
        );
    if (!mounted) return;

    if (!result.canStartTracking) {
      setState(() => _locationPermissionDenied = true);
      return;
    }

    final bool activityGranted =
        result.finalStates[AppPermissionKind.activityRecognition]?.isGranted ??
        true;
    setState(() {
      _locationPermissionDenied = false;
      _activityPermissionDenied = !activityGranted;
    });

    if (result.shouldShowBatteryGuide) {
      await showSamsungBatteryGuideSheet(
        context,
        onOpenBatterySettings: widget
            .dependencies
            .onboardingService
            .openBatteryOptimizationSettings,
        onDismissed:
            widget.dependencies.onboardingService.markSamsungBatteryGuideShown,
      );
    }

    if (!mounted) return;
    unawaited(_passiveMonitor.stop());
    await _startRealExploration();
  }

  Future<void> _startRealExploration() async {
    await _disposeRealRunner();
    _lastCameraMoveAt = null;
    _lastHudRefreshAt = null;

    final RealExplorationRunner runner = RealExplorationRunner(
      dependencies: widget.dependencies,
      locationSourceOverride: widget.realLocationSourceFactory?.call(),
      onStateChanged: () {
        if (!mounted) return;
        _syncNotification();
        setState(() {});
      },
      onCellsChanged: () {
        if (!mounted) return;
        final DateTime now = DateTime.now();
        if (_lastHudRefreshAt == null ||
            now.difference(_lastHudRefreshAt!).inMilliseconds >= 600) {
          _lastHudRefreshAt = now;
          unawaited(_refreshConquestHud());
        }
        _fogMapController.refreshFog();
      },
      onLocationUpdated: (LocationSample sample) {
        if (!mounted) return;
        _currentLat = sample.lat;
        _currentLng = sample.lng;
        final DateTime now = DateTime.now();
        _lastLiveLocationWallMs = now.millisecondsSinceEpoch;
        if (_followRealCamera &&
            (_lastCameraMoveAt == null ||
                now.difference(_lastCameraMoveAt!).inMilliseconds >= 1000)) {
          _lastCameraMoveAt = now;
          unawaited(_fogMapController.moveToLocation(sample.lat, sample.lng));
        }
        if (_lastHudRefreshAt == null ||
            now.difference(_lastHudRefreshAt!).inMilliseconds >= 3000) {
          _lastHudRefreshAt = now;
          unawaited(_refreshConquestHud());
        }
      },
      onVehicleStopPrompt: () {
        if (!mounted) return;
        _notification.showVehicleStopPrompt();
      },
      onAutoStopped: (String? sessionId) {
        unawaited(_handleAutoStopped(sessionId));
      },
    );

    _realRunner = runner;
    setState(() {
      _isExploring = true;
      _sessionNewCells = 0;
      _followRealCamera = true;
    });
    try {
      await runner.start();
    } catch (_) {
      await _disposeRealRunner();
      if (!mounted) return;
      setState(() {
        _isExploring = false;
        _sessionNewCells = 0;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('위치 추적을 시작하지 못했습니다. 위치 서비스와 권한을 확인한 뒤 다시 시도해 주세요.'),
        ),
      );
      return;
    }
  }

  WalkProgress? _currentDisplayProgress() {
    final WalkProgress? rec = widget.dependencies.sessionRecorder.progress;
    final RealExplorationRunner? real = _realRunner;
    if (real == null) return rec;
    final WalkProgress live = real.displayProgress;
    return WalkProgress(
      math.max(rec?.meters ?? 0, live.meters),
      math.max(rec?.durationMs ?? 0, live.durationMs),
      math.max(rec?.steps ?? 0, live.steps),
      live.tMs,
    );
  }

  /// 탐험 중이면 알림의 요약을 바꾸고, 아니면 알림을 지운다.
  void _syncNotification() {
    final DemoExplorationRunner? demo = _demoRunner;
    final RealExplorationRunner? real = _realRunner;
    if (!(demo?.isRunning ?? real?.isRunning ?? false)) {
      _notification.clear();
      return;
    }
    _notification.update(
      explorationNotice(
        mode: _activeMotionMode,
        pendingCells: _activePendingPoints.length,
        newCells: demo?.sessionUnlockedCount ?? real?.sessionUnlockedCount ?? 0,
        progress: _currentDisplayProgress(),
        paused: _isPaused,
      ),
      demo: demo != null,
    );
  }

  bool get _isPaused => _demoRunner?.isPaused ?? _realRunner?.isPaused ?? false;

  void _pauseExploration() {
    _demoRunner?.pause();
    _realRunner?.pause();
  }

  void _resumeExploration() {
    _demoRunner?.resume();
    unawaited(_realRunner?.resume());
  }

  Future<void> _disposeRealRunner() async {
    final RealExplorationRunner? runner = _realRunner;
    _realRunner = null;
    if (runner != null) {
      await runner.dispose();
    }
  }

  Future<void> _handleAutoStopped(String? sessionId) async {
    await _disposeRealRunner();
    _notification.clear();
    if (!mounted) return;
    setState(() {
      _isExploring = false;
      _sessionNewCells = 0;
    });
    await _refreshConquestHud();
    _fogMapController.refreshFog(immediate: true);
    if (sessionId != null) {
      unawaited(widget.dependencies.backupService.autoBackup());
    }
    if (!mounted || sessionId == null || !_hasActivity) return;
    await _openSessionSummary(sessionId);
  }

  /// [bearing]을 주면 지도 방향도 함께 바꾼다(0이면 북쪽이 위).
  Future<void> _moveToMyLocation({double? bearing}) async {
    _followRealCamera = true;
    _followDemoCamera = true;
    if (_sourceMode == DataSourceMode.real && !_isExploring) {
      final PermissionGrantState permissionState = await widget
          .dependencies
          .onboardingService
          .permissionBridge
          .checkPermission(AppPermissionKind.preciseLocation);
      if (!mounted) return;
      if (!permissionState.isGranted) {
        setState(() => _locationPermissionDenied = true);
        if (bearing == null) {
          _showLocationPermissionRequiredSnackBar(permissionState);
        }
        return;
      }
      try {
        final CurrentLocationFix? fix = await widget
            .dependencies
            .locationChannel
            .getCurrentLocation(timeoutMs: 5000);
        if (!mounted) return;
        if (fix == null) {
          _showLocationFetchFailedSnackBar();
          return;
        }
        setState(() {
          _locationPermissionDenied = false;
          _currentLat = fix.lat;
          _currentLng = fix.lng;
          _lastLiveLocationWallMs = fix.fixedAtMs;
        });
        await _refreshConquestHud();
      } on MissingPluginException {
        // 네이티브 채널이 없는 위젯 테스트 환경에서는 현재 좌표로 이동한다.
      } on PlatformException {
        if (!mounted) return;
        _showLocationFetchFailedSnackBar();
        return;
      } on TimeoutException {
        if (!mounted) return;
        _showLocationFetchFailedSnackBar();
        return;
      } catch (_) {
        if (!mounted) return;
        _showLocationFetchFailedSnackBar();
        return;
      }
    }
    await _fogMapController.moveToLocation(
      _currentLat,
      _currentLng,
      zoom: 15.6,
      bearing: bearing,
    );
  }

  void _showLocationPermissionRequiredSnackBar(
    PermissionGrantState currentState,
  ) {
    final bool permanentlyDenied =
        currentState == PermissionGrantState.permanentlyDenied;
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: const Text('내 위치를 보려면 정밀 위치 권한이 필요합니다.'),
        action: SnackBarAction(
          label: permanentlyDenied ? '설정 열기' : '권한 허용',
          onPressed: () {
            unawaited(
              _requestLocationPermissionForMyLocation(permanentlyDenied),
            );
          },
        ),
      ),
    );
  }

  Future<void> _requestLocationPermissionForMyLocation(
    bool permanentlyDenied,
  ) async {
    if (permanentlyDenied) {
      await widget.dependencies.onboardingService.openAppSettings();
      return;
    }
    final PermissionGrantState next = await widget
        .dependencies
        .onboardingService
        .ensurePermission(
          AppPermissionKind.preciseLocation,
          onRationale: (spec, currentState) {
            return showPermissionRationaleSheet(
              context,
              spec: spec,
              currentState: currentState,
            );
          },
        );
    if (!mounted) return;
    if (next.isGranted) {
      setState(() => _locationPermissionDenied = false);
      await _moveToMyLocation();
    }
  }

  void _showLocationFetchFailedSnackBar() {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      const SnackBar(
        content: Text('현재 위치를 가져오지 못했습니다. GPS 상태를 확인한 뒤 다시 시도해 주세요.'),
      ),
    );
  }

  Future<void> _startDemoExploration() async {
    // 거부해도 데모는 그대로 돌고 알림만 안 보인다
    await widget.dependencies.onboardingService.ensurePermission(
      AppPermissionKind.notifications,
    );
    if (!mounted) return;
    await _disposeDemoRunner();
    _lastRecordedUnlockedCount = 0;
    _lastCameraMoveAt = null;
    _lastHudRefreshAt = null;

    final DemoExplorationRunner runner = DemoExplorationRunner(
      dependencies: widget.dependencies,
      initialSpeedMultiplier: 20.0,
      onStateChanged: () {
        if (!mounted) return;
        final DemoExplorationRunner? active = _demoRunner;
        if (active == null) return;
        final bool unlockedIncreased =
            active.sessionUnlockedCount != _lastRecordedUnlockedCount;
        if (unlockedIncreased) {
          _lastRecordedUnlockedCount = active.sessionUnlockedCount;
          final DateTime now = DateTime.now();
          if (_lastHudRefreshAt == null ||
              now.difference(_lastHudRefreshAt!).inMilliseconds >= 600) {
            _lastHudRefreshAt = now;
            unawaited(_refreshConquestHud());
          }
          _fogMapController.refreshFog();
        }
        _syncNotification();
        setState(() {});
      },
      onLocationUpdated: (double lat, double lng) {
        if (!mounted) return;
        _currentLat = lat;
        _currentLng = lng;
        if (_followDemoCamera) {
          final DateTime now = DateTime.now();
          if (_lastCameraMoveAt == null ||
              now.difference(_lastCameraMoveAt!).inMilliseconds >= 700) {
            _lastCameraMoveAt = now;
            unawaited(_fogMapController.moveToLocation(lat, lng));
          }
        }
      },
      onSessionCompleted: (String? sessionId) {
        unawaited(_handleDemoCompleted(sessionId));
      },
    );

    _demoRunner = runner;
    setState(() {
      _isExploring = true;
      _sessionNewCells = 0;
      _followDemoCamera = true;
      _currentLat = 37.5446;
      _currentLng = 127.0557;
    });

    await _fogMapController.moveToLocation(37.5446, 127.0557, zoom: 15.6);
    await runner.start();
  }

  Future<void> _handleDemoCompleted(String? sessionId) async {
    await _disposeDemoRunner();
    if (!mounted) return;
    setState(() {
      _isExploring = false;
      _sessionNewCells = 0;
      _activityPermissionDenied = false;
    });
    await _refreshConquestHud();
    _fogMapController.refreshFog(immediate: true);
    if (!mounted || sessionId == null) return;
    await _openSessionSummary(sessionId);
  }

  Future<void> _disposeDemoRunner() async {
    final DemoExplorationRunner? runner = _demoRunner;
    _demoRunner = null;
    if (runner != null) {
      await runner.dispose();
    }
  }

  void _cycleDemoSpeed() {
    final DemoExplorationRunner? runner = _demoRunner;
    if (runner == null) return;
    final double current = runner.speedMultiplier;
    final double next = current < 15.0 ? 20.0 : (current < 30.0 ? 40.0 : 10.0);
    runner.setSpeed(next);
  }

  Future<void> _openSessionSummary(String sessionId) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SessionSummaryScreen(
          sessionId: sessionId,
          sessionRepository: widget.dependencies.sessionRepository,
          conquestAssetDb: widget.dependencies.conquestAssetDb,
          pinService: widget.dependencies.pinService,
        ),
      ),
    );
  }

  /// 와이어프레임 `01 (#map)` -> 끝내기 길게 누르기: 기록 저장 후 `06 (#summary)`로 이동.
  Future<void> _stopExploration() async {
    if (_isSaving) return;
    setState(() => _isSaving = true);
    try {
      await _finishExploration();
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  /// 길게 누르기 어려운 사람은 스크린 리더나 스위치로 눌러 확인 시트에서 끝낸다.
  Future<void> _confirmStopExploration() async {
    final Object? confirmed = await showConfirmSheet(
      context,
      ConfirmSheet(
        title: '탐험을 끝낼까요?',
        body: '걸은 기록을 저장하고 요약을 보여 드려요.',
        action: '끝내기',
        busyLabel: '끝내는 중',
        onConfirm: () async {},
      ),
    );
    if (confirmed == true && mounted) await _stopExploration();
  }

  Future<void> _finishExploration() async {
    final String? savedId;
    try {
      final DemoExplorationRunner? demoRunner = _demoRunner;
      final RealExplorationRunner? realRunner = _realRunner;
      if (demoRunner != null && demoRunner.isRunning) {
        savedId = await demoRunner.stopAndFinish(saveSession: true);
        await _disposeDemoRunner();
      } else if (realRunner != null && realRunner.isRunning) {
        savedId = await realRunner.stopAndFinish(saveSession: true);
        await _disposeRealRunner();
      } else {
        savedId = await widget.dependencies.sessionRecorder.finish(
          endedAtMs: DateTime.now().millisecondsSinceEpoch,
        );
      }
    } catch (_) {
      if (!mounted) return;
      // 바로 앞에 뜬 길게 누르기 안내에 가려지지 않게 한다
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('탐험 기록을 저장하지 못했어요. 끝내기를 다시 길게 눌러 주세요.')),
        );
      return;
    }
    // BAK-1. 요약 화면을 기다리게 하지 않는다. 데모 기록은 백업에 들어가지 않으니 올리지 않는다
    if (_sourceMode == DataSourceMode.real) {
      unawaited(widget.dependencies.backupService.autoBackup());
    }
    if (!mounted) return;
    _syncNotification();
    setState(() {
      _isExploring = false;
      _sessionNewCells = 0;
      _activityPermissionDenied = false;
    });
    await _refreshConquestHud();
    _fogMapController.refreshFog(immediate: true);
    unawaited(_syncPassiveMonitoringState());
    if (!mounted || savedId == null) return;
    // 요약 화면을 닫을 때까지 저장 중으로 남지 않게 기다리지 않는다
    unawaited(_openSessionSummary(savedId));
  }

  ({double lat, double lng}) _simulatedPointForStep(int step) {
    return (
      lat: 37.5446 + (step % 4) * 0.0012,
      lng: 127.0557 + (step ~/ 4) * 0.0014,
    );
  }

  Future<void> _simulateWalkUnlock() async {
    final ({double lat, double lng}) point = _simulatedPointForStep(
      _simStepCounter,
    );
    final double lat = point.lat;
    final double lng = point.lng;
    _simStepCounter++;

    final int cell10 = widget.dependencies.cellResolver.cellAt(lat, lng, 10);
    await widget.dependencies.conquestService.recordUnlockedCell(
      cellRes10: cell10,
      firstAtMs: DateTime.now().millisecondsSinceEpoch,
      source: _sourceMode,
      centerLat: lat,
      centerLng: lng,
    );
    setState(() {
      _currentLat = lat;
      _currentLng = lng;
      if (_isExploring) {
        _sessionNewCells++;
      }
    });
    if (_isExploring) _recordSimulatedWalk(lat, lng);
    await _refreshConquestHud();
    _fogMapController.refreshFog();
    await _fogMapController.moveToLocation(lat, lng);
  }

  /// 플러그인과 해금 엔진이 연결되기 전까지 테스트 버튼 한 번을 145m 도보로 기록한다.
  void _recordSimulatedWalk(double lat, double lng) {
    final int nowMs = DateTime.now().millisecondsSinceEpoch;
    widget.dependencies.sessionRecorder
      ..onUnlockEvent(ModeChanged(MotionMode.walking, nowMs))
      ..onLocation(LocationSample(tMs: nowMs, lat: lat, lng: lng, accuracyM: 5))
      ..onUnlockEvent(
        WalkProgress(
          _sessionNewCells * 145.0,
          _sessionNewCells * 110000,
          _sessionNewCells * 190,
          nowMs,
        ),
      );
  }

  Future<void> _resetDemoData() async {
    final DemoExplorationRunner? runner = _demoRunner;
    if (runner != null) {
      if (runner.isRunning) {
        await runner.stopAndFinish(saveSession: false);
      }
      await _disposeDemoRunner();
      if (mounted) {
        setState(() {
          _isExploring = false;
          _sessionNewCells = 0;
        });
      }
    }
    await widget.dependencies.demoDataManager.resetAllDemoData();
    _demoPassiveSimulator.reset();
    if (mounted) {
      setState(() => _showDemoRecommendations = false);
    }
    _clearLevelUpState();
    _knownDongTiers.removeWhere(
      (String key, _) => key.startsWith('${DataSourceMode.demo.dbValue}:'),
    );
    await _refreshConquestHud();
    _fogMapController.refreshFog(immediate: true);
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('데모 데이터(칸·핀·기록)를 초기화했습니다.')));
  }

  void _handleDemoPassiveDiscovered(DemoPassiveDiscoveryEvent event) {
    if (!mounted) return;
    setState(() {});
    unawaited(
      _fogMapController.moveToLocation(
        event.spot.lat,
        event.spot.lng,
        zoom: 15.2,
      ),
    );
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 4),
          persist: false,
          content: Text('${event.notificationTitle} ${event.notificationBody}'),
          action: _isExploring
              ? null
              : SnackBarAction(
                  label: '탐험 시작',
                  onPressed: () => unawaited(_startExploration()),
                ),
        ),
      );
  }

  void _triggerDemoPassiveDiscovery() {
    final DemoPassiveDiscoveryEvent? event = _demoPassiveSimulator
        .triggerNextDiscovery();
    if (event == null) {
      _demoPassiveSimulator.reset();
      _demoPassiveSimulator.triggerNextDiscovery();
    }
  }

  void _toggleDemoRecommendations() {
    final bool next = !_showDemoRecommendations;
    setState(() => _showDemoRecommendations = next);
    if (next) {
      unawaited(
        _fogMapController.moveToLocation(37.5458, 127.0525, zoom: 14.6),
      );
    }
  }

  Future<void> _openWalkDirections({
    required double lat,
    required double lng,
    String? name,
  }) async {
    bool opened = false;
    try {
      opened = await NaverMapLauncher.openWalkDirections(
        destLat: lat,
        destLng: lng,
        destName: name,
      );
    } catch (_) {
      opened = false;
    }
    if (!opened && mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('네이버 지도 길찾기를 열지 못했습니다.')));
    }
  }

  void _onDiscoverySpotTapped(FogDiscoverySpot spot) {
    unawaited(_presentDiscoverySpotSheet(spot));
  }

  Future<void> _presentDiscoverySpotSheet(FogDiscoverySpot spot) async {
    _fogMapController.setSelectedDiscoverySpotId(spot.id);
    try {
      await showDiscoverySpotSheet(
        context,
        spot: spot,
        isExploring: _isExploring,
        onStartExploration: _isExploring
            ? null
            : () => unawaited(_startExploration()),
        onNavigate: () => unawaited(
          _openWalkDirections(
            lat: spot.lat,
            lng: spot.lng,
            name: spot.captionText,
          ),
        ),
        onRemoveSpot: _sourceMode == DataSourceMode.demo
            ? () {
                _demoPassiveSimulator.removeDiscoveredSpot(spot.id);
                if (mounted) setState(() {});
              }
            : null,
      );
    } finally {
      if (mounted) {
        _fogMapController.setSelectedDiscoverySpotId(null);
      }
    }
  }

  void _onRecommendedSpotTapped(FogRecommendedSpot spot) {
    unawaited(
      showRecommendedSpotSheet(
        context,
        spot: spot,
        onMoveHere: () => unawaited(
          _fogMapController.moveToLocation(spot.lat, spot.lng, zoom: 16.0),
        ),
        onNavigate: () => unawaited(
          _openWalkDirections(
            lat: spot.lat,
            lng: spot.lng,
            name: spot.captionText,
          ),
        ),
      ),
    );
  }

  Future<void> _openPinEditor({
    PinPickMethod method = PinPickMethod.myLocation,
    double? lat,
    double? lng,
    String? initialPlaceName,
  }) async {
    if (_isResolvingPinLocation) {
      return;
    }

    double targetLat = lat ?? _currentLat;
    double targetLng = lng ?? _currentLng;
    final LocationSample? liveFix = _realRunner?.latestLocation;
    double? pinAccuracyM = method == PinPickMethod.myLocation
        ? (liveFix?.accuracyM ?? 8.5)
        : null;
    int? pinFixedAtMs = method == PinPickMethod.myLocation
        ? DateTime.now().millisecondsSinceEpoch
        : null;
    bool? pinAdjusted = method == PinPickMethod.myLocation ? false : null;

    // PIN-3 & 상태·예외 화면 #24: REAL 내 위치 핀은 최근 10초·30m 이하 위치 우선,
    // 없으면 최대 15초 측정 후 실패 시 오차 원(최대 100m) 내 직접 옮기기 화면을 연다.
    if (method == PinPickMethod.myLocation &&
        _sourceMode == DataSourceMode.real &&
        lat == null &&
        lng == null) {
      final int nowMs = DateTime.now().millisecondsSinceEpoch;
      final bool hasFreshLiveFix =
          liveFix != null &&
          _lastLiveLocationWallMs != null &&
          nowMs - _lastLiveLocationWallMs! <= 10000;

      if (hasFreshLiveFix) {
        if (liveFix.isMock) {
          _showMockLocationBlockedSnackBar();
          return;
        }
        if (liveFix.accuracyM <= 30.0) {
          targetLat = liveFix.lat;
          targetLng = liveFix.lng;
          pinAccuracyM = liveFix.accuracyM;
          pinFixedAtMs = _lastLiveLocationWallMs;
          pinAdjusted = false;
        } else {
          final ({
            double lat,
            double lng,
            double? accuracyM,
            int fixedAtMs,
            bool adjusted,
          })?
          resolved = await _resolvePinLocationViaFixOrAdjust(liveFix);
          if (resolved == null || !mounted) return;
          targetLat = resolved.lat;
          targetLng = resolved.lng;
          pinAccuracyM = resolved.accuracyM;
          pinFixedAtMs = resolved.fixedAtMs;
          pinAdjusted = resolved.adjusted;
        }
      } else {
        final ({
          double lat,
          double lng,
          double? accuracyM,
          int fixedAtMs,
          bool adjusted,
        })?
        resolved = await _resolvePinLocationViaFixOrAdjust(liveFix);
        if (resolved == null || !mounted) return;
        targetLat = resolved.lat;
        targetLng = resolved.lng;
        pinAccuracyM = resolved.accuracyM;
        pinFixedAtMs = resolved.fixedAtMs;
        pinAdjusted = resolved.adjusted;
      }
    }

    final int targetCell10 = widget.dependencies.cellResolver.cellAt(
      targetLat,
      targetLng,
      10,
    );
    final String? resolvedDongName =
        widget.dependencies.conquestAssetDb
            .findDongForCell(
              cellRes10: targetCell10,
              centerLat: targetLat,
              centerLng: targetLng,
            )
            ?.name ??
        _currentDongProgress?.dongName;

    final bool? saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.ink,
      builder: (_) => PinEditorSheet(
        pinService: widget.dependencies.pinService,
        onboardingService: widget.dependencies.onboardingService,
        source: _sourceMode,
        pickMethod: method,
        lat: targetLat,
        lng: targetLng,
        dongName: resolvedDongName,
        initialPlaceName: initialPlaceName,
        accuracyM: pinAccuracyM,
        fixedAtMs: pinFixedAtMs,
        adjusted: pinAdjusted,
      ),
    );
    if (saved == true && mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('보물 핀이 저장되었습니다.')));
    }
  }

  void _showMockLocationBlockedSnackBar() {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('가짜 위치에서는 핀을 저장할 수 없어요.')));
  }

  Future<
    ({double lat, double lng, double? accuracyM, int fixedAtMs, bool adjusted})?
  >
  _resolvePinLocationViaFixOrAdjust(LocationSample? liveFix) async {
    setState(() => _isResolvingPinLocation = true);
    CurrentLocationFix? fix;
    try {
      fix = await widget.dependencies.locationChannel.getCurrentLocation(
        timeoutMs: 15000,
      );
    } catch (_) {
      fix = null;
    } finally {
      if (mounted) {
        setState(() => _isResolvingPinLocation = false);
      }
    }
    if (!mounted) return null;

    if (fix != null && fix.isMock) {
      _showMockLocationBlockedSnackBar();
      return null;
    }
    if (fix != null && fix.meetsPinAccuracy) {
      return (
        lat: fix.lat,
        lng: fix.lng,
        accuracyM: fix.accuracyM,
        fixedAtMs: fix.fixedAtMs,
        adjusted: false,
      );
    }

    final double anchorLat = fix?.lat ?? liveFix?.lat ?? _currentLat;
    final double anchorLng = fix?.lng ?? liveFix?.lng ?? _currentLng;
    final double radiusMeters = (fix?.accuracyM ?? liveFix?.accuracyM ?? 100.0)
        .clamp(30.0, 100.0)
        .toDouble();

    final PinAdjustResult? adjusted = await Navigator.of(context)
        .push<PinAdjustResult>(
          MaterialPageRoute<PinAdjustResult>(
            builder: (_) => PinAdjustScreen(
              anchorLat: anchorLat,
              anchorLng: anchorLng,
              radiusMeters: radiusMeters,
            ),
          ),
        );
    if (adjusted == null || !mounted) {
      return null;
    }
    return (
      lat: adjusted.lat,
      lng: adjusted.lng,
      accuracyM: fix?.accuracyM ?? liveFix?.accuracyM,
      fixedAtMs: fix?.fixedAtMs ?? DateTime.now().millisecondsSinceEpoch,
      adjusted: true,
    );
  }

  Future<void> _openRegions() async {
    final LatLng? target = await Navigator.of(context).push(
      MaterialPageRoute<LatLng>(
        builder: (_) => RegionsScreen(
          source: _sourceMode,
          conquestService: widget.dependencies.conquestService,
          sessionRepository: widget.dependencies.sessionRepository,
          currentDongCode: _currentDongProgress?.dongCode,
        ),
      ),
    );
    await _showDongOnMap(target);
  }

  Future<void> _openDiary({int initialTabIndex = 0}) async {
    final LatLng? target = await Navigator.of(context).push(
      MaterialPageRoute<LatLng>(
        builder: (BuildContext routeContext) => DiaryScreen(
          source: _sourceMode,
          pinService: widget.dependencies.pinService,
          conquestService: widget.dependencies.conquestService,
          sessionRepository: widget.dependencies.sessionRepository,
          onboardingService: widget.dependencies.onboardingService,
          currentDongCode: _currentDongProgress?.dongCode,
          initialTabIndex: initialTabIndex,
          onAddPinRequested: () => _openPinEditor(),
          onBackToMap: () => Navigator.of(routeContext).pop(),
        ),
      ),
    );
    await _showDongOnMap(target);
  }

  /// 정복률 목록에서 고른 동을 지도에 보여 준다. 고르지 않고 돌아왔으면 [target]이 null이다.
  Future<void> _showDongOnMap(LatLng? target) async {
    if (target != null) {
      // 탐험 중이면 내 위치를 따라가느라 곧바로 돌아오지 않게 한다. 내 위치 버튼으로 다시 켠다
      _followRealCamera = false;
      _followDemoCamera = false;
      await _fogMapController.moveToLocation(target.lat, target.lng, zoom: 14);
    }
    await _refreshConquestHud();
  }

  Future<void> _openSettings() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SettingsScreen(
          onboardingService: widget.dependencies.onboardingService,
          backupService: widget.dependencies.backupService,
          source: _sourceMode,
        ),
      ),
    );
    // 계정과 백업에서 복원했으면 칸이 늘어 있다
    await _recheckPermissionsAfterResume();
    await _refreshConquestHud();
    _fogMapController.refreshFog(immediate: true);
  }

  @override
  Widget build(BuildContext context) {
    final bool isDemo = _sourceMode == DataSourceMode.demo;

    return Scaffold(
      backgroundColor: AppColors.fog,
      // 시트 뒤까지 지도를 깔고, 시트 높이는 본문의 아래 여백(MediaQuery)으로 받는다
      extendBody: true,
      bottomNavigationBar: MapSheet(
        child: _isExploring ? _exploringPanel() : _readyPanel(),
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (_hasActivity)
            FogMapView(
              dependencies: widget.dependencies,
              sourceMode: _sourceMode,
              currentLat: _currentLat,
              currentLng: _currentLng,
              pendingPoints: _activePendingPoints,
              route: _isExploring
                  ? widget.dependencies.sessionRecorder.route
                  : const <LatLng>[],
              routeSegments: _isExploring
                  ? widget.dependencies.sessionRecorder.routeSegments
                  : const <List<LatLng>>[],
              discoverySpots: _sourceMode == DataSourceMode.demo
                  ? _demoPassiveSimulator.discoveredSpots
                  : _passiveMonitor.spots,
              showRecommendations:
                  _sourceMode == DataSourceMode.demo &&
                  _showDemoRecommendations,
              recommendedSpots: _sourceMode == DataSourceMode.demo
                  ? DemoPassiveSimulator.sampleRecommendedSpots()
                  : const <FogRecommendedSpot>[],
              controller: _fogMapController,
              onMapLongTapped: (double lat, double lng) => _openPinEditor(
                method: PinPickMethod.longPress,
                lat: lat,
                lng: lng,
              ),
              onSymbolTapped: (double lat, double lng, String placeName) =>
                  _openPinEditor(
                    method: PinPickMethod.symbol,
                    lat: lat,
                    lng: lng,
                    initialPlaceName: placeName,
                  ),
              onPinTapped: (_) => _openDiary(initialTabIndex: 1),
              onDiscoverySpotTapped: _onDiscoverySpotTapped,
              onRecommendedSpotTapped: _onRecommendedSpotTapped,
            ),

          // 걷힌 지도 위에서도 정복률이 읽히게 위쪽을 안개색으로 덮는다
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 230,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: const <double>[0, 0.55, 1],
                    colors: <Color>[
                      AppColors.fog.withValues(alpha: 0.95),
                      AppColors.fog.withValues(alpha: 0.70),
                      AppColors.fog.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
            ),
          ),
          // 폴드를 펼치면 지도는 화면 폭을 다 쓰고 위에 얹은 것만 가운데 480 안에 둔다
          Positioned.fill(
            child: FoldConstrainedLayout.overlay(
              child: Stack(
                children: [
                  Positioned(top: 0, left: 0, right: 0, child: _topHud(isDemo)),
                  if (!_isExploring)
                    Builder(
                      builder: (BuildContext context) => Positioned(
                        right: AppSpacing.md,
                        bottom:
                            MediaQuery.paddingOf(context).bottom +
                            AppSpacing.md,
                        child: MapCircleButton(
                          tooltip: '내 위치',
                          onTap: _moveToMyLocation,
                          child: const Icon(
                            AppIcons.gps,
                            color: AppColors.paper,
                            size: 21,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _topHud(bool isDemo) {
    final DongConquestProgress? dong = _currentDongProgress;
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.page,
          6,
          AppSpacing.md,
          0,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Align(
                    alignment: Alignment.topLeft,
                    child: Material(
                      type: MaterialType.transparency,
                      child: CurrentDongConquestBanner(
                        progress: dong,
                        regionLabel: dong == null
                            ? ''
                            : widget.dependencies.conquestAssetDb.regionLabel(
                                sigunguCode: dong.sigunguCode,
                                sidoCode: dong.sidoCode,
                              ),
                        isDemoMode: isDemo,
                        onTap: _openRegions,
                        animateFromRate: _levelUpAnimateFromRate,
                        animationToken: _levelUpAnimationToken,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Column(
                  children: [
                    MapCircleButton(
                      tooltip: '나침반. 북쪽을 위로 맞추고 내 위치로 이동',
                      onTap: () {
                        // 위치를 찾는 데 몇 초 걸릴 수 있어 방향부터 맞춘다
                        _fogMapController.resetNorth();
                        _moveToMyLocation(bearing: 0);
                      },
                      child: CompassNeedle(
                        bearing: _fogMapController.bearingNotifier,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    MapCircleButton(
                      tooltip: '개발용 도구',
                      onTap: () =>
                          setState(() => _showDevTools = !_showDevTools),
                      child: const Icon(
                        Icons.build_outlined,
                        color: AppColors.muted,
                        size: 19,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 240),
              transitionBuilder: (Widget child, Animation<double> animation) {
                final Animation<Offset> slide =
                    Tween<Offset>(
                      begin: const Offset(0, -0.25),
                      end: Offset.zero,
                    ).animate(
                      CurvedAnimation(
                        parent: animation,
                        curve: Curves.easeOutCubic,
                      ),
                    );
                return FadeTransition(
                  opacity: animation,
                  child: SlideTransition(position: slide, child: child),
                );
              },
              child: _activeLevelUp == null
                  ? const SizedBox.shrink()
                  : Padding(
                      key: ValueKey<int>(_levelUpAnimationToken),
                      padding: const EdgeInsets.only(top: AppSpacing.xs),
                      child: ConquestLevelUpBanner(
                        event: _activeLevelUp!,
                        onViewRegions: () {
                          _dismissLevelUp();
                          _openRegions();
                        },
                        onDismiss: _dismissLevelUp,
                      ),
                    ),
            ),
            if (_showDevTools) _devTools(isDemo),
          ],
        ),
      ),
    );
  }

  // shortcut: 시연 전까지 쓰는 검증용 버튼을 한 버튼 뒤에 모아 둔다. 배포할 때 뺄지 정한다
  Widget _devTools(bool isDemo) => Padding(
    padding: const EdgeInsets.only(top: AppSpacing.xs),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.end,
          spacing: 6,
          runSpacing: 6,
          children: [
            _FloatingMiniChip(
              label: isDemo ? 'DEMO' : 'REAL',
              color: isDemo ? AppColors.amber : AppColors.lime,
              onTap: () => _toggleSourceMode(
                isDemo ? DataSourceMode.real : DataSourceMode.demo,
              ),
            ),
            if (isDemo) ...[
              _FloatingMiniChip(
                label: 'DEMO 초기화',
                color: AppColors.amber,
                onTap: _resetDemoData,
              ),
              _FloatingMiniChip(
                label: '패시브 발견 시뮬',
                color: AppColors.aqua,
                onTap: _triggerDemoPassiveDiscovery,
              ),
              _FloatingMiniChip(
                label: _showDemoRecommendations ? '추천 보기 ON' : '추천 보기 OFF',
                color: _showDemoRecommendations
                    ? AppColors.lime
                    : AppColors.paper,
                onTap: _toggleDemoRecommendations,
              ),
            ],
            _FloatingMiniChip(
              label: '성수2가3동 도보 칸 1개 해금 테스트',
              color: AppColors.paper,
              onTap: _simulateWalkUnlock,
            ),
          ],
        ),
        if (NaverMapBootstrap.isInitialized && (kDebugMode || isDemoBuild)) ...[
          const SizedBox(height: 6),
          FogDebugHudBar(controller: _fogMapController),
        ],
      ],
    ),
  );

  /// 와이어프레임 `04 지도 · 시작 전 (#ready)` 및 `22 권한 거부 (#ready-denied)`.
  Widget _readyPanel() {
    final bool showLocationDenied =
        _sourceMode == DataSourceMode.real && _locationPermissionDenied;
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 22, 22, 0),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (showLocationDenied) ...[
            Row(
              children: [
                Container(
                  width: 24,
                  height: 24,
                  decoration: const BoxDecoration(
                    color: AppColors.amber,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.priority_high_rounded,
                    size: 16,
                    color: AppColors.onAccent,
                  ),
                ),
                const SizedBox(width: AppSpacing.xs),
                const Expanded(
                  child: Text(
                    '위치 권한이 꺼져 있어요',
                    style: TextStyle(
                      color: AppColors.paper,
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.4,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            const Text(
              '탐험하려면 정밀 위치가 필요해요.',
              style: TextStyle(color: AppColors.muted, fontSize: 14),
            ),
            const SizedBox(height: 18),
            FilledButton(
              onPressed: widget.dependencies.onboardingService.openAppSettings,
              child: const Text('설정 열기'),
            ),
          ] else ...[
            const Text(
              '탐험을 시작할까요?',
              style: TextStyle(
                color: AppColors.paper,
                fontSize: 24,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.4,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              '탐험을 시작하면 걸음과 위치를 확인해요.',
              style: TextStyle(color: AppColors.muted, fontSize: 14),
            ),
            const SizedBox(height: 18),
            FilledButton(
              onPressed: _startExploration,
              child: const Text('탐험 시작'),
            ),
          ],
          const SizedBox(height: 14),
          const Divider(),
          Row(
            children: [
              Expanded(
                child: _SheetTab(
                  icon: AppIcons.diary,
                  label: '다이어리',
                  onTap: () => _openDiary(initialTabIndex: 0),
                ),
              ),
              Expanded(
                child: _SheetTab(
                  icon: Icons.hexagon_outlined,
                  label: '지역 정복률',
                  onTap: _openRegions,
                ),
              ),
              Expanded(
                child: ValueListenableBuilder<bool>(
                  valueListenable:
                      widget.dependencies.backupService.needsBackup,
                  builder: (_, needsBackup, _) => _SheetTab(
                    icon: Icons.settings_outlined,
                    label: '설정',
                    badgeLabel: needsBackup ? '백업 필요' : null,
                    onTap: _openSettings,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// 와이어프레임 `01 지도 · 팀 명세 (#map)`.
  Widget _exploringPanel() {
    final DemoExplorationRunner? demo = _demoRunner;
    return StreamBuilder<int>(
      stream: _newCellsToday,
      builder: (BuildContext context, AsyncSnapshot<int> newCells) =>
          ValueListenableBuilder<bool>(
            valueListenable: widget.dependencies.backupService.needsBackup,
            builder: (_, bool needsBackup, _) => ExploringPanel(
              mode: _activeMotionMode,
              pendingCells: _activePendingPoints.length,
              newCellsToday: newCells.data ?? 0,
              progress: _currentDisplayProgress(),
              saving: _isSaving,
              onAddPin: () => _openPinEditor(method: PinPickMethod.myLocation),
              onPause: _pauseExploration,
              onEnd: _stopExploration,
              onEndByAssistiveTech: _confirmStopExploration,
              onMyLocation: _moveToMyLocation,
              onResume: _isPaused ? _resumeExploration : null,
              activityPermissionDenied:
                  _sourceMode == DataSourceMode.real &&
                  _activityPermissionDenied,
              onOpenPermissionSettings:
                  widget.dependencies.onboardingService.openAppSettings,
              pinLoading: _isResolvingPinLocation,
              onOpenDiary: () => _openDiary(initialTabIndex: 0),
              onOpenRegions: _openRegions,
              onOpenSettings: _openSettings,
              needsBackup: needsBackup,
              playbackBar: demo == null
                  ? null
                  : _DemoPlaybackBar(
                      runner: demo,
                      followCamera: _followDemoCamera,
                      onTogglePause: () =>
                          demo.isPaused ? demo.resume() : demo.pause(),
                      onCycleSpeed: _cycleDemoSpeed,
                      onToggleFollowCamera: () => setState(
                        () => _followDemoCamera = !_followDemoCamera,
                      ),
                    ),
            ),
          ),
    );
  }
}

class _SheetTab extends StatelessWidget {
  const _SheetTab({
    required this.icon,
    required this.label,
    required this.onTap,
    this.badgeLabel,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  /// 있으면 점을 찍고, 화면 읽기 도구에는 이 글자로 알린다.
  final String? badgeLabel;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.sm),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Semantics(
          hint: badgeLabel,
          child: Column(
            children: [
              Badge(
                isLabelVisible: badgeLabel != null,
                backgroundColor: AppColors.amber,
                child: Icon(icon, size: 22, color: AppColors.muted),
              ),
              const SizedBox(height: 4),
              Text(
                label,
                maxLines: 1,
                style: const TextStyle(color: AppColors.muted, fontSize: 12),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FloatingMiniChip extends StatelessWidget {
  const _FloatingMiniChip({
    required this.label,
    required this.color,
    required this.onTap,
  });

  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.panel.withValues(alpha: 0.95),
      borderRadius: BorderRadius.circular(AppRadius.pill),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.pill),
            border: Border.all(color: color.withValues(alpha: 0.65)),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}

/// 권한 온보딩 · 설정 서브 화면.
/// S10 데모 모드 전용 배속 재생 컨트롤 바 (`DEMO` 탐험 중에만 표시).
class _DemoPlaybackBar extends StatelessWidget {
  const _DemoPlaybackBar({
    required this.runner,
    required this.followCamera,
    required this.onTogglePause,
    required this.onCycleSpeed,
    required this.onToggleFollowCamera,
  });

  final DemoExplorationRunner runner;
  final bool followCamera;
  final VoidCallback onTogglePause;
  final VoidCallback onCycleSpeed;
  final VoidCallback onToggleFollowCamera;

  @override
  Widget build(BuildContext context) {
    final String speedLabel = '${runner.speedMultiplier.round()}x';
    final int progressPercent = (runner.progress * 100).round().clamp(0, 100);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.panel,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(color: AppColors.edge),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              _FloatingMiniChip(
                label: runner.isPaused ? '재개' : '일시정지',
                color: runner.isPaused ? AppColors.lime : AppColors.amber,
                onTap: onTogglePause,
              ),
              const SizedBox(width: 6),
              _FloatingMiniChip(
                label: speedLabel,
                color: AppColors.aqua,
                onTap: onCycleSpeed,
              ),
              const SizedBox(width: 6),
              _FloatingMiniChip(
                label: followCamera ? '따라가기 ON' : '따라가기',
                color: followCamera ? AppColors.lime : AppColors.muted,
                onTap: onToggleFollowCamera,
              ),
              const Spacer(),
              Text(
                '해금 ${runner.sessionUnlockedCount} · 지나침 ${runner.sessionPassedCount}',
                style: const TextStyle(
                  color: AppColors.muted,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                  child: LinearProgressIndicator(
                    value: runner.progress,
                    minHeight: 5,
                    backgroundColor: AppColors.raised,
                    valueColor: const AlwaysStoppedAnimation<Color>(
                      AppColors.amber,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '$progressPercent%',
                style: const TextStyle(
                  color: AppColors.paper,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

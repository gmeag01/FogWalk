import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'account/widgets/account_screen.dart';
import 'app_dependencies.dart';
import 'conquest/conquest_models.dart';
import 'conquest/widgets/current_dong_conquest_banner.dart';
import 'conquest/widgets/regions_screen.dart';
import 'data/models/data_source_mode.dart';
import 'flavor.dart';
import 'fog/fog.dart';
import 'location/demo_exploration_runner.dart';
import 'location/fog_location_channel.dart';
import 'location/location_source.dart';
import 'location/real_exploration_runner.dart';
import 'onboarding/onboarding_models.dart';
import 'onboarding/widgets/onboarding_intro_screen.dart';
import 'onboarding/widgets/permission_onboarding_hub.dart';
import 'onboarding/widgets/permission_rationale_sheet.dart';
import 'onboarding/widgets/samsung_battery_guide_sheet.dart';
import 'pins/widgets/diary_screen.dart';
import 'pins/widgets/pin_editor_sheet.dart';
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

  void _replayOnboarding() {
    setState(() => _onboardingCompleted = false);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '안개 탐험 지도',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark,
      home: _onboardingCompleted
          ? FogExplorerHomeShell(
              dependencies: widget.dependencies,
              onReplayOnboarding: _replayOnboarding,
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
    this.onReplayOnboarding,
    this.realLocationSourceFactory,
  });

  final AppDependencies dependencies;
  final VoidCallback? onReplayOnboarding;
  final LocationSource Function()? realLocationSourceFactory;

  @override
  State<FogExplorerHomeShell> createState() => _FogExplorerHomeShellState();
}

class _FogExplorerHomeShellState extends State<FogExplorerHomeShell> {
  final FogMapController _fogMapController = FogMapController();

  DataSourceMode _sourceMode = isDemoBuild
      ? DataSourceMode.demo
      : DataSourceMode.real;

  bool _isExploring = false;
  int _sessionNewCells = 0;

  DemoExplorationRunner? _demoRunner;
  RealExplorationRunner? _realRunner;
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
  int _visitedSigunguCount = 0;

  @override
  void initState() {
    super.initState();
    _loadModeAndStats();
    unawaited(widget.dependencies.backupService.retryPending());
  }

  @override
  void dispose() {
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
      });
    }
    await _refreshConquestHud();
  }

  Future<void> _refreshConquestHud() async {
    final DongConquestProgress? dong = await widget.dependencies.conquestService
        .getProgressAtPoint(
          lat: _currentLat,
          lng: _currentLng,
          source: _sourceMode,
        );
    final ConquestSummary summary = await widget.dependencies.conquestService
        .getConquestSummary(_sourceMode);
    if (!mounted) return;
    setState(() {
      _currentDongProgress = dong;
      _visitedSigunguCount = summary.visitedSigunguCount;
    });
  }

  Future<void> _toggleSourceMode(DataSourceMode nextMode) async {
    // 기록은 시작할 때의 모드로 저장하므로 탐험 중에는 바꾸지 않는다
    if (_isExploring) return;
    await widget.dependencies.settingsRepository.setDemoModeEnabled(
      nextMode == DataSourceMode.demo,
    );
    setState(() => _sourceMode = nextMode);
    await _refreshConquestHud();
    _fogMapController.refreshFog(immediate: true);
  }

  /// 와이어프레임 `04 (#ready)` -> `[탐험 ON]`:
  /// - `DEMO` 모드: S10 데모 경로 배속 재생기 + 실제 `UnlockEngine` 구동
  /// - `REAL` 모드: `ONB-2` 권한 순차 요청 후 `#map` 진입
  Future<void> _startExploration() async {
    if (_sourceMode == DataSourceMode.demo) {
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
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('정밀 위치 권한이 필요합니다. 권한을 허용한 뒤 탐험을 시작해 주세요.'),
        ),
      );
      return;
    }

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

  Future<void> _disposeRealRunner() async {
    final RealExplorationRunner? runner = _realRunner;
    _realRunner = null;
    if (runner != null) {
      await runner.dispose();
    }
  }

  Future<void> _moveToMyLocation() async {
    if (_sourceMode == DataSourceMode.real && !_isExploring) {
      try {
        final CurrentLocationFix? fix = await widget
            .dependencies
            .locationChannel
            .getCurrentLocation(timeoutMs: 5000);
        if (fix != null && mounted) {
          setState(() {
            _currentLat = fix.lat;
            _currentLng = fix.lng;
          });
          await _refreshConquestHud();
        }
      } catch (_) {
        // 네이티브 채널 미지원 환경(테스트 등)에서는 현재 좌표로 이동한다.
      }
    }
    await _fogMapController.moveToLocation(
      _currentLat,
      _currentLng,
      zoom: 15.6,
    );
  }

  Future<void> _startDemoExploration() async {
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
        builder: (BuildContext routeContext) => SessionSummaryScreen(
          sessionId: sessionId,
          sessionRepository: widget.dependencies.sessionRepository,
          conquestAssetDb: widget.dependencies.conquestAssetDb,
          onOpenDiary: () {
            Navigator.of(routeContext).pop();
            _openDiary();
          },
        ),
      ),
    );
  }

  /// 와이어프레임 `01 (#map)` -> `[탐험 OFF]`: 기록 저장 후 `06 (#summary)`로 이동.
  Future<void> _stopExploration() async {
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
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('탐험 기록을 저장하지 못했습니다. 탐험 OFF를 다시 눌러 주세요.')),
      );
      return;
    }
    // BAK-1. 요약 화면을 기다리게 하지 않는다. 데모 기록은 백업에 들어가지 않으니 올리지 않는다
    if (_sourceMode == DataSourceMode.real) {
      unawaited(widget.dependencies.backupService.autoBackup());
    }
    if (!mounted) return;
    setState(() {
      _isExploring = false;
      _sessionNewCells = 0;
    });
    await _refreshConquestHud();
    _fogMapController.refreshFog(immediate: true);
    if (!mounted || savedId == null) return;
    await _openSessionSummary(savedId);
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
    await _refreshConquestHud();
    _fogMapController.refreshFog(immediate: true);
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('데모 데이터(칸·핀·기록)를 초기화했습니다.')));
  }

  Future<void> _openPinEditor({
    PinPickMethod method = PinPickMethod.myLocation,
    double? lat,
    double? lng,
    String? initialPlaceName,
  }) async {
    final double targetLat = lat ?? _currentLat;
    final double targetLng = lng ?? _currentLng;
    final LocationSample? liveFix = _realRunner?.latestLocation;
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
        dongName: _currentDongProgress?.dongName,
        initialPlaceName: initialPlaceName,
        accuracyM: method == PinPickMethod.myLocation
            ? (liveFix?.accuracyM ?? 8.5)
            : null,
        fixedAtMs: method == PinPickMethod.myLocation
            ? DateTime.now().millisecondsSinceEpoch
            : null,
        adjusted: method == PinPickMethod.myLocation ? false : null,
      ),
    );
    if (saved == true && mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('보물 핀이 저장되었습니다.')));
    }
  }

  Future<void> _openRegions() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => RegionsScreen(
          source: _sourceMode,
          conquestService: widget.dependencies.conquestService,
        ),
      ),
    );
    await _refreshConquestHud();
  }

  Future<void> _openDiary({int initialTabIndex = 0}) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (BuildContext routeContext) => DiaryScreen(
          source: _sourceMode,
          pinService: widget.dependencies.pinService,
          conquestService: widget.dependencies.conquestService,
          sessionRepository: widget.dependencies.sessionRepository,
          onboardingService: widget.dependencies.onboardingService,
          initialTabIndex: initialTabIndex,
          showHeader: true,
          onAddPinRequested: () => _openPinEditor(),
          onBackToMap: () => Navigator.of(routeContext).pop(),
        ),
      ),
    );
    await _refreshConquestHud();
  }

  Future<void> _openAccount() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AccountScreen(
          backupService: widget.dependencies.backupService,
          source: _sourceMode,
        ),
      ),
    );
    // 복원했으면 칸이 늘어 있다
    await _refreshConquestHud();
    _fogMapController.refreshFog(immediate: true);
  }

  Future<void> _openPermissionsAndPoc() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (BuildContext routeContext) => _PermissionsAndPocScreen(
          dependencies: widget.dependencies,
          onReplayOnboarding: () {
            Navigator.of(routeContext).pop();
            widget.onReplayOnboarding?.call();
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool isDemo = _sourceMode == DataSourceMode.demo;

    return Scaffold(
      backgroundColor: AppColors.fogDark,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // 1) 배경: 네이버 지도 + 무플리커링 역안개 렌더러 (A파트)
          Positioned.fill(
            child: FogMapView(
              dependencies: widget.dependencies,
              sourceMode: _sourceMode,
              currentLat: _currentLat,
              currentLng: _currentLng,
              pendingPoints: _activePendingPoints,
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
            ),
          ),

          // 2~4) 오버레이(해금 테스트 필, 상단 HUD, 우측 버튼, 하단 독)만 480dp 가운데 정렬
          //      배경색·테두리가 없는 overlay 생성자를 써서 지도 터치를 막지 않는다.
          Positioned.fill(
            child: FoldConstrainedLayout.overlay(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  // C파트 검증용 도보 1칸 해금 트리거 필 (지도 중앙을 가리지 않도록 좌하단 배치)
                  Positioned(
                    left: 16,
                    bottom: 224,
                    child: Material(
                      color: AppColors.ink.withValues(alpha: 0.92),
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                      child: InkWell(
                        onTap: _simulateWalkUnlock,
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(AppRadius.pill),
                            border: Border.all(color: AppColors.edge),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                AppIcons.walk,
                                size: 15,
                                color: AppColors.lime,
                              ),
                              SizedBox(width: 6),
                              Text(
                                '성수2가3동 도보 칸 1개 해금 테스트',
                                style: TextStyle(
                                  color: AppColors.paper,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),

                  // 2) 상단 플로팅 정복률 HUD 카드 (좌우 16pt 여백, rx 23)
                  Positioned(
                    top: 0,
                    left: 16,
                    right: 16,
                    child: SafeArea(
                      bottom: false,
                      child: Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            CurrentDongConquestBanner(
                              progress: _currentDongProgress,
                              visitedSigunguCount: _visitedSigunguCount,
                              isDemoMode: isDemo,
                              onTap: _openRegions,
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                if (_isExploring)
                                  IgnorePointer(
                                    child: Builder(
                                      builder: (BuildContext context) {
                                        final MotionMode? mode =
                                            _activeMotionMode;
                                        final int pendingCount =
                                            _activePendingPoints.length;
                                        final (String label, Color color)
                                        badge = mode == null
                                            ? ('위치 확인 중', AppColors.amber)
                                            : switch (mode) {
                                                MotionMode.vehicle => (
                                                  '차량 이동 · 잠금',
                                                  AppColors.aqua,
                                                ),
                                                MotionMode.still => (
                                                  '정지',
                                                  AppColors.muted,
                                                ),
                                                MotionMode.walking
                                                    when pendingCount > 0 =>
                                                  (
                                                    '해금 확인 중 ($pendingCount칸)',
                                                    AppColors.amber,
                                                  ),
                                                MotionMode.walking => (
                                                  '도보 탐험 중',
                                                  AppColors.lime,
                                                ),
                                                MotionMode.unknown => (
                                                  '위치 확인 중',
                                                  AppColors.amber,
                                                ),
                                              };
                                        return Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 12,
                                            vertical: 5,
                                          ),
                                          decoration: BoxDecoration(
                                            color: AppColors.ink.withValues(
                                              alpha: 0.92,
                                            ),
                                            borderRadius: BorderRadius.circular(
                                              AppRadius.pill,
                                            ),
                                            border: Border.all(
                                              color: badge.$2.withValues(
                                                alpha: 0.7,
                                              ),
                                            ),
                                          ),
                                          child: Text(
                                            badge.$1,
                                            style: TextStyle(
                                              color: badge.$2,
                                              fontSize: 12,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        );
                                      },
                                    ),
                                  ),
                                const Spacer(),
                                if (isDemo) ...[
                                  _FloatingMiniChip(
                                    label: 'DEMO 초기화',
                                    color: AppColors.amber,
                                    onTap: _resetDemoData,
                                  ),
                                  const SizedBox(width: 6),
                                ],
                                _FloatingMiniChip(
                                  label: isDemo ? 'DEMO' : 'REAL',
                                  color: isDemo
                                      ? AppColors.amber
                                      : AppColors.lime,
                                  onTap: () => _toggleSourceMode(
                                    isDemo
                                        ? DataSourceMode.real
                                        : DataSourceMode.demo,
                                  ),
                                ),
                              ],
                            ),
                            if (NaverMapBootstrap.isInitialized &&
                                (kDebugMode || isDemoBuild)) ...[
                              const SizedBox(height: 6),
                              FogDebugHudBar(controller: _fogMapController),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),

                  // 3) 우측 원형 버튼 2종 (48×48, rx 24, ink / edge 1px)
                  Positioned(
                    right: 16,
                    bottom: 214,
                    child: Column(
                      children: [
                        _MapCircleButton(
                          tooltip: '나침반(북쪽 정렬)',
                          onTap: () {
                            _fogMapController.resetNorth();
                            _refreshConquestHud();
                          },
                          child: const Icon(
                            Icons.explore_rounded,
                            color: AppColors.red,
                            size: 22,
                          ),
                        ),
                        const SizedBox(height: 8),
                        _MapCircleButton(
                          tooltip: '내 위치',
                          onTap: _moveToMyLocation,
                          child: const Icon(
                            AppIcons.gps,
                            color: AppColors.lime,
                            size: 20,
                          ),
                        ),
                      ],
                    ),
                  ),

                  // 4) 하단 컨트롤 독 (358×176, rx 25, ink / edge 1px)
                  Positioned(
                    left: 16,
                    right: 16,
                    bottom: 14,
                    child: SafeArea(
                      top: false,
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                        decoration: BoxDecoration(
                          color: AppColors.ink,
                          borderRadius: BorderRadius.circular(AppRadius.xl),
                          border: Border.all(color: AppColors.edge, width: 1),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (!_isExploring) ...[
                              // 와이어프레임 `04 지도 · 시작 전 (#ready)`
                              const Text(
                                '탐험을 시작할까요?',
                                style: TextStyle(
                                  color: AppColors.paper,
                                  fontSize: 21,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 4),
                              const Text(
                                '탐험을 시작하면 걸음과 위치를 확인해요.',
                                style: TextStyle(
                                  color: AppColors.muted,
                                  fontSize: 15,
                                ),
                              ),
                              const SizedBox(height: 14),
                              FilledButton(
                                onPressed: _startExploration,
                                child: const Text('탐험 ON'),
                              ),
                            ] else ...[
                              // 와이어프레임 `01 지도 · 팀 명세 (#map)`
                              Row(
                                children: [
                                  Container(
                                    width: 10,
                                    height: 10,
                                    decoration: BoxDecoration(
                                      color:
                                          _activeMotionMode ==
                                              MotionMode.vehicle
                                          ? AppColors.aqua
                                          : AppColors.lime,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    _activeMotionMode == MotionMode.vehicle
                                        ? '차량 이동 (잠금)'
                                        : '도보 기록 중',
                                    style: TextStyle(
                                      color:
                                          _activeMotionMode ==
                                              MotionMode.vehicle
                                          ? AppColors.aqua
                                          : AppColors.lime,
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const Spacer(),
                                  StreamBuilder<int>(
                                    stream: widget.dependencies.cellRepository
                                        .watchUnlockedCount(_sourceMode),
                                    builder: (context, snap) => Text(
                                      '해금 ${snap.data ?? 0}칸',
                                      style: const TextStyle(
                                        color: AppColors.paper,
                                        fontSize: 15,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              if (isDemo && _demoRunner != null) ...[
                                const SizedBox(height: 10),
                                _DemoPlaybackBar(
                                  runner: _demoRunner!,
                                  followCamera: _followDemoCamera,
                                  onTogglePause: () {
                                    if (_demoRunner!.isPaused) {
                                      _demoRunner!.resume();
                                    } else {
                                      _demoRunner!.pause();
                                    }
                                  },
                                  onCycleSpeed: _cycleDemoSpeed,
                                  onToggleFollowCamera: () {
                                    setState(
                                      () => _followDemoCamera =
                                          !_followDemoCamera,
                                    );
                                  },
                                ),
                              ],
                              const SizedBox(height: 14),
                              Row(
                                children: [
                                  Expanded(
                                    flex: 2,
                                    child: FilledButton(
                                      onPressed: _stopExploration,
                                      child: const Text('탐험 OFF'),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    flex: 1,
                                    child: OutlinedButton(
                                      onPressed: () => _openPinEditor(
                                        method: PinPickMethod.myLocation,
                                      ),
                                      style: OutlinedButton.styleFrom(
                                        backgroundColor: AppColors.raised,
                                        side: BorderSide.none,
                                      ),
                                      child: const Text('＋ 핀'),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                            const SizedBox(height: 12),
                            // 하단 3탭 텍스트 바 (와이어프레임 01)
                            Row(
                              children: [
                                Expanded(
                                  child: _DockTextTab(
                                    label: '다이어리',
                                    onTap: () => _openDiary(initialTabIndex: 0),
                                  ),
                                ),
                                Expanded(
                                  child: _DockTextTab(
                                    label: '지역 정복률',
                                    onTap: _openRegions,
                                  ),
                                ),
                                Expanded(
                                  child: ValueListenableBuilder<bool>(
                                    valueListenable: widget
                                        .dependencies
                                        .backupService
                                        .needsBackup,
                                    builder: (_, needsBackup, _) =>
                                        _DockTextTab(
                                          label: '계정·백업',
                                          badgeLabel: needsBackup
                                              ? '백업 필요'
                                              : null,
                                          onTap: _openAccount,
                                        ),
                                  ),
                                ),
                                Expanded(
                                  child: _DockTextTab(
                                    label: '권한·설정',
                                    onTap: _openPermissionsAndPoc,
                                  ),
                                ),
                              ],
                            ),
                          ],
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
}

class _DockTextTab extends StatelessWidget {
  const _DockTextTab({
    required this.label,
    required this.onTap,
    this.badgeLabel,
  });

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
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Center(
          child: Semantics(
            hint: badgeLabel,
            child: Badge(
              isLabelVisible: badgeLabel != null,
              backgroundColor: AppColors.amber,
              child: Text(
                label,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppColors.muted,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MapCircleButton extends StatelessWidget {
  const _MapCircleButton({
    required this.tooltip,
    required this.onTap,
    required this.child,
  });

  final String tooltip;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: AppColors.ink,
        shape: const CircleBorder(side: BorderSide(color: AppColors.edge)),
        child: InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: SizedBox(width: 48, height: 48, child: Center(child: child)),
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
      color: AppColors.ink.withValues(alpha: 0.92),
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
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ),
    );
  }
}

/// 권한 온보딩 · 설정 서브 화면.
class _PermissionsAndPocScreen extends StatelessWidget {
  const _PermissionsAndPocScreen({
    required this.dependencies,
    this.onReplayOnboarding,
  });

  final AppDependencies dependencies;
  final VoidCallback? onReplayOnboarding;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.ink,
      appBar: AppBar(title: const Text('권한 · 설정'), centerTitle: true),
      body: FoldConstrainedLayout(
        child: PermissionOnboardingHub(
          onboardingService: dependencies.onboardingService,
          onReplayIntroRequested: onReplayOnboarding,
        ),
      ),
    );
  }
}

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

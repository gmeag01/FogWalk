import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import 'app_dependencies.dart';
import 'conquest/conquest_models.dart';
import 'conquest/widgets/current_dong_conquest_banner.dart';
import 'conquest/widgets/regions_screen.dart';
import 'data/models/data_source_mode.dart';
import 'flavor.dart';
import 'location/fog_location_channel.dart';
import 'onboarding/onboarding_models.dart';
import 'onboarding/widgets/onboarding_intro_screen.dart';
import 'onboarding/widgets/permission_onboarding_hub.dart';
import 'onboarding/widgets/permission_rationale_sheet.dart';
import 'onboarding/widgets/samsung_battery_guide_sheet.dart';
import 'pins/widgets/diary_screen.dart';
import 'pins/widgets/pin_editor_sheet.dart';
import 'theme/app_icons.dart';
import 'theme/app_theme.dart';
import 'theme/app_tokens.dart';
import 'theme/fogwalk_mascot.dart';
import 'theme/fold_constrained_layout.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // PoC 4 & 설계 5-10: 전 화면 세로 고정
  await SystemChrome.setPreferredOrientations(const <DeviceOrientation>[
    DeviceOrientation.portraitUp,
  ]);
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
  });

  final AppDependencies dependencies;
  final bool initialOnboardingCompleted;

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
      builder: (context, child) {
        return FoldConstrainedLayout(child: child ?? const SizedBox.shrink());
      },
      home: _onboardingCompleted
          ? FogExplorerHomeShell(
              dependencies: widget.dependencies,
              onReplayOnboarding: _replayOnboarding,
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
  });

  final AppDependencies dependencies;
  final VoidCallback? onReplayOnboarding;

  @override
  State<FogExplorerHomeShell> createState() => _FogExplorerHomeShellState();
}

class _FogExplorerHomeShellState extends State<FogExplorerHomeShell> {
  static const Uuid _uuid = Uuid();

  DataSourceMode _sourceMode = isDemoBuild
      ? DataSourceMode.demo
      : DataSourceMode.real;

  bool _isExploring = false;
  int? _sessionStartedAtMs;
  int _sessionNewCells = 0;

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
    await widget.dependencies.settingsRepository.setDemoModeEnabled(
      nextMode == DataSourceMode.demo,
    );
    setState(() => _sourceMode = nextMode);
    await _refreshConquestHud();
  }

  /// 와이어프레임 `04 (#ready)` -> `[탐험 ON]`: `ONB-2` 권한 순차 요청 후 `#map` 진입.
  Future<void> _startExploration() async {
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
    setState(() {
      _isExploring = true;
      _sessionStartedAtMs = DateTime.now().millisecondsSinceEpoch;
      _sessionNewCells = 0;
    });
  }

  /// 와이어프레임 `01 (#map)` -> `[탐험 OFF]`: 세션 저장 후 `#ready` 복귀.
  Future<void> _stopExploration() async {
    final int nowMs = DateTime.now().millisecondsSinceEpoch;
    final int startedAt = _sessionStartedAtMs ?? nowMs;
    // 해금 엔진이 붙기 전이라 걸음·거리를 모른다. 지어낸 값은 DEMO에만 쓰고 REAL에는 0을 남긴다.
    final bool demo = _sourceMode == DataSourceMode.demo;

    await widget.dependencies.sessionRepository.upsertSession(
      id: _uuid.v4(),
      source: _sourceMode,
      startedAtMs: startedAt,
      endedAtMs: nowMs,
      walkDistanceM: demo
          ? (_sessionNewCells * 145.0).clamp(120.0, 99999.0)
          : 0.0,
      walkDurationS: ((nowMs - startedAt) / 1000).round(),
      steps: demo ? (_sessionNewCells * 190).clamp(150, 999999) : 0,
      newCells: _sessionNewCells,
    );

    if (!mounted) return;
    setState(() {
      _isExploring = false;
      _sessionStartedAtMs = null;
      _sessionNewCells = 0;
    });
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('탐험 기록이 다이어리에 저장되었습니다.')));
  }

  Future<void> _simulateWalkUnlock() async {
    // 가짜 좌표로 칸을 여는 테스트 버튼이라 REAL 기록에는 쓰지 않는다.
    if (_sourceMode != DataSourceMode.demo) return;
    final double lat = 37.5446 + (_simStepCounter % 4) * 0.0012;
    final double lng = 127.0557 + (_simStepCounter ~/ 4) * 0.0014;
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
    await _refreshConquestHud();
  }

  Future<void> _resetDemoData() async {
    await widget.dependencies.demoDataManager.resetAllDemoData();
    await _refreshConquestHud();
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('데모 데이터(칸·핀·기록)를 초기화했습니다.')));
  }

  Future<void> _openPinEditor({
    PinPickMethod method = PinPickMethod.myLocation,
  }) async {
    double lat = _currentLat;
    double lng = _currentLng;
    double? accuracyM;
    int? fixedAtMs;
    // REAL의 "지금 내 위치" 핀은 실제 측정값을 쓴다. DEMO만 화면의 가짜 위치를 쓴다.
    if (method == PinPickMethod.myLocation) {
      if (_sourceMode == DataSourceMode.demo) {
        accuracyM = 8.5;
        fixedAtMs = DateTime.now().millisecondsSinceEpoch;
      } else {
        final CurrentLocationFix? fix;
        try {
          fix = await widget.dependencies.locationChannel.getCurrentLocation();
        } on PlatformException catch (e) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('현재 위치를 잡지 못했습니다: ${e.message}')),
          );
          return;
        }
        if (fix == null || !mounted) return;
        lat = fix.lat;
        lng = fix.lng;
        accuracyM = fix.accuracyM;
        fixedAtMs = fix.fixedAtMs;
      }
    }
    if (!mounted) return;
    final bool? saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.ink,
      builder: (_) => PinEditorSheet(
        pinService: widget.dependencies.pinService,
        onboardingService: widget.dependencies.onboardingService,
        source: _sourceMode,
        pickMethod: method,
        lat: lat,
        lng: lng,
        dongName: _currentDongProgress?.dongName,
        accuracyM: accuracyM,
        fixedAtMs: fixedAtMs,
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
          // 1) 배경: 네이버 지도 + 역안개 자리 (와이어프레임 육각 안개 프리뷰)
          GestureDetector(
            onLongPress: () => _openPinEditor(method: PinPickMethod.longPress),
            child: CustomPaint(
              painter: _WireframeHexFogMapPainter(
                unlockedSteps: _simStepCounter,
                isExploring: _isExploring,
              ),
              child: const SizedBox.expand(),
            ),
          ),

          // 중앙 여우 탐험가 현위치 마커 + 해금 확인 중 배지(탐험 중일 때)
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_isExploring) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.ink,
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                      border: Border.all(
                        color: AppColors.amber.withValues(alpha: 0.7),
                      ),
                    ),
                    child: const Text(
                      '해금 확인 중',
                      style: TextStyle(
                        color: AppColors.amber,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                const FogWalkHeroMascot(size: 112),
                const SizedBox(height: 10),
                // C파트 테스트용 도보 1칸 해금 트리거 필 (DEMO 전용)
                if (isDemo)
                  Material(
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
              ],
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
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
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
                          color: isDemo ? AppColors.amber : AppColors.lime,
                          onTap: () => _toggleSourceMode(
                            isDemo ? DataSourceMode.real : DataSourceMode.demo,
                          ),
                        ),
                      ],
                    ),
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
                  onTap: _refreshConquestHud,
                  child: const Icon(
                    Icons.explore_rounded,
                    color: AppColors.red,
                    size: 22,
                  ),
                ),
                const SizedBox(height: 8),
                _MapCircleButton(
                  tooltip: '내 위치',
                  onTap: _simulateWalkUnlock,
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
                        style: TextStyle(color: AppColors.muted, fontSize: 15),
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
                            decoration: const BoxDecoration(
                              color: AppColors.lime,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 8),
                          const Text(
                            '도보 기록 중',
                            style: TextStyle(
                              color: AppColors.lime,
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
    );
  }
}

class _DockTextTab extends StatelessWidget {
  const _DockTextTab({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.sm),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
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
      body: PermissionOnboardingHub(
        onboardingService: dependencies.onboardingService,
        onReplayIntroRequested: onReplayOnboarding,
      ),
    );
  }
}

/// 와이어프레임(`01/04`)의 육각형 안개 배경 프리뷰 페인터 (A파트 네이버 지도 연동 전 C파트용).
class _WireframeHexFogMapPainter extends CustomPainter {
  const _WireframeHexFogMapPainter({
    required this.unlockedSteps,
    required this.isExploring,
  });

  final int unlockedSteps;
  final bool isExploring;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = AppColors.fogDark);

    const double r = 42.0;
    final double dx = r * math.sqrt(3);
    final double dy = r * 1.5;

    final Paint fillA = Paint()..color = AppColors.fogHexFill;
    final Paint fillB = Paint()..color = const Color(0xFF163043);
    final Paint stroke = Paint()
      ..color = AppColors.fogHexStroke
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;

    int row = 0;
    for (double y = -r; y < size.height + r; y += dy) {
      final double xOffset = row.isOdd ? dx / 2 : 0;
      int col = 0;
      for (double x = -dx; x < size.width + dx; x += dx) {
        final Path hex = _hexPath(Offset(x + xOffset, y), r);
        canvas.drawPath(hex, (row + col) % 3 == 0 ? fillB : fillA);
        canvas.drawPath(hex, stroke);
        col++;
      }
      row++;
    }

    // 탐험 중일 때 보류 칸(amber 테두리) 1개 표시
    if (isExploring) {
      final Offset pendingCenter = Offset(
        size.width * 0.62,
        size.height * 0.36,
      );
      final Path pendingHex = _hexPath(pendingCenter, r * 0.96);
      canvas.drawPath(
        pendingHex,
        Paint()
          ..color = AppColors.amber
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4,
      );
    }
  }

  Path _hexPath(Offset c, double r) {
    final Path p = Path();
    for (int i = 0; i < 6; i++) {
      final double angle = (math.pi / 3) * i - math.pi / 2;
      final double x = c.dx + r * math.cos(angle);
      final double y = c.dy + r * math.sin(angle);
      if (i == 0) {
        p.moveTo(x, y);
      } else {
        p.lineTo(x, y);
      }
    }
    p.close();
    return p;
  }

  @override
  bool shouldRepaint(covariant _WireframeHexFogMapPainter oldDelegate) {
    return oldDelegate.unlockedSteps != unlockedSteps ||
        oldDelegate.isExploring != isExploring;
  }
}

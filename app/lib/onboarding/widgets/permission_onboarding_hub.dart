import 'package:material_ui/material_ui.dart';

import '../../theme/app_icons.dart';
import '../../theme/app_tokens.dart';
import '../onboarding_models.dart';
import '../onboarding_service.dart';
import 'permission_rationale_sheet.dart';
import 'samsung_battery_guide_sheet.dart';

/// S10 권한 온보딩(G7) 상태 확인 및 시점별 권한 요청 관리 화면.
class PermissionOnboardingHub extends StatefulWidget {
  const PermissionOnboardingHub({
    super.key,
    required this.onboardingService,
    this.onReplayIntroRequested,
  });

  final OnboardingService onboardingService;
  final VoidCallback? onReplayIntroRequested;

  @override
  State<PermissionOnboardingHub> createState() =>
      _PermissionOnboardingHubState();
}

class _PermissionOnboardingHubState extends State<PermissionOnboardingHub> {
  PermissionOverviewSnapshot? _snapshot;
  bool _busy = false;
  String? _statusMessage;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    final PermissionOverviewSnapshot snap = await widget.onboardingService
        .loadOverview();
    if (!mounted) return;
    setState(() => _snapshot = snap);
  }

  Future<bool> _promptRationale(
    PermissionStepSpec spec,
    PermissionGrantState currentState,
  ) {
    return showPermissionRationaleSheet(
      context,
      spec: spec,
      currentState: currentState,
    );
  }

  Future<void> _runExplorationPermissionFlow() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _statusMessage = null;
    });
    try {
      final ExplorationPermissionResult result = await widget.onboardingService
          .ensureExplorationPermissions(onRationale: _promptRationale);
      if (!mounted) return;

      if (result.canStartTracking && result.shouldShowBatteryGuide) {
        await showSamsungBatteryGuideSheet(
          context,
          onOpenBatterySettings:
              widget.onboardingService.openBatteryOptimizationSettings,
          onDismissed: widget.onboardingService.markSamsungBatteryGuideShown,
        );
      }

      await _refresh();
      if (!mounted) return;
      setState(() {
        _statusMessage = result.canStartTracking
            ? '탐험 시작에 필요한 권한 확인을 마쳤습니다.'
            : '정밀 위치 권한이 허용되지 않아 탐험을 시작할 수 없습니다.';
      });
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _requestSingle(AppPermissionKind kind) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final PermissionGrantState next = await widget.onboardingService
          .ensurePermission(kind, onRationale: _promptRationale);
      await _refresh();
      if (!mounted) return;
      final PermissionStepSpec spec = PermissionStepSpec.of(kind);
      setState(() {
        _statusMessage = next.isGranted
            ? '${spec.title} 권한이 허용되었습니다.'
            : '${spec.title} 권한 상태: ${_stateLabel(next)}';
      });
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _openSamsungGuide() async {
    await showSamsungBatteryGuideSheet(
      context,
      onOpenBatterySettings:
          widget.onboardingService.openBatteryOptimizationSettings,
      onDismissed: widget.onboardingService.markSamsungBatteryGuideShown,
    );
    await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final PermissionOverviewSnapshot? snap = _snapshot;
    if (snap == null) {
      return const Center(child: CircularProgressIndicator());
    }

    return ListView(
      padding: const EdgeInsets.all(AppSpacing.md),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '시점별 권한 온보딩 (G7)',
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: AppSpacing.xxs),
                Text(
                  '필요한 시점에 권한을 하나씩 요청합니다. 백그라운드 위치 권한은 요청하지 않습니다.',
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: AppColors.textSecondary),
                ),
                const SizedBox(height: AppSpacing.md),
                FilledButton.icon(
                  onPressed: _busy ? null : _runExplorationPermissionFlow,
                  icon: const Icon(AppIcons.explore, size: 18),
                  label: const Text('탐험 시작 권한 순서대로 확인 (위치 → 걸음 → 알림)'),
                ),
                const SizedBox(height: AppSpacing.xs),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _busy ? null : _openSamsungGuide,
                        icon: const Icon(AppIcons.battery, size: 18),
                        label: const Text('삼성 절전 안내'),
                      ),
                    ),
                    if (widget.onReplayIntroRequested != null) ...[
                      const SizedBox(width: AppSpacing.xs),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _busy
                              ? null
                              : widget.onReplayIntroRequested,
                          icon: const Icon(Icons.slideshow_rounded, size: 18),
                          label: const Text('첫 소개 다시 보기'),
                        ),
                      ),
                    ],
                  ],
                ),
                if (_statusMessage != null) ...[
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    _statusMessage!,
                    style: const TextStyle(
                      color: AppColors.primary,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '권한별 현재 상태',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: AppSpacing.sm),
                for (final AppPermissionKind kind
                    in AppPermissionKind.values) ...[
                  _PermissionRow(
                    spec: PermissionStepSpec.of(kind),
                    state: snap.stateOf(kind),
                    busy: _busy,
                    onTapRequest: () => _requestSingle(kind),
                  ),
                  if (kind != AppPermissionKind.values.last)
                    const Divider(height: AppSpacing.md),
                ],
                const Divider(height: AppSpacing.md),
                Row(
                  children: [
                    const Icon(
                      AppIcons.battery,
                      size: 20,
                      color: AppColors.secondary,
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            '배터리 절전 예외',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                          Text(
                            snap.ignoringBatteryOptimizations
                                ? '제한 없음으로 설정됨'
                                : '절전 예외 미설정 (${snap.manufacturer.isEmpty ? "기기" : snap.manufacturer})',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed: _busy ? null : _openSamsungGuide,
                      child: Text(
                        snap.ignoringBatteryOptimizations ? '안내 보기' : '설정하기',
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: AppSpacing.xs),
          child: Text(
            '© OpenStreetMap contributors (ODbL), admdongkor (CC BY 4.0)',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.muted, fontSize: 12),
          ),
        ),
      ],
    );
  }

  static String _stateLabel(PermissionGrantState state) {
    return switch (state) {
      PermissionGrantState.granted => '허용됨',
      PermissionGrantState.approximateOnly => '대략적 위치만',
      PermissionGrantState.permanentlyDenied => '설정 필요',
      PermissionGrantState.denied => '미허용',
    };
  }
}

class _PermissionRow extends StatelessWidget {
  const _PermissionRow({
    required this.spec,
    required this.state,
    required this.busy,
    required this.onTapRequest,
  });

  final PermissionStepSpec spec;
  final PermissionGrantState state;
  final bool busy;
  final VoidCallback onTapRequest;

  @override
  Widget build(BuildContext context) {
    final Color statusColor = switch (state) {
      PermissionGrantState.granted => AppColors.success,
      PermissionGrantState.approximateOnly => AppColors.warning,
      PermissionGrantState.permanentlyDenied => AppColors.danger,
      PermissionGrantState.denied => AppColors.textMuted,
    };

    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    spec.title,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                    ),
                    child: Text(
                      _PermissionOnboardingHubState._stateLabel(state),
                      style: TextStyle(
                        color: statusColor,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                spec.triggerContext,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: AppColors.textSecondary),
              ),
            ],
          ),
        ),
        if (!state.isGranted)
          TextButton(
            onPressed: busy ? null : onTapRequest,
            child: Text(
              state == PermissionGrantState.permanentlyDenied ? '설정' : '요청',
            ),
          )
        else
          const Icon(Icons.check_circle_rounded, color: AppColors.success),
      ],
    );
  }
}

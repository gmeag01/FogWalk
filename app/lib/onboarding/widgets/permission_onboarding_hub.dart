import 'package:material_ui/material_ui.dart';

import '../../home/settings_row.dart';
import '../../theme/app_icons.dart';
import '../onboarding_models.dart';
import '../onboarding_service.dart';
import 'samsung_battery_guide_sheet.dart';

/// 권한별 현재 상태 목록(G7). 줄을 누르면 그 권한을 바꿀 수 있다.
class PermissionOnboardingHub extends StatefulWidget {
  const PermissionOnboardingHub({super.key, required this.onboardingService});

  final OnboardingService onboardingService;

  @override
  State<PermissionOnboardingHub> createState() =>
      _PermissionOnboardingHubState();
}

class _PermissionOnboardingHubState extends State<PermissionOnboardingHub> {
  PermissionOverviewSnapshot? _snapshot;
  bool _busy = false;

  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    // 시스템 설정에서 바꾸고 돌아오면 상태를 다시 읽는다
    _lifecycle = AppLifecycleListener(onResume: _refresh);
    _refresh();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    final PermissionOverviewSnapshot snap = await widget.onboardingService
        .loadOverview();
    if (!mounted) return;
    setState(() => _snapshot = snap);
  }

  Future<void> _change(AppPermissionKind kind) async {
    setState(() => _busy = true);
    try {
      final OnboardingService service = widget.onboardingService;
      if (_snapshot!.stateOf(kind).isGranted) {
        // 허용한 권한은 앱에서 끌 수 없다
        await service.openAppSettings();
        return;
      }
      // 여러 번 거부한 권한은 요청해도 창이 뜨지 않으므로 앱 설정을 연다
      final PermissionGrantState next = await service.ensurePermission(kind);
      if (next == PermissionGrantState.permanentlyDenied ||
          next == PermissionGrantState.approximateOnly) {
        await service.openAppSettings();
      }
      await _refresh();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openBatteryGuide() async {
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
      children: [
        for (final AppPermissionKind kind in AppPermissionKind.values)
          SettingsRow(
            icon: _iconOf(kind),
            title: PermissionStepSpec.of(kind).title,
            status: switch (snap.stateOf(kind)) {
              PermissionGrantState.granted => '허용됨',
              PermissionGrantState.approximateOnly => '대략적 위치만',
              PermissionGrantState.denied ||
              PermissionGrantState.permanentlyDenied => '허용 안 됨',
            },
            onTap: _busy ? null : () => _change(kind),
          ),
        SettingsRow(
          icon: Icons.battery_saver_outlined,
          title: '배터리 절전 예외',
          status: snap.ignoringBatteryOptimizations ? '설정됨' : '설정 안 됨',
          onTap: _busy ? null : _openBatteryGuide,
        ),
      ],
    );
  }

  static IconData _iconOf(AppPermissionKind kind) => switch (kind) {
    AppPermissionKind.preciseLocation => AppIcons.gps,
    AppPermissionKind.activityRecognition => AppIcons.walk,
    AppPermissionKind.notifications => Icons.notifications_none_rounded,
    AppPermissionKind.camera => Icons.camera_alt_outlined,
  };
}

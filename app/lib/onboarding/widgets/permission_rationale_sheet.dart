import 'package:material_ui/material_ui.dart';

import '../../theme/app_icons.dart';
import '../../theme/app_tokens.dart';
import '../onboarding_models.dart';

/// 권한 요청 전 왜 필요한지 한 번에 하나씩 설명하는 바텀시트를 띄운다.
///
/// 사용자가 진행 버튼을 누르면 `true`, 닫거나 '나중에'를 누르면 `false`를 반환한다.
Future<bool> showPermissionRationaleSheet(
  BuildContext context, {
  required PermissionStepSpec spec,
  required PermissionGrantState currentState,
}) async {
  final bool? accepted = await showModalBottomSheet<bool>(
    context: context,
    backgroundColor: AppColors.surface,
    isScrollControlled: true,
    builder: (BuildContext sheetContext) {
      return PermissionRationaleSheet(spec: spec, currentState: currentState);
    },
  );
  return accepted ?? false;
}

class PermissionRationaleSheet extends StatelessWidget {
  const PermissionRationaleSheet({
    super.key,
    required this.spec,
    required this.currentState,
  });

  final PermissionStepSpec spec;
  final PermissionGrantState currentState;

  @override
  Widget build(BuildContext context) {
    final bool isPermanent =
        currentState == PermissionGrantState.permanentlyDenied;
    final bool isApproximate =
        currentState == PermissionGrantState.approximateOnly;
    final IconData icon = switch (spec.kind) {
      AppPermissionKind.preciseLocation => AppIcons.gps,
      AppPermissionKind.activityRecognition => AppIcons.walk,
      AppPermissionKind.notifications => Icons.notifications_active_rounded,
      AppPermissionKind.camera => AppIcons.camera,
    };

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.lg,
          AppSpacing.lg,
          AppSpacing.lg,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(AppRadius.md),
                  ),
                  child: Icon(icon, color: AppColors.primary),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${spec.title} 권한 안내',
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      Text(
                        spec.triggerContext,
                        style: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(color: AppColors.textSecondary),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.xs,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color:
                        (spec.requiredForFeature
                                ? AppColors.secondary
                                : AppColors.info)
                            .withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                  ),
                  child: Text(
                    spec.requiredForFeature ? '필수' : '권장',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: spec.requiredForFeature
                          ? AppColors.secondary
                          : AppColors.info,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              spec.rationale,
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: AppColors.textPrimary, height: 1.5),
            ),
            if (isApproximate) ...[
              const SizedBox(height: AppSpacing.sm),
              _WarningBanner(
                text:
                    '현재 "대략적인 위치"만 허용되어 있습니다. '
                    '골목 단위 안개 해금을 위해 "정확한 위치"를 켜 주세요.',
              ),
            ] else if (isPermanent) ...[
              const SizedBox(height: AppSpacing.sm),
              const _WarningBanner(
                text:
                    '시스템에서 다시 묻지 않기가 선택되어 있습니다. '
                    '앱 설정 화면에서 권한을 직접 허용해 주세요.',
              ),
            ],
            const SizedBox(height: AppSpacing.xs),
            Text(
              spec.deniedImpact,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: AppColors.textMuted),
            ),
            const SizedBox(height: AppSpacing.lg),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(false),
                    child: const Text('나중에'),
                  ),
                ),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  flex: 2,
                  child: FilledButton(
                    onPressed: () => Navigator.of(context).pop(true),
                    child: Text(isPermanent ? '앱 설정 열기' : '권한 허용하기'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _WarningBanner extends StatelessWidget {
  const _WarningBanner({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.sm),
      decoration: BoxDecoration(
        color: AppColors.warning.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: AppColors.warning.withValues(alpha: 0.45)),
      ),
      child: Text(
        text,
        style: const TextStyle(
          color: AppColors.warning,
          fontSize: 12,
          height: 1.45,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

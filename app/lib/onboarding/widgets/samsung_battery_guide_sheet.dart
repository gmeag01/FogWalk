import 'package:material_ui/material_ui.dart';

import '../../theme/app_icons.dart';
import '../../theme/app_tokens.dart';

/// 설계 2-1(G7)·PoC 5: 삼성 갤럭시(One UI) 절전 예외 안내 바텀시트를 띄운다.
Future<void> showSamsungBatteryGuideSheet(
  BuildContext context, {
  required Future<void> Function() onOpenBatterySettings,
  required Future<void> Function() onDismissed,
}) async {
  await showModalBottomSheet<void>(
    context: context,
    backgroundColor: AppColors.surface,
    isScrollControlled: true,
    builder: (BuildContext sheetContext) {
      return SamsungBatteryGuideSheet(
        onOpenBatterySettings: onOpenBatterySettings,
      );
    },
  );
  await onDismissed();
}

class SamsungBatteryGuideSheet extends StatelessWidget {
  const SamsungBatteryGuideSheet({
    super.key,
    required this.onOpenBatterySettings,
  });

  final Future<void> Function() onOpenBatterySettings;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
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
                    color: AppColors.secondary.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(AppRadius.md),
                  ),
                  child: const Icon(
                    AppIcons.battery,
                    color: AppColors.secondary,
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '삼성 절전 예외 안내',
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      Text(
                        '화면을 끄고 걸어도 GPS가 끊기지 않게 설정해요',
                        style: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(color: AppColors.textSecondary),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            const _BatteryStepTile(
              stepNumber: '1',
              text: '아래 [배터리 설정 열기] 버튼을 누릅니다.',
            ),
            const SizedBox(height: AppSpacing.xs),
            const _BatteryStepTile(
              stepNumber: '2',
              text: '앱 목록에서 "안개 탐험 지도"를 선택합니다.',
            ),
            const SizedBox(height: AppSpacing.xs),
            const _BatteryStepTile(
              stepNumber: '3',
              text: '배터리 사용량을 "제한 없음"으로 변경하면 완료됩니다.',
            ),
            const SizedBox(height: AppSpacing.lg),
            FilledButton.icon(
              onPressed: () async {
                await onOpenBatterySettings();
              },
              icon: const Icon(AppIcons.battery, size: 18),
              label: const Text('배터리 설정 열기'),
            ),
            const SizedBox(height: AppSpacing.xs),
            OutlinedButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('확인했어요'),
            ),
          ],
        ),
      ),
    );
  }
}

class _BatteryStepTile extends StatelessWidget {
  const _BatteryStepTile({required this.stepNumber, required this.text});

  final String stepNumber;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: AppColors.surfaceElevated,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Container(
            width: 24,
            height: 24,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              color: AppColors.secondary,
              shape: BoxShape.circle,
            ),
            child: Text(
              stepNumber,
              style: const TextStyle(
                color: AppColors.onSecondary,
                fontSize: 12,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(text, style: Theme.of(context).textTheme.bodyMedium),
          ),
        ],
      ),
    );
  }
}

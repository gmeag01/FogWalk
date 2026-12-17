import 'package:material_ui/material_ui.dart';

import '../../theme/app_icons.dart';
import '../../theme/app_tokens.dart';
import '../conquest_models.dart';

/// 설계 5-6 & 5-10 & `FogWalk.html`(01 지도 상단 카드): 현재 행정동 정복률 배너.
///
/// - 현재 행정동 이름(21px Bold), `도보 해금 X / Y칸`, 우측 대형 라임 정복률(27px)
/// - 6px 라운드 진행바(`#38586A` -> `#C2FF75`) 및 전국 방문 시·군·구 수 요약
class CurrentDongConquestBanner extends StatelessWidget {
  const CurrentDongConquestBanner({
    super.key,
    required this.progress,
    required this.visitedSigunguCount,
    this.isDemoMode = false,
    this.onTap,
  });

  final DongConquestProgress? progress;
  final int visitedSigunguCount;
  final bool isDemoMode;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final DongConquestProgress? current = progress;
    final double rate = current?.ratePercent ?? 0.0;
    final String dongTitle = current?.dongName ?? '행정동 확인 중';
    final String cellRatio = current != null
        ? '도보 해금 ${current.unlockedReachableCells} / ${current.totalReachableCells}칸'
        : '보행 가능 칸 기준';

    return Material(
      color: AppColors.panel,
      borderRadius: BorderRadius.circular(AppRadius.banner),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.banner),
        child: Container(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            18,
            AppSpacing.lg,
            18,
          ),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.banner),
            border: Border.all(
              color: isDemoMode
                  ? AppColors.amber.withValues(alpha: 0.85)
                  : AppColors.edge,
              width: 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                dongTitle,
                                style: const TextStyle(
                                  color: AppColors.paper,
                                  fontSize: 21,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: -0.3,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (isDemoMode) ...[
                              const SizedBox(width: AppSpacing.xs),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.amber.withValues(
                                    alpha: 0.18,
                                  ),
                                  borderRadius: BorderRadius.circular(
                                    AppRadius.pill,
                                  ),
                                ),
                                child: const Text(
                                  'DEMO',
                                  style: TextStyle(
                                    color: AppColors.amber,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          cellRatio,
                          style: const TextStyle(
                            color: AppColors.muted,
                            fontSize: 14,
                            fontWeight: FontWeight.w400,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Text(
                    '${rate.toStringAsFixed(1)}%',
                    style: TextStyle(
                      color: rate >= 100.0 ? AppColors.amber : AppColors.lime,
                      fontSize: 27,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.5,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              ClipRRect(
                borderRadius: BorderRadius.circular(AppRadius.pill),
                child: LinearProgressIndicator(
                  value: (rate / 100.0).clamp(0.0, 1.0),
                  minHeight: 6,
                  backgroundColor: AppColors.edge,
                  valueColor: AlwaysStoppedAnimation<Color>(
                    rate >= 100.0 ? AppColors.amber : AppColors.lime,
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Row(
                children: [
                  ConquestBadgeChip(ratePercent: rate, compact: true),
                  const Spacer(),
                  const Icon(
                    AppIcons.conquest,
                    size: 14,
                    color: AppColors.amber,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    '시·군·구 $visitedSigunguCount곳',
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

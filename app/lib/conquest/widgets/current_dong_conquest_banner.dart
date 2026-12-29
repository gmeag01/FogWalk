import 'package:material_ui/material_ui.dart';

import '../../theme/app_tokens.dart';
import '../conquest_models.dart';

/// 지도 왼쪽 위에 카드 없이 올리는 현재 동 정복률(DESIGN.md 11-1). 누르면 지역 정복률을 연다.
class CurrentDongConquestBanner extends StatelessWidget {
  const CurrentDongConquestBanner({
    super.key,
    required this.progress,
    required this.regionLabel,
    this.isDemoMode = false,
    this.onTap,
    this.animateFromRate,
    this.animationToken = 0,
  });

  final DongConquestProgress? progress;

  /// 동 이름 옆에 쓰는 시·군·구 이름.
  final String regionLabel;
  final bool isDemoMode;
  final VoidCallback? onTap;

  /// 단계 돌파(`#23`) 시 600ms 동안 수치와 막대를 올릴 시작 정복률(%).
  /// `null`이면 애니메이션 없이 즉시 [progress] 값을 표시한다.
  final double? animateFromRate;

  /// 같은 배너에서 새 단계 돌파가 연속 발생했을 때 애니메이션을 다시 시작하는 토큰.
  final int animationToken;

  static const double _barWidth = 150;

  @override
  Widget build(BuildContext context) {
    final double rate = progress?.ratePercent ?? 0;
    final next = progress?.nextMilestone;
    return Semantics(
      button: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Text(
                      progress?.dongName ?? '행정동 확인 중',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.paper,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    regionLabel,
                    style: const TextStyle(
                      color: AppColors.paper,
                      fontSize: 14,
                    ),
                  ),
                  if (isDemoMode) ...[
                    const SizedBox(width: 6),
                    const Text(
                      'DEMO',
                      style: TextStyle(
                        color: AppColors.amber,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                  if (onTap != null) ...[
                    const SizedBox(width: 2),
                    const Icon(
                      Icons.chevron_right_rounded,
                      size: 16,
                      color: AppColors.muted,
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 4),
              if (animateFromRate == null)
                _buildRateAndBar(rate, next)
              else
                TweenAnimationBuilder<double>(
                  key: ValueKey<int>(animationToken),
                  tween: Tween<double>(begin: animateFromRate, end: rate),
                  duration: const Duration(milliseconds: 600),
                  curve: Curves.easeOutCubic,
                  builder: (_, double animatedRate, _) =>
                      _buildRateAndBar(animatedRate, next),
                ),
              const SizedBox(height: 4),
              Text.rich(
                next == null
                    ? TextSpan(text: rate >= 100 ? '모든 칸을 열었어요' : '')
                    : TextSpan(
                        text: '${next.percent}%까지 ',
                        children: [
                          TextSpan(
                            text: '${next.remainingCells}칸',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ],
                      ),
                style: const TextStyle(color: AppColors.paper, fontSize: 12),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRateAndBar(
    double displayedRate,
    ({int percent, int remainingCells})? next,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text.rich(
          TextSpan(
            text: displayedRate.toStringAsFixed(1),
            children: [TextSpan(text: '%', style: numberStyle(26))],
          ),
          style: numberStyle(60),
        ),
        const SizedBox(height: 6),
        SizedBox(
          width: _barWidth,
          height: 10,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.centerLeft,
            children: [
              ProgressTrack(value: displayedRate / 100, height: 4),
              if (next != null)
                Positioned(
                  left: _barWidth * next.percent / 100 - 1,
                  width: 2,
                  height: 10,
                  child: ColoredBox(
                    color: AppColors.paper.withValues(alpha: 0.55),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// 정복률 막대. 빈 트랙은 `edge`, 채운 만큼 강조색이다. [from]까지는 옅게 칠한다.
class ProgressTrack extends StatelessWidget {
  const ProgressTrack({
    super.key,
    required this.value,
    required this.height,
    this.from = 0,
  });

  /// 0~1.
  final double value;

  /// 이번에 늘어난 구간의 시작(0~1).
  final double from;
  final double height;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(height / 2),
    child: SizedBox(
      height: height,
      width: double.infinity,
      child: ColoredBox(
        color: AppColors.edge,
        child: Stack(
          fit: StackFit.expand,
          children: [
            FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: value.clamp(0, 1),
              child: const ColoredBox(color: AppColors.lime),
            ),
            if (from > 0)
              FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: from.clamp(0, 1),
                // 뒤의 강조색이 40%만 보이게 덮는다
                child: ColoredBox(color: AppColors.edge.withValues(alpha: 0.6)),
              ),
          ],
        ),
      ),
    ),
  );
}

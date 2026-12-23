import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../theme/app_tokens.dart';
import '../conquest_models.dart';

/// 상태·예외 화면 설계 `#23 정복률 단계 돌파 (#levelup)` 이벤트 모델.
final class ConquestLevelUpEvent {
  const ConquestLevelUpEvent({
    required this.dongCode,
    required this.dongName,
    required this.achievedTier,
    required this.previousRatePercent,
    required this.ratePercent,
    required this.nextMilestone,
  });

  final String dongCode;
  final String dongName;
  final ConquestBadgeTier achievedTier;
  final double previousRatePercent;
  final double ratePercent;
  final ({int percent, int remainingCells})? nextMilestone;

  bool get isConquered => achievedTier == ConquestBadgeTier.conquered;

  String get headline => isConquered
      ? '$dongName 정복'
      : '$dongName ${achievedTier.thresholdPercent}% 달성';

  String get subtitle {
    if (isConquered) {
      return '정복 배지를 받았어요';
    }
    final ({int percent, int remainingCells})? next = nextMilestone;
    if (next == null) {
      return '';
    }
    return '${next.percent}%까지 ${next.remainingCells}칸 남았어요';
  }

  String get badgeText =>
      isConquered ? '정복' : '${achievedTier.thresholdPercent}';
}

/// 상태·예외 화면 설계 `#23` 정복률 단계 돌파 배너.
///
/// - 왼쪽: 40×40 정육각형(pointy-top) 배지(`AppColors.lime` 채움, 흰색 볼드 글자)
/// - 가운데: 달성 제목(`교동 50% 달성` / `교동 정복`) 및 다음 단계 안내
/// - 오른쪽: `[정복률 보기]` 텍스트 버튼
/// - 위로 스와이프해 닫기 가능([onDismiss] 제공 시)
class ConquestLevelUpBanner extends StatelessWidget {
  const ConquestLevelUpBanner({
    super.key,
    required this.event,
    required this.onViewRegions,
    this.onDismiss,
  });

  final ConquestLevelUpEvent event;
  final VoidCallback onViewRegions;
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) {
    final String subtitle = event.subtitle;
    final Widget card = DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.panel,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: AppColors.edge, width: 1),
        boxShadow: AppShadows.floating,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
          child: Row(
            children: [
              _HexBadge(
                label: event.badgeText,
                fontSize: event.isConquered ? 11 : 13,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      event.headline,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.paper,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.2,
                      ),
                    ),
                    if (subtitle.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.muted,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              TextButton(
                onPressed: onViewRegions,
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.lime,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  minimumSize: const Size(0, 40),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  textStyle: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                child: const Text('정복률 보기'),
              ),
            ],
          ),
        ),
      ),
    );

    if (onDismiss == null) {
      return card;
    }

    return Dismissible(
      key: ValueKey<String>(
        'levelup_${event.dongCode}_${event.achievedTier.thresholdPercent}',
      ),
      direction: DismissDirection.up,
      onDismissed: (_) => onDismiss?.call(),
      child: card,
    );
  }
}

class _HexBadge extends StatelessWidget {
  const _HexBadge({required this.label, required this.fontSize});

  final String label;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: 40,
      child: CustomPaint(
        painter: const _PointyHexPainter(color: AppColors.lime),
        child: Center(
          child: Text(
            label,
            maxLines: 1,
            style: TextStyle(
              color: AppColors.onAccent,
              fontSize: fontSize,
              fontWeight: FontWeight.w700,
              height: 1,
            ),
          ),
        ),
      ),
    );
  }
}

class _PointyHexPainter extends CustomPainter {
  const _PointyHexPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final Offset center = size.center(Offset.zero);
    final double radius = math.min(size.width, size.height) / 2;
    final Path path = Path();
    for (int i = 0; i < 6; i++) {
      final double angle = (math.pi / 180) * (60 * i - 90);
      final double x = center.dx + radius * math.cos(angle);
      final double y = center.dy + radius * math.sin(angle);
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    path.close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_PointyHexPainter oldDelegate) =>
      oldDelegate.color != color;
}

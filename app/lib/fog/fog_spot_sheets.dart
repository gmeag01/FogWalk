import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';
import 'fog_spot_overlays.dart';

/// 패시브 발견 마커를 눌렀을 때 탐험 시작을 유도하는 바텀시트.
Future<void> showDiscoverySpotSheet(
  BuildContext context, {
  required FogDiscoverySpot spot,
  required bool isExploring,
  VoidCallback? onStartExploration,
  VoidCallback? onNavigate,
  VoidCallback? onRemoveSpot,
}) {
  final String dongText = spot.dongName.trim();
  final String description = dongText.isNotEmpty
      ? '$dongText 구역이 아직 안개에 덮여 있어요. 탐험을 시작해 직접 걸어 열어 보세요.'
      : '이 구역이 아직 안개에 덮여 있어요. 탐험을 시작해 직접 걸어 열어 보세요.';

  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: AppColors.panel,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
    ),
    builder: (BuildContext sheetContext) => _SpotSheetFrame(
      badgeLabel: '패시브 발견',
      badgeColor: AppColors.aqua,
      title: spot.captionText,
      description: description,
      actions: <Widget>[
        if (!isExploring && onStartExploration != null && onNavigate != null)
          Row(
            children: <Widget>[
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () {
                    Navigator.of(sheetContext).pop();
                    onNavigate();
                  },
                  icon: const Icon(Icons.directions_walk_rounded, size: 18),
                  label: const Text('길찾기'),
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: FilledButton(
                  onPressed: () {
                    Navigator.of(sheetContext).pop();
                    onStartExploration();
                  },
                  child: const Text('탐험 시작'),
                ),
              ),
            ],
          )
        else if (!isExploring && onStartExploration != null)
          FilledButton(
            onPressed: () {
              Navigator.of(sheetContext).pop();
              onStartExploration();
            },
            child: const Text('탐험 시작'),
          )
        else if (onNavigate != null)
          OutlinedButton.icon(
            onPressed: () {
              Navigator.of(sheetContext).pop();
              onNavigate();
            },
            icon: const Icon(Icons.directions_walk_rounded, size: 18),
            label: const Text('길찾기'),
          ),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: <Widget>[
            if (onRemoveSpot != null)
              TextButton(
                onPressed: () {
                  Navigator.of(sheetContext).pop();
                  onRemoveSpot();
                },
                style: TextButton.styleFrom(foregroundColor: AppColors.muted),
                child: const Text('마커 지우기'),
              ),
            TextButton(
              onPressed: () => Navigator.of(sheetContext).pop(),
              child: const Text('닫기'),
            ),
          ],
        ),
      ],
    ),
  );
}

/// 추천 스팟 마커를 눌렀을 때 티어와 추천 인원을 보여 주는 바텀시트.
Future<void> showRecommendedSpotSheet(
  BuildContext context, {
  required FogRecommendedSpot spot,
  VoidCallback? onMoveHere,
  VoidCallback? onNavigate,
}) {
  final String? dong = spot.dongName?.trim();
  final String prefix = (dong != null && dong.isNotEmpty) ? '$dong · ' : '';
  final String description = '$prefix${spot.pinCount}명이 추천한 스팟';

  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: AppColors.panel,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
    ),
    builder: (BuildContext sheetContext) => _SpotSheetFrame(
      badgeLabel: spot.tier.label,
      badgeColor: spot.tier.color,
      title: spot.captionText,
      description: description,
      actions: <Widget>[
        if (onMoveHere != null && onNavigate != null)
          Row(
            children: <Widget>[
              Expanded(
                child: OutlinedButton(
                  onPressed: () {
                    Navigator.of(sheetContext).pop();
                    onMoveHere();
                  },
                  child: const Text('여기로 이동'),
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: FilledButton.icon(
                  onPressed: () {
                    Navigator.of(sheetContext).pop();
                    onNavigate();
                  },
                  icon: const Icon(Icons.directions_walk_rounded, size: 18),
                  label: const Text('길찾기'),
                ),
              ),
            ],
          )
        else if (onNavigate != null)
          FilledButton.icon(
            onPressed: () {
              Navigator.of(sheetContext).pop();
              onNavigate();
            },
            icon: const Icon(Icons.directions_walk_rounded, size: 18),
            label: const Text('길찾기'),
          )
        else if (onMoveHere != null)
          FilledButton(
            onPressed: () {
              Navigator.of(sheetContext).pop();
              onMoveHere();
            },
            child: const Text('여기로 이동'),
          ),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: () => Navigator.of(sheetContext).pop(),
            child: const Text('닫기'),
          ),
        ),
      ],
    ),
  );
}

class _SpotSheetFrame extends StatelessWidget {
  const _SpotSheetFrame({
    required this.badgeLabel,
    required this.badgeColor,
    required this.title,
    required this.description,
    required this.actions,
  });

  final String badgeLabel;
  final Color badgeColor;
  final String title;
  final String description;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.page,
          AppSpacing.sm,
          AppSpacing.page,
          AppSpacing.md,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.edge,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Align(
              alignment: Alignment.centerLeft,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: badgeColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
                child: Text(
                  badgeLabel,
                  style: TextStyle(
                    color: badgeColor,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              title,
              style: const TextStyle(
                color: AppColors.paper,
                fontSize: 22,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.3,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              description,
              style: const TextStyle(
                color: AppColors.muted,
                fontSize: 14,
                height: 1.4,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            ...actions,
          ],
        ),
      ),
    );
  }
}

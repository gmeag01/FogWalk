import 'package:material_ui/material_ui.dart';

import 'app_tokens.dart';

/// 앱 전반에서 재사용하는 도메인 아이콘 레지스트리.
abstract final class AppIcons {
  static const IconData explore = Icons.explore_rounded;
  static const IconData fog = Icons.cloud_rounded;
  static const IconData pin = Icons.push_pin_rounded;
  static const IconData pinAdd = Icons.add_location_alt_rounded;
  static const IconData diary = Icons.menu_book_rounded;
  static const IconData conquest = Icons.emoji_events_rounded;
  static const IconData badge = Icons.workspace_premium_rounded;
  static const IconData walk = Icons.directions_walk_rounded;
  static const IconData vehicle = Icons.directions_bus_rounded;
  static const IconData still = Icons.pause_circle_outline_rounded;
  static const IconData unknown = Icons.help_outline_rounded;
  static const IconData gps = Icons.my_location_rounded;
  static const IconData camera = Icons.camera_alt_rounded;
  static const IconData gallery = Icons.photo_library_rounded;
  static const IconData route = Icons.directions_rounded;
  static const IconData demo = Icons.science_rounded;
  static const IconData fold = Icons.stay_current_portrait_rounded;
  static const IconData battery = Icons.battery_saver_rounded;
}

/// 정복률 단계 배지 칩 (25 / 50 / 75 / 90 / 100% '정복').
class ConquestBadgeChip extends StatelessWidget {
  const ConquestBadgeChip({
    super.key,
    required this.ratePercent,
    this.compact = false,
  });

  final double ratePercent;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final ({String label, Color color, IconData icon}) spec = _resolveSpec();

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? AppSpacing.xs : AppSpacing.sm,
        vertical: compact ? 3 : 5,
      ),
      decoration: BoxDecoration(
        color: spec.color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: Border.all(color: spec.color.withValues(alpha: 0.55)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(spec.icon, size: compact ? 13 : 15, color: spec.color),
          const SizedBox(width: 4),
          Text(
            spec.label,
            style: TextStyle(
              color: spec.color,
              fontSize: compact ? 11 : 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  ({String label, Color color, IconData icon}) _resolveSpec() {
    if (ratePercent >= 100.0) {
      return (label: '정복', color: AppColors.tier100, icon: AppIcons.conquest);
    }
    if (ratePercent >= 90.0) {
      return (label: '90%+', color: AppColors.tier90, icon: AppIcons.badge);
    }
    if (ratePercent >= 75.0) {
      return (label: '75%+', color: AppColors.tier75, icon: AppIcons.badge);
    }
    if (ratePercent >= 50.0) {
      return (label: '50%+', color: AppColors.tier50, icon: AppIcons.badge);
    }
    if (ratePercent >= 25.0) {
      return (label: '25%+', color: AppColors.tier25, icon: AppIcons.badge);
    }
    return (label: '탐험 시작', color: AppColors.tierNone, icon: AppIcons.explore);
  }
}

/// 이동 상태 4종(`walking`, `vehicle`, `still`, `unknown`) 표시 칩.
class MotionModeChip extends StatelessWidget {
  const MotionModeChip({super.key, required this.modeKey});

  final String modeKey;

  @override
  Widget build(BuildContext context) {
    final ({String label, Color color, IconData icon}) spec = switch (modeKey) {
      'walking' => (
        label: '도보(해금)',
        color: AppColors.modeWalking,
        icon: AppIcons.walk,
      ),
      'vehicle' => (
        label: '차량(지나침)',
        color: AppColors.modeVehicle,
        icon: AppIcons.vehicle,
      ),
      'still' => (
        label: '정지',
        color: AppColors.modeStill,
        icon: AppIcons.still,
      ),
      _ => (
        label: '판정 중',
        color: AppColors.modeUnknown,
        icon: AppIcons.unknown,
      ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: spec.color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: Border.all(color: spec.color.withValues(alpha: 0.5)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(spec.icon, size: 14, color: spec.color),
          const SizedBox(width: 5),
          Text(
            spec.label,
            style: TextStyle(
              color: spec.color,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

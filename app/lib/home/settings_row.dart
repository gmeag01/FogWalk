import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';

/// 설정 화면들의 목록 한 줄. 누르면 그 항목의 화면이나 시스템 설정으로 간다.
class SettingsRow extends StatelessWidget {
  const SettingsRow({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.status,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String? subtitle;

  /// 오른쪽에 보여 줄 현재 상태.
  final String? status;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    onTap: onTap,
    contentPadding: const EdgeInsets.symmetric(
      horizontal: AppSpacing.page,
      vertical: 4,
    ),
    shape: const Border(bottom: BorderSide(color: AppColors.edge)),
    leading: Icon(icon, color: AppColors.paper),
    title: Text(title),
    subtitle: subtitle == null
        ? null
        : Text(
            subtitle!,
            style: const TextStyle(color: AppColors.muted, fontSize: 13),
          ),
    trailing: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (status != null)
          Text(
            status!,
            style: const TextStyle(color: AppColors.muted, fontSize: 14),
          ),
        const SizedBox(width: 4),
        const Icon(Icons.chevron_right_rounded, color: AppColors.muted),
      ],
    ),
  );
}

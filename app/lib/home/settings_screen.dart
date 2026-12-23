import 'package:material_ui/material_ui.dart';

import '../onboarding/onboarding_service.dart';
import '../onboarding/widgets/permission_onboarding_hub.dart';
import '../theme/app_tokens.dart';
import '../theme/fold_constrained_layout.dart';

/// 설정 목록. 항목을 누르면 그 항목의 화면으로 들어간다.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({
    super.key,
    required this.onboardingService,
    this.onReplayIntro,
  });

  final OnboardingService onboardingService;
  final VoidCallback? onReplayIntro;

  @override
  Widget build(BuildContext context) => _SettingsPage(
    title: '설정',
    child: ListView(
      children: [
        _SettingsRow(
          icon: Icons.person_outline_rounded,
          title: '사용자 정보',
          subtitle: '내 정보 확인과 수정',
          onTap: () => _open(
            context,
            // shortcut: 수정 기능이 정해지기 전의 빈 화면. 구현할 때 이 자리를 바꾼다
            const _SettingsPage(
              title: '사용자 정보',
              child: Center(
                child: Text(
                  '아직 준비 중이에요.',
                  style: TextStyle(color: AppColors.muted, fontSize: 15),
                ),
              ),
            ),
          ),
        ),
        _SettingsRow(
          icon: Icons.verified_user_outlined,
          title: '권한',
          subtitle: '위치, 신체 활동, 알림, 카메라, 배터리',
          onTap: () => _open(
            context,
            _SettingsPage(
              title: '권한',
              child: PermissionOnboardingHub(
                onboardingService: onboardingService,
              ),
            ),
          ),
        ),
        if (onReplayIntro != null)
          _SettingsRow(
            icon: Icons.slideshow_rounded,
            title: '첫 소개 다시 보기',
            onTap: onReplayIntro!,
          ),
        const Padding(
          padding: EdgeInsets.all(AppSpacing.page),
          child: Text(
            '© OpenStreetMap contributors (ODbL), admdongkor (CC BY 4.0)',
            style: TextStyle(color: AppColors.muted, fontSize: 12),
          ),
        ),
      ],
    ),
  );

  static void _open(BuildContext context, Widget page) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
}

class _SettingsPage extends StatelessWidget {
  const _SettingsPage({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.ink,
    appBar: AppBar(title: Text(title), centerTitle: true),
    body: FoldConstrainedLayout.overlay(child: SafeArea(child: child)),
  );
}

class _SettingsRow extends StatelessWidget {
  const _SettingsRow({
    required this.icon,
    required this.title,
    this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;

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
    trailing: const Icon(Icons.chevron_right_rounded, color: AppColors.muted),
  );
}

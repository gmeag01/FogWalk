import 'package:material_ui/material_ui.dart';

import '../onboarding/onboarding_service.dart';
import '../onboarding/widgets/permission_onboarding_hub.dart';
import '../theme/app_tokens.dart';
import '../theme/fold_constrained_layout.dart';
import 'settings_row.dart';

/// 설정 목록. 항목을 누르면 그 항목의 화면으로 들어간다.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, required this.onboardingService});

  final OnboardingService onboardingService;

  @override
  Widget build(BuildContext context) => _SettingsPage(
    title: '설정',
    child: ListView(
      children: [
        SettingsRow(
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
        SettingsRow(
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

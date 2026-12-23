import 'package:material_ui/material_ui.dart';

import '../account/backup_service.dart';
import '../account/widgets/account_screen.dart';
import '../data/models/data_source_mode.dart';
import '../onboarding/onboarding_service.dart';
import '../onboarding/widgets/permission_onboarding_hub.dart';
import '../theme/app_tokens.dart';
import '../theme/fold_constrained_layout.dart';
import 'settings_row.dart';

/// 설정 목록. 항목을 누르면 그 항목의 화면으로 들어간다.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({
    super.key,
    required this.onboardingService,
    required this.backupService,
    required this.source,
  });

  final OnboardingService onboardingService;
  final BackupService backupService;
  final DataSourceMode source;

  @override
  Widget build(BuildContext context) => _SettingsPage(
    title: '설정',
    child: ListView(
      children: [
        ValueListenableBuilder<bool>(
          valueListenable: backupService.needsBackup,
          builder: (_, needsBackup, _) => SettingsRow(
            icon: Icons.person_outline_rounded,
            title: '계정과 백업',
            subtitle: '로그인, 자동 백업, 복원',
            status: needsBackup ? '백업 필요' : null,
            onTap: () => _open(
              context,
              AccountScreen(backupService: backupService, source: source),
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

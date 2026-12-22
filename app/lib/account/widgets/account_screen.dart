import 'package:material_ui/material_ui.dart';

import '../../data/models/data_source_mode.dart';
import '../../data/repositories/backup_data_repository.dart';
import '../../theme/app_tokens.dart';
import '../../theme/fold_constrained_layout.dart';
import '../../theme/fogwalk_mascot.dart';
import '../api_client.dart';
import '../backup_service.dart';
import 'auth_screen.dart';
import 'confirm_sheet.dart';

/// 와이어프레임 `13 계정 · 로그인 전 (#account)`과 `16 백업 목록 (#backup)`, 상태 26·29번.
class AccountScreen extends StatefulWidget {
  const AccountScreen({
    super.key,
    required this.backupService,
    required this.source,
  });

  final BackupService backupService;
  final DataSourceMode source;

  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  bool _loading = true;
  bool _offline = false;
  bool _autoBackup = false;
  AccountSession? _session;

  /// 마지막으로 받은 목록. 한 번도 받지 못했으면 null.
  List<BackupInfo>? _backups;

  BackupService get _service => widget.backupService;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final AccountSession? session = await _service.api.currentSession();
    final bool autoBackup = await _service.isAutoBackupOn();
    if (!mounted) return;
    setState(() {
      _session = session;
      _autoBackup = autoBackup;
      _loading = session != null;
      if (session == null) _backups = null;
    });
    if (session == null) return;
    try {
      final List<BackupInfo> backups = await _service.api.listBackups();
      if (!mounted) return;
      setState(() {
        _backups = backups;
        _offline = false;
      });
    } catch (e) {
      if (mounted) _showError(e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _showError(Object error) {
    switch (error) {
      case ServerUnreachableException():
        setState(() => _offline = true);
      case LoginRequiredException():
        setState(() => _session = _backups = null);
        _snack('로그인이 만료됐어요. 다시 로그인해 주세요.');
      case BackupTooNewException() ||
          ApiException(code: 'UNSUPPORTED_FORMAT_VERSION'):
        _snack('앱을 업데이트해 주세요.');
      case ApiException():
        _snack(error.message);
      default:
        debugPrint('계정·백업 오류: $error');
        _snack('처리하지 못했어요. 기록은 기기에 그대로 있어요.');
    }
  }

  void _snack(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _openAuth({required bool signup}) async {
    final bool? loggedIn = await Navigator.of(context).push(
      MaterialPageRoute<bool>(
        builder: (_) => AuthScreen(api: _service.api, signup: signup),
      ),
    );
    if (loggedIn != true) return;
    await _service.onLoggedIn();
    if (!mounted) return;
    setState(() => _offline = false);
    await _load();
  }

  /// 확인 시트를 띄우고, 작업이 성공했으면 true를 돌려준다.
  Future<bool> _confirm(ConfirmSheet sheet) async {
    final Object? result = await showConfirmSheet(context, sheet);
    if (!mounted || result == null) return false;
    if (result == true) return true;
    _showError(result);
    return false;
  }

  Future<void> _backupNow() async {
    if (!await _confirm(
      ConfirmSheet(
        title: '기록을 백업할까요?',
        body: '탐험 경로와 연 칸이 서버에 저장돼요.\n원시 GPS 좌표와 사진 파일은 제외돼요.',
        action: '백업하기',
        busyLabel: '백업하는 중',
        onConfirm: _service.backupNow,
      ),
    )) {
      return;
    }
    _snack('백업했어요.');
    await _load();
  }

  Future<void> _toggleAutoBackup(bool on) async {
    if (!on) {
      await _service.setAutoBackup(false);
      if (mounted) setState(() => _autoBackup = false);
      return;
    }
    final bool agreed = await _confirm(
      ConfirmSheet(
        title: '자동 백업을 켤까요?',
        body:
            '탐험 경로와 연 칸이 서버에 저장됩니다.\n'
            '탐험이 끝날 때마다 자동으로 올리고, 언제든 끌 수 있어요.',
        action: '동의하고 켜기',
        busyLabel: '켜는 중',
        onConfirm: () => _service.setAutoBackup(true),
      ),
    );
    if (agreed && mounted) setState(() => _autoBackup = true);
  }

  Future<void> _restore(BackupInfo backup) async {
    late RestoreMergeResult merged;
    if (!await _confirm(
      ConfirmSheet(
        title: '기록을 복원할까요?',
        body:
            '${_formatTime(backup.createdAt)} 백업을 기기 기록과 합쳐요.\n'
            '기존에 연 칸은 그대로 유지돼요.',
        action: '복원하기',
        busyLabel: '복원하는 중',
        onConfirm: () async => merged = await _service.restore(backup),
      ),
    )) {
      return;
    }
    _snack(
      '복원했어요. 칸 ${merged.mergedVisitedCells}개, 핀 ${merged.mergedPins}개, '
      '탐험 기록 ${merged.mergedSessions}개를 합쳤어요.',
    );
  }

  Future<void> _deleteBackups() async {
    if (!await _confirm(
      ConfirmSheet(
        title: '서버 백업을 모두 지울까요?',
        body:
            '삭제 후에는 복원할 수 없어요.\n기기의 탐험 기록은 유지돼요.'
            '${_autoBackup ? '\n자동 백업을 켜 두면 다음 탐험 뒤에 다시 올라가요.' : ''}',
        action: '모두 삭제',
        busyLabel: '삭제하는 중',
        danger: true,
        onConfirm: _service.api.deleteBackups,
      ),
    )) {
      return;
    }
    _snack('서버 백업을 모두 지웠어요.');
    await _load();
  }

  Future<void> _deleteAccount() async {
    if (!await _confirm(
      ConfirmSheet(
        title: '정말 탈퇴할까요?',
        body: '계정과 서버 백업이 모두 삭제돼요.\n삭제한 백업은 복원할 수 없어요.',
        action: '탈퇴하기',
        busyLabel: '탈퇴하는 중',
        danger: true,
        onConfirm: _service.deleteAccount,
      ),
    )) {
      return;
    }
    _snack('탈퇴했어요. 기기의 탐험 기록은 그대로 있어요.');
    await _load();
  }

  Future<void> _logout() async {
    setState(() => _loading = true);
    await _service.logout();
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final AccountSession? session = _session;
    return Scaffold(
      backgroundColor: AppColors.ink,
      appBar: AppBar(title: const Text('계정과 백업'), centerTitle: true),
      body: FoldConstrainedLayout.overlay(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.page,
              0,
              AppSpacing.page,
              AppSpacing.md,
            ),
            child: session != null
                ? _buildBackups(session)
                : _loading
                ? const Center(child: CircularProgressIndicator())
                : _buildLoggedOut(),
          ),
        ),
      ),
    );
  }

  Widget _buildLoggedOut() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: Center(
            child: SingleChildScrollView(
              child: Column(
                children: [
                  const FogWalkHeroMascot(size: 180),
                  const SizedBox(height: AppSpacing.lg),
                  Text(
                    '기록을 다른 기기에서도',
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  const Text(
                    '탐험은 로그인 없이 할 수 있어요.\n백업하거나 복원할 때 로그인해 주세요.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppColors.muted, fontSize: 15),
                  ),
                  _PendingNotice(
                    needsBackup: _service.needsBackup,
                    text: '백업하지 못한 기록이 있어요. 로그인하면 다시 올려요.',
                  ),
                ],
              ),
            ),
          ),
        ),
        FilledButton(
          onPressed: () => _openAuth(signup: false),
          child: const Text('로그인'),
        ),
        const SizedBox(height: AppSpacing.xs),
        OutlinedButton(
          onPressed: () => _openAuth(signup: true),
          child: const Text('회원가입'),
        ),
      ],
    );
  }

  Widget _buildBackups(AccountSession session) {
    final List<BackupInfo>? backups = _backups;
    final bool enabled = !_loading && !_offline;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ListView(
            children: [
              if (_offline) _OfflineBanner(onRetry: _loading ? null : _load),
              const SizedBox(height: AppSpacing.xs),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '내 탐험 기록',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        Text(
                          session.loginId,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  FilledButton(
                    onPressed: enabled ? _backupNow : null,
                    child: const Text('지금 백업'),
                  ),
                ],
              ),
              if (widget.source == DataSourceMode.demo)
                const Text(
                  '데모 기록은 백업하지 않아요. 복원한 기록은 REAL 모드에서 보여요.',
                  style: TextStyle(color: AppColors.amber, fontSize: 13),
                ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('자동 백업'),
                subtitle: const Text(
                  '탐험이 끝날 때마다 올려요.\n끄면 기록은 기기에만 남아요.',
                  style: TextStyle(color: AppColors.muted, fontSize: 13),
                ),
                value: _autoBackup,
                onChanged: _toggleAutoBackup,
              ),
              _PendingNotice(
                needsBackup: _service.needsBackup,
                text: '백업 필요 · 다음 탐험이 끝나거나 앱을 켤 때 다시 올려요.',
              ),
              const SizedBox(height: AppSpacing.md),
              if (backups == null)
                if (_loading) const Center(child: CircularProgressIndicator()),
              if (backups != null && backups.isEmpty) const _EmptyBackups(),
              if (backups != null && backups.isNotEmpty)
                Opacity(
                  opacity: _offline ? 0.45 : 1,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const _SectionTitle('최신 백업으로 복원'),
                      _card(backups.first, enabled),
                      if (backups.length > 1) ...[
                        const SizedBox(height: AppSpacing.md),
                        const _SectionTitle('이전 백업으로 되돌리기'),
                        for (final BackupInfo b in backups.skip(1))
                          _card(b, enabled),
                      ],
                      const SizedBox(height: AppSpacing.xs),
                      const Text(
                        '최근 백업 5개까지 보관해요.',
                        style: TextStyle(color: AppColors.muted, fontSize: 13),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            TextButton(
              onPressed: _loading ? null : _logout,
              style: TextButton.styleFrom(foregroundColor: AppColors.paper),
              child: const Text('로그아웃'),
            ),
            TextButton(
              onPressed: enabled && (backups?.isNotEmpty ?? false)
                  ? _deleteBackups
                  : null,
              style: TextButton.styleFrom(foregroundColor: AppColors.red),
              child: const Text('서버 백업 삭제'),
            ),
            TextButton(
              onPressed: enabled ? _deleteAccount : null,
              style: TextButton.styleFrom(foregroundColor: AppColors.red),
              child: const Text('회원 탈퇴'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _card(BackupInfo b, bool enabled) {
    final String platform = b.platform == 'ios' ? 'iPhone' : 'Android';
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xs),
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          onTap: enabled ? () => _restore(b) : null,
          title: Text(_formatTime(b.createdAt)),
          subtitle: Text(
            '$platform · ${b.visitedCells}칸 · 핀 ${b.pins}개',
            style: const TextStyle(color: AppColors.muted, fontSize: 13),
          ),
          trailing: Text(
            '${(b.sizeBytes / 1024).ceil()} KB ›',
            style: const TextStyle(
              color: AppColors.lime,
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }

  static String _formatTime(DateTime utc) {
    final DateTime t = utc.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${t.month}월 ${t.day}일 ${two(t.hour)}:${two(t.minute)}';
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.xs),
    child: Text(text, style: Theme.of(context).textTheme.labelMedium),
  );
}

class _PendingNotice extends StatelessWidget {
  const _PendingNotice({required this.needsBackup, required this.text});

  final ValueNotifier<bool> needsBackup;
  final String text;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: needsBackup,
    builder: (_, needed, _) => needed
        ? Padding(
            padding: const EdgeInsets.only(top: AppSpacing.xs),
            child: Text(
              text,
              style: const TextStyle(color: AppColors.amber, fontSize: 13),
            ),
          )
        : const SizedBox.shrink(),
  );
}

class _OfflineBanner extends StatelessWidget {
  const _OfflineBanner({required this.onRetry});

  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Card(
      color: AppColors.raised,
      child: ListTile(
        leading: const Icon(Icons.error_rounded, color: AppColors.amber),
        title: const Text('서버에 연결할 수 없어요.'),
        subtitle: const Text(
          '기록은 기기에 그대로 있어요.',
          style: TextStyle(color: AppColors.muted, fontSize: 13),
        ),
        trailing: TextButton(onPressed: onRetry, child: const Text('다시 시도')),
      ),
    ),
  );
}

class _EmptyBackups extends StatelessWidget {
  const _EmptyBackups();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: AppSpacing.xxl),
    child: Column(
      children: [
        const Icon(Icons.hexagon_outlined, size: 72, color: AppColors.edge),
        const SizedBox(height: AppSpacing.sm),
        Text('아직 백업이 없어요.', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: AppSpacing.xxs),
        const Text(
          '지금 기록을 올려 두면\n다른 기기에서 받을 수 있어요.',
          textAlign: TextAlign.center,
          style: TextStyle(color: AppColors.muted, fontSize: 15),
        ),
      ],
    ),
  );
}

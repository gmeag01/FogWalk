import 'package:flutter/foundation.dart';

import '../data/models/data_source_mode.dart';
import '../data/repositories/backup_data_repository.dart';
import '../data/repositories/settings_repository.dart';
import 'api_client.dart';

/// 백업 파일의 `app.version`. `pubspec.yaml`의 `version`과 같아야 한다(테스트로 확인).
const String appVersion = '1.0.0';

/// G9 백업·복원(BAK-1~7). 서버와 주고받는 일은 [api], 파일을 만들고 합치는 일은 [BackupDataRepository]가 한다.
class BackupService {
  BackupService({
    required this.api,
    required this._data,
    required this._settings,
  });

  final ApiClient api;
  final BackupDataRepository _data;
  final SettingsRepository _settings;

  /// 자동 백업이 실패해 아직 올리지 못한 기록이 있는지("백업 필요" 표시, 7-5).
  final ValueNotifier<bool> needsBackup = ValueNotifier<bool>(false);

  Future<void> _lastUpload = Future<void>.value();

  /// 자동 백업은 동의한 계정에만 올린다. 다른 계정으로 로그인하면 다시 동의를 받는다.
  Future<bool> isAutoBackupOn() async {
    final String consented = await _consentedLoginId();
    return consented.isNotEmpty &&
        (await api.currentSession())?.loginId == consented;
  }

  Future<void> setAutoBackup(bool on) async {
    final String? loginId = (await api.currentSession())?.loginId;
    await _settings.setString(
      AppSettingKeys.autoBackupLoginId,
      on ? loginId ?? '' : '',
    );
    if (!on) await _setPending(false);
  }

  /// 탐험이 끝났을 때 부른다. 실패는 알리지 않고 [needsBackup]만 남긴다.
  Future<void> autoBackup() async {
    try {
      if ((await _consentedLoginId()).isEmpty) return;
      await _setPending(true);
      await retryPending();
    } catch (e) {
      debugPrint('자동 백업 실패: $e');
    }
  }

  /// 앱을 켰을 때와 다시 로그인했을 때, 올리지 못한 백업이 있으면 올린다.
  Future<void> retryPending() async {
    try {
      needsBackup.value = await _settings.getBool(AppSettingKeys.backupPending);
      if (!needsBackup.value || !await isAutoBackupOn()) return;
      await backupNow();
    } catch (e) {
      debugPrint('자동 백업 실패: $e');
      // 앞서 시작한 업로드가 성공하며 지운 표시를 되돌린다. 그사이 껐거나 로그아웃했으면 남기지 않는다
      await _setPending((await _consentedLoginId()).isNotEmpty);
    }
  }

  /// 기기 기록 전체를 올린다. 겹쳐 부르면 차례로 올린다.
  Future<void> backupNow() {
    final Future<void> upload = _lastUpload.then((_) async {
      await api.uploadBackup(
        await _data.exportRealBackupGzip(appVersion: appVersion),
      );
      await _setPending(false);
    });
    _lastUpload = upload.catchError((Object _) {});
    return upload;
  }

  /// 고른 백업을 내려받아 기기 기록과 합친다(8-4).
  Future<RestoreMergeResult> restore(BackupInfo backup) async =>
      _data.restoreRealBackupGzip(await api.downloadBackup(backup.id));

  /// 로그인한 뒤 부른다. 다른 계정의 동의는 지우고, 같은 계정이면 밀린 백업을 올린다.
  Future<void> onLoggedIn() async {
    if (!await isAutoBackupOn()) await setAutoBackup(false);
    await retryPending();
  }

  Future<void> logout() async {
    await setAutoBackup(false);
    await api.logout();
  }

  Future<void> deleteAccount() async {
    await api.deleteAccount();
    await setAutoBackup(false);
  }

  Future<String> _consentedLoginId() async =>
      await _settings.getString(AppSettingKeys.autoBackupLoginId) ?? '';

  Future<void> _setPending(bool pending) async {
    needsBackup.value = pending;
    await _settings.setBool(AppSettingKeys.backupPending, pending);
  }
}

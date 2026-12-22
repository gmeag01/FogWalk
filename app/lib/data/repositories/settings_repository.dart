import '../database/app_database.dart';

/// 설정 키 상수 (설계 5-3).
abstract final class AppSettingKeys {
  static const String onboardingCompleted = 'onboarding_completed';
  static const String demoModeEnabled = 'demo_mode_enabled';
  static const String lastBackupAtMs = 'last_backup_at_ms';

  /// 자동 백업에 동의한 계정의 아이디. 비어 있으면 꺼진 상태다(BAK-1).
  static const String autoBackupLoginId = 'auto_backup_login_id';
  static const String backupPending = 'backup_pending';
  static const String samsungBatteryGuideShown = 'samsung_battery_guide_shown';
}

/// S4: 앱 설정(`settings`) 키-값 저장소.
class SettingsRepository {
  const SettingsRepository(this._db);

  final AppDatabase _db;

  Future<String?> getString(String key) async {
    final Setting? row = await (_db.select(
      _db.settings,
    )..where((t) => t.key.equals(key))).getSingleOrNull();
    return row?.value;
  }

  Future<void> setString(String key, String value) async {
    await _db
        .into(_db.settings)
        .insertOnConflictUpdate(
          SettingsCompanion.insert(key: key, value: value),
        );
  }

  Future<bool> getBool(String key, {bool defaultValue = false}) async {
    final String? raw = await getString(key);
    if (raw == null) {
      return defaultValue;
    }
    return raw == 'true';
  }

  Future<void> setBool(String key, bool value) {
    return setString(key, value ? 'true' : 'false');
  }

  Future<bool> isOnboardingCompleted() {
    return getBool(AppSettingKeys.onboardingCompleted);
  }

  Future<void> setOnboardingCompleted(bool completed) {
    return setBool(AppSettingKeys.onboardingCompleted, completed);
  }

  Future<bool> isDemoModeEnabled() {
    return getBool(AppSettingKeys.demoModeEnabled);
  }

  Future<void> setDemoModeEnabled(bool enabled) {
    return setBool(AppSettingKeys.demoModeEnabled, enabled);
  }
}

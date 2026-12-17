import 'conquest/cell_hierarchy_resolver.dart';
import 'conquest/conquest_asset_db.dart';
import 'conquest/conquest_service.dart';
import 'data/database/app_database.dart';
import 'data/repositories/backup_data_repository.dart';
import 'data/repositories/cell_repository.dart';
import 'data/repositories/demo_data_manager.dart';
import 'data/repositories/pin_repository.dart';
import 'data/repositories/session_repository.dart';
import 'data/repositories/settings_repository.dart';
import 'data/repositories/track_point_repository.dart';
import 'location/fog_location_channel.dart';
import 'onboarding/onboarding_service.dart';
import 'onboarding/permission_channel.dart';
import 'pins/pin_service.dart';

/// C 파트(로컬 DB·정복률·핀·권한 온보딩·포그라운드 위치 채널) 의존성 컨테이너.
final class AppDependencies {
  AppDependencies({
    required this.database,
    required this.cellResolver,
    required this.conquestAssetDb,
    required this.locationChannel,
    PermissionBridge? permissionBridge,
  }) : permissionBridge = permissionBridge ?? MethodChannelPermissionBridge(),
       cellRepository = CellRepository(database),
       pinRepository = PinRepository(database),
       sessionRepository = SessionRepository(database),
       trackPointRepository = TrackPointRepository(database),
       settingsRepository = SettingsRepository(database),
       demoDataManager = DemoDataManager(database) {
    conquestService = ConquestService(
      cellRepository: cellRepository,
      assetDb: conquestAssetDb,
    );
    backupDataRepository = BackupDataRepository(
      database,
      resolveCell: (int cell) {
        final center = cellResolver.center(cell);
        final r = conquestService.resolveCell(
          cellRes10: cell,
          centerLat: center.lat,
          centerLng: center.lng,
        );
        return (
          centerLat: center.lat,
          centerLng: center.lng,
          dongCode: r.dongCode,
          reachable: r.reachable,
        );
      },
      resolvePin: (double lat, double lng) {
        final int cell = cellResolver.cellAt(lat, lng, 10);
        final r = conquestService.resolveCell(
          cellRes10: cell,
          centerLat: lat,
          centerLng: lng,
        );
        return (cellRes10: cell, dongCode: r.dongCode);
      },
    );
    pinService = PinService(
      pinRepository: pinRepository,
      conquestAssetDb: conquestAssetDb,
      cellResolver: cellResolver,
    );
    onboardingService = OnboardingService(
      settingsRepository: settingsRepository,
      permissionBridge: this.permissionBridge,
    );
  }

  final AppDatabase database;
  final CellHierarchyResolver cellResolver;
  final ConquestAssetDb conquestAssetDb;
  final FogLocationChannel locationChannel;
  final PermissionBridge permissionBridge;

  final CellRepository cellRepository;
  final PinRepository pinRepository;
  final SessionRepository sessionRepository;
  final TrackPointRepository trackPointRepository;
  final SettingsRepository settingsRepository;
  final DemoDataManager demoDataManager;

  late final ConquestService conquestService;
  late final BackupDataRepository backupDataRepository;
  late final PinService pinService;
  late final OnboardingService onboardingService;

  /// 프로덕션 로컬 SQLite DB와 `conquest.db` 에셋(없으면 샘플 인메모리 DB)으로 초기화한다.
  static Future<AppDependencies> initializeLocal() async {
    // shortcut: H3가 아닌 격자 칸 ID라 실제 conquest.db와 맞지 않고, 이 ID가 visited_cell·pin에 저장된다.
    // 12. 21. PoC 회의에서 H3 구현(h3_flutter 등)을 정하면 바꾸고, 그 전 기록은 지운다.
    const CellHierarchyResolver resolver = GridCellHierarchyResolver();
    final AppDatabase db = AppDatabase.openLocal();
    final ConquestAssetDb conquestDb =
        await ConquestAssetDb.openAssetOrFallbackSample(cellResolver: resolver);
    final AppDependencies deps = AppDependencies(
      database: db,
      cellResolver: resolver,
      conquestAssetDb: conquestDb,
      locationChannel: FogLocationChannel(),
      permissionBridge: MethodChannelPermissionBridge(),
    );
    if (conquestDb.wasUpdated) {
      await deps.conquestService.recomputeVisitedCells();
    }
    return deps;
  }

  /// 위젯 테스트 및 격리된 프리뷰용 인메모리 의존성을 생성한다.
  factory AppDependencies.inMemory({PermissionBridge? permissionBridge}) {
    const CellHierarchyResolver resolver = GridCellHierarchyResolver();
    return AppDependencies(
      database: AppDatabase.inMemory(),
      cellResolver: resolver,
      conquestAssetDb: ConquestAssetDb.createSampleInMemory(
        cellResolver: resolver,
      ),
      locationChannel: FogLocationChannel(),
      permissionBridge: permissionBridge ?? FakePermissionBridge(),
    );
  }

  Future<void> dispose() async {
    conquestAssetDb.close();
    await database.close();
  }
}

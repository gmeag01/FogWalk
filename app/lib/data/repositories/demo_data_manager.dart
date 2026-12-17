import '../database/app_database.dart';
import '../models/data_source_mode.dart';

/// 설계 5-9: 데모 데이터(`source=DEMO`)를 단일 트랜잭션으로 일괄 초기화한다.
///
/// 실제 탐험 데이터(`source=REAL`)는 절대 건드리지 않는다.
class DemoDataManager {
  const DemoDataManager(this._db);

  final AppDatabase _db;

  Future<void> resetAllDemoData() {
    final String demo = DataSourceMode.demo.dbValue;
    return _db.transaction(() async {
      await (_db.delete(
        _db.visitedCells,
      )..where((t) => t.source.equals(demo))).go();
      await (_db.delete(
        _db.passedCells,
      )..where((t) => t.source.equals(demo))).go();
      await (_db.delete(_db.pins)..where((t) => t.source.equals(demo))).go();
      await (_db.delete(
        _db.trackPoints,
      )..where((t) => t.source.equals(demo))).go();
      await (_db.delete(
        _db.explorationSessions,
      )..where((t) => t.source.equals(demo))).go();
    });
  }
}

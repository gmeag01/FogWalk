import 'package:drift/drift.dart';

import '../database/app_database.dart';
import '../models/data_source_mode.dart';

/// S4: 해금 칸(`visited_cell`)과 지나친 칸(`passed_cell`) 저장소 계층.
///
/// 설계 5-3, 5-5, 5-6, 5-9:
/// - `source`(`REAL` / `DEMO`) 기준으로 모든 조회와 집계를 격리한다.
/// - `visited_cell`은 lat/lng 인덱스를 활용해 화면 1.5배 bbox 조회를 빠르게 수행한다.
/// - 정복률 계산을 위해 행정동별 `reachable == true` 해금 칸 수 집계 메서드를 제공한다.
class CellRepository {
  const CellRepository(this._db);

  final AppDatabase _db;

  /// 걸어서 해금한 res 10 칸을 기록한다.
  ///
  /// 이미 같은 `(cellId, source)`가 존재하면 최초 해금 시각(`firstAt`)을 유지하고 무시한다.
  /// 새로 기록되었으면 `true`, 이미 존재했으면 `false`를 반환한다.
  Future<bool> recordUnlockedCell({
    required int cellId,
    required int firstAtMs,
    required DataSourceMode source,
    required double centerLat,
    required double centerLng,
    String? dongCode,
    bool reachable = true,
  }) async {
    final VisitedCell? inserted = await _db
        .into(_db.visitedCells)
        .insertReturningOrNull(
          VisitedCellsCompanion.insert(
            cellId: cellId,
            firstAt: firstAtMs,
            source: Value(source.dbValue),
            dongCode: Value(dongCode),
            reachable: Value(reachable),
            centerLat: centerLat,
            centerLng: centerLng,
          ),
          mode: InsertMode.insertOrIgnore,
        );
    return inserted != null;
  }

  /// `conquest.db`가 바뀐 뒤 다시 구한 행정동과 갈 수 있는 칸 여부를 한 트랜잭션으로 쓴다.
  Future<void> updateConquestMeta(
    DataSourceMode source,
    Map<int, ({String? dongCode, bool reachable})> byCell,
  ) {
    return _db.transaction(() async {
      for (final MapEntry(key: cellId, value: meta) in byCell.entries) {
        await (_db.update(_db.visitedCells)..where(
              (t) => t.cellId.equals(cellId) & t.source.equals(source.dbValue),
            ))
            .write(
              VisitedCellsCompanion(
                dongCode: Value(meta.dongCode),
                reachable: Value(meta.reachable),
              ),
            );
      }
    });
  }

  /// 차량·자전거 등으로 지나친 res 9 칸을 기록한다.
  Future<bool> recordPassedCell({
    required int cellId,
    required int firstAtMs,
    required DataSourceMode source,
  }) async {
    final PassedCell? inserted = await _db
        .into(_db.passedCells)
        .insertReturningOrNull(
          PassedCellsCompanion.insert(
            cellId: cellId,
            firstAt: firstAtMs,
            source: Value(source.dbValue),
          ),
          mode: InsertMode.insertOrIgnore,
        );
    return inserted != null;
  }

  /// 화면 범위(bbox) 안의 해금 칸만 조회한다 (설계 5-5 역안개 렌더러용).
  Future<List<VisitedCell>> getUnlockedCellsInBbox({
    required DataSourceMode source,
    required GeoBbox bbox,
  }) {
    final query = _db.select(_db.visitedCells)
      ..where(
        (t) =>
            t.source.equals(source.dbValue) &
            t.centerLat.isBiggerOrEqualValue(bbox.minLat) &
            t.centerLat.isSmallerOrEqualValue(bbox.maxLat) &
            t.centerLng.isBiggerOrEqualValue(bbox.minLng) &
            t.centerLng.isSmallerOrEqualValue(bbox.maxLng),
      );
    return query.get();
  }

  /// 화면 범위(bbox) 안의 해금 칸 스트림을 구독한다.
  Stream<List<VisitedCell>> watchUnlockedCellsInBbox({
    required DataSourceMode source,
    required GeoBbox bbox,
  }) {
    final query = _db.select(_db.visitedCells)
      ..where(
        (t) =>
            t.source.equals(source.dbValue) &
            t.centerLat.isBiggerOrEqualValue(bbox.minLat) &
            t.centerLat.isSmallerOrEqualValue(bbox.maxLat) &
            t.centerLng.isBiggerOrEqualValue(bbox.minLng) &
            t.centerLng.isSmallerOrEqualValue(bbox.maxLng),
      );
    return query.watch();
  }

  /// 해당 모드의 모든 해금 칸 목록을 조회한다.
  Future<List<VisitedCell>> getAllUnlockedCells(DataSourceMode source) {
    return (_db.select(
      _db.visitedCells,
    )..where((t) => t.source.equals(source.dbValue))).get();
  }

  /// 해금 엔진 초기화(`alreadyUnlocked`)용 칸 ID 집합을 반환한다.
  Future<Set<int>> getAllUnlockedCellIds(DataSourceMode source) async {
    final query = _db.selectOnly(_db.visitedCells)
      ..addColumns([_db.visitedCells.cellId])
      ..where(_db.visitedCells.source.equals(source.dbValue));
    final rows = await query.get();
    return rows.map((r) => r.read(_db.visitedCells.cellId)!).toSet();
  }

  /// 해당 모드의 모든 지나친 칸 목록을 조회한다.
  Future<List<PassedCell>> getAllPassedCells(DataSourceMode source) {
    return (_db.select(
      _db.passedCells,
    )..where((t) => t.source.equals(source.dbValue))).get();
  }

  /// 해금 엔진 초기화(`alreadyPassed`)용 res 9 칸 ID 집합을 반환한다.
  Future<Set<int>> getAllPassedCellIds(DataSourceMode source) async {
    final query = _db.selectOnly(_db.passedCells)
      ..addColumns([_db.passedCells.cellId])
      ..where(_db.passedCells.source.equals(source.dbValue));
    final rows = await query.get();
    return rows.map((r) => r.read(_db.passedCells.cellId)!).toSet();
  }

  /// 설계 5-6: 행정동별 "갈 수 있는 해금 칸(`reachable == true`)" 개수를 집계한다.
  ///
  /// 지나친 칸과 갈 수 없는 칸은 집계에서 제외된다.
  Future<Map<String, int>> countReachableUnlockedByDong(
    DataSourceMode source,
  ) async {
    final countExp = _db.visitedCells.cellId.count();
    final query = _db.selectOnly(_db.visitedCells)
      ..addColumns([_db.visitedCells.dongCode, countExp])
      ..where(
        _db.visitedCells.source.equals(source.dbValue) &
            _db.visitedCells.reachable.equals(true) &
            _db.visitedCells.dongCode.isNotNull(),
      )
      ..groupBy([_db.visitedCells.dongCode]);

    final rows = await query.get();
    final Map<String, int> result = <String, int>{};
    for (final row in rows) {
      final String? dongCode = row.read(_db.visitedCells.dongCode);
      final int? count = row.read(countExp);
      if (dongCode != null && count != null) {
        result[dongCode] = count;
      }
    }
    return Map<String, int>.unmodifiable(result);
  }

  /// 특정 행정동의 갈 수 있는 해금 칸 수를 조회한다.
  Future<int> countReachableUnlockedInDong({
    required DataSourceMode source,
    required String dongCode,
  }) async {
    final countExp = _db.visitedCells.cellId.count();
    final query = _db.selectOnly(_db.visitedCells)
      ..addColumns([countExp])
      ..where(
        _db.visitedCells.source.equals(source.dbValue) &
            _db.visitedCells.reachable.equals(true) &
            _db.visitedCells.dongCode.equals(dongCode),
      );
    final row = await query.getSingle();
    return row.read(countExp) ?? 0;
  }

  /// 해당 모드의 총 해금 칸 수를 감시한다.
  Stream<int> watchUnlockedCount(DataSourceMode source) {
    final countExp = _db.visitedCells.cellId.count();
    final query = _db.selectOnly(_db.visitedCells)
      ..addColumns([countExp])
      ..where(_db.visitedCells.source.equals(source.dbValue));
    return query.watchSingle().map((row) => row.read(countExp) ?? 0);
  }

  /// 해당 모드의 지나친 칸 수를 감시한다.
  Stream<int> watchPassedCount(DataSourceMode source) {
    final countExp = _db.passedCells.cellId.count();
    final query = _db.selectOnly(_db.passedCells)
      ..addColumns([countExp])
      ..where(_db.passedCells.source.equals(source.dbValue));
    return query.watchSingle().map((row) => row.read(countExp) ?? 0);
  }

  /// 데모 데이터만 초기화한다 (설계 5-9).
  Future<void> clearDemoCells() async {
    await (_db.delete(
      _db.visitedCells,
    )..where((t) => t.source.equals(DataSourceMode.demo.dbValue))).go();
    await (_db.delete(
      _db.passedCells,
    )..where((t) => t.source.equals(DataSourceMode.demo.dbValue))).go();
  }
}

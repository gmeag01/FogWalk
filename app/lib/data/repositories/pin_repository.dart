import 'package:drift/drift.dart';

import '../database/app_database.dart';
import '../models/data_source_mode.dart';

/// S4: 보물 핀(`pin`) 저장소 계층.
///
/// 설계 5-3 & 5-7:
/// - UUID PK, `updated_at`, `deleted`(소프트 삭제) 필드를 관리한다.
/// - `REAL` / `DEMO` 모드를 분리한다.
class PinRepository {
  const PinRepository(this._db);

  final AppDatabase _db;

  /// 새 핀을 저장하고 저장된 행을 반환한다.
  Future<Pin> insertPin({
    required String id,
    required DataSourceMode source,
    required int createdAtMs,
    required PinPickMethod pickMethod,
    required double lat,
    required double lng,
    required int cellId,
    double? accuracyM,
    int? fixedAtMs,
    bool? adjusted,
    String? placeName,
    String? dongCode,
    String memo = '',
    String? photoPath,
  }) async {
    await _db
        .into(_db.pins)
        .insert(
          PinsCompanion.insert(
            id: id,
            source: Value(source.dbValue),
            createdAt: createdAtMs,
            updatedAt: createdAtMs,
            deleted: const Value(false),
            pickMethod: pickMethod.dbValue,
            lat: lat,
            lng: lng,
            accuracyM: Value(accuracyM),
            fixedAt: Value(fixedAtMs),
            adjusted: Value(adjusted),
            placeName: Value(placeName),
            cellId: cellId,
            dongCode: Value(dongCode),
            memo: Value(memo),
            photoPath: Value(photoPath),
          ),
        );
    return (await getPinById(id))!;
  }

  /// 핀의 이름·메모·사진을 수정하고 `updated_at`을 갱신한다.
  Future<bool> updatePin({
    required String id,
    required int updatedAtMs,
    String? placeName,
    String? memo,
    String? photoPath,
    bool clearPhotoPath = false,
  }) async {
    final int affected =
        await (_db.update(_db.pins)..where((t) => t.id.equals(id))).write(
          PinsCompanion(
            updatedAt: Value(updatedAtMs),
            placeName: placeName != null
                ? Value(placeName)
                : const Value.absent(),
            memo: memo != null ? Value(memo) : const Value.absent(),
            photoPath: clearPhotoPath
                ? const Value<String?>(null)
                : (photoPath != null ? Value(photoPath) : const Value.absent()),
          ),
        );
    return affected > 0;
  }

  /// 소프트 삭제 처리 (`deleted = true`, `updated_at` 갱신).
  Future<bool> softDeletePin({
    required String id,
    required int updatedAtMs,
  }) async {
    final int affected =
        await (_db.update(_db.pins)..where((t) => t.id.equals(id))).write(
          PinsCompanion(
            deleted: const Value(true),
            updatedAt: Value(updatedAtMs),
          ),
        );
    return affected > 0;
  }

  /// 단건 핀 조회.
  Future<Pin?> getPinById(String id) {
    return (_db.select(
      _db.pins,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
  }

  /// 삭제되지 않은 핀 목록(최신순)을 조회한다.
  Future<List<Pin>> getActivePins(DataSourceMode source) {
    return (_db.select(_db.pins)
          ..where(
            (t) => t.source.equals(source.dbValue) & t.deleted.equals(false),
          )
          ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
        .get();
  }

  /// 삭제되지 않은 핀 목록(최신순)을 실시간 감시한다.
  Stream<List<Pin>> watchActivePins(DataSourceMode source) {
    return (_db.select(_db.pins)
          ..where(
            (t) => t.source.equals(source.dbValue) & t.deleted.equals(false),
          )
          ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
        .watch();
  }

  /// 백업용: 삭제 표시 포함 전체 핀 목록 조회.
  Future<List<Pin>> getAllPinsIncludingDeleted(DataSourceMode source) {
    return (_db.select(
      _db.pins,
    )..where((t) => t.source.equals(source.dbValue))).get();
  }

  /// 데모 핀만 삭제한다.
  Future<int> clearDemoPins() {
    return (_db.delete(
      _db.pins,
    )..where((t) => t.source.equals(DataSourceMode.demo.dbValue))).go();
  }
}

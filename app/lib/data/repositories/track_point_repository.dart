import 'package:drift/drift.dart';

import '../database/app_database.dart';
import '../models/data_source_mode.dart';

/// S4: 해금 판정용 최근 원시 위치(`track_point`) 저장소.
///
/// 설계 5-3 & 6장:
/// - 원시 위치는 서버로 보내지 않고 장기 보관하지 않는다.
/// - 기본 보관 기간(24시간)을 지난 행은 주기적으로 정리한다.
class TrackPointRepository {
  const TrackPointRepository(this._db);

  static const Duration defaultRetention = Duration(hours: 24);

  final AppDatabase _db;

  /// 원시 위치 1건을 기록한다.
  Future<int> insertTrackPoint({
    required DataSourceMode source,
    required int recordedAtMs,
    required double lat,
    required double lng,
    required double accuracyM,
  }) {
    return _db
        .into(_db.trackPoints)
        .insert(
          TrackPointsCompanion.insert(
            source: Value(source.dbValue),
            recordedAt: recordedAtMs,
            lat: lat,
            lng: lng,
            accuracyM: accuracyM,
          ),
        );
  }

  /// 최근 원시 위치를 최신순으로 조회한다.
  Future<List<TrackPoint>> getRecentTrackPoints({
    required DataSourceMode source,
    int limit = 200,
  }) {
    return (_db.select(_db.trackPoints)
          ..where((t) => t.source.equals(source.dbValue))
          ..orderBy([(t) => OrderingTerm.desc(t.recordedAt)])
          ..limit(limit))
        .get();
  }

  /// 지정된 기준 시각(`cutoffMs`) 이전의 오래된 원시 위치를 정리한다.
  Future<int> pruneOlderThan(int cutoffMs) {
    return (_db.delete(
      _db.trackPoints,
    )..where((t) => t.recordedAt.isSmallerThanValue(cutoffMs))).go();
  }

  /// 기본 보관 기간(24시간)을 초과한 원시 위치를 정리한다.
  Future<int> pruneExpired({
    required int nowMs,
    Duration retention = defaultRetention,
  }) {
    return pruneOlderThan(nowMs - retention.inMilliseconds);
  }

  /// 데모 원시 위치만 삭제한다.
  Future<int> clearDemoTrackPoints() {
    return (_db.delete(
      _db.trackPoints,
    )..where((t) => t.source.equals(DataSourceMode.demo.dbValue))).go();
  }
}

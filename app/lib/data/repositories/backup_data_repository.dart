import 'dart:convert';
import 'dart:io' show gzip;

import 'package:drift/drift.dart';

import '../../conquest/cell_hierarchy_resolver.dart';
import '../../conquest/conquest_service.dart';
import '../database/app_database.dart';
import '../models/data_source_mode.dart';
import 'session_repository.dart';

/// 백업 파일 형식 v1(명세서 8장)으로 로컬 DB를 내보내고, 8-4 복원 규칙으로 합친다.
///
/// - 대상은 `REAL` 데이터만 포함한다 (`DEMO`, 원시 `track_point`, 사진 제외).
/// - 다시 계산할 수 있는 값(`dong_code`, `reachable`, 중심 좌표, 핀의 `cell_id`)은 넣지 않고,
///   복원할 때 기기의 `conquest.db`로 다시 구한다.
class BackupDataRepository {
  const BackupDataRepository(this._db, this._conquest, this._cells);

  static const int backupFormatVersion = 1;

  final AppDatabase _db;
  final ConquestService _conquest;
  final CellHierarchyResolver _cells;

  /// 현재 기기의 `REAL` 데이터를 명세서 8-2 구조의 맵으로 만든다.
  Future<Map<String, Object?>> exportRealBackupPayload({
    required String appVersion,
    int? createdAtMs,
  }) async {
    final String real = DataSourceMode.real.dbValue;

    final List<VisitedCell> visited = await (_db.select(
      _db.visitedCells,
    )..where((t) => t.source.equals(real))).get();
    final List<PassedCell> passed = await (_db.select(
      _db.passedCells,
    )..where((t) => t.source.equals(real))).get();
    final List<Pin> pins = await (_db.select(
      _db.pins,
    )..where((t) => t.source.equals(real))).get();
    final List<ExplorationSession> sessions = await (_db.select(
      _db.explorationSessions,
    )..where((t) => t.source.equals(real))).get();

    final Set<String> sessionIds = sessions.map((s) => s.id).toSet();
    final List<SessionRoute> routes = sessionIds.isEmpty
        ? const <SessionRoute>[]
        : await (_db.select(
            _db.sessionRoutes,
          )..where((t) => t.sessionId.isIn(sessionIds))).get();
    final Map<String, String> routeMap = <String, String>{
      for (final SessionRoute r in routes) r.sessionId: r.encodedPoints,
    };

    return <String, Object?>{
      'formatVersion': backupFormatVersion,
      'createdAt': createdAtMs ?? DateTime.now().millisecondsSinceEpoch,
      'app': <String, Object?>{'platform': 'android', 'version': appVersion},
      'conquestDbVersion': _conquest.assetDb.getVersion() ?? 'unknown',
      'visitedCells': [
        for (final VisitedCell c in visited) [_cellHex(c.cellId), c.firstAt],
      ],
      'passedCells': [
        for (final PassedCell c in passed) [_cellHex(c.cellId), c.firstAt],
      ],
      'pins': [
        for (final Pin p in pins)
          <String, Object?>{
            'id': p.id,
            'createdAt': p.createdAt,
            'updatedAt': p.updatedAt,
            'deleted': p.deleted,
            'pickMethod': p.pickMethod,
            'lat': p.lat,
            'lng': p.lng,
            'accuracyM': p.accuracyM,
            'fixedAt': p.fixedAt,
            'adjusted': p.adjusted,
            'placeName': p.placeName,
            'memo': p.memo,
          },
      ],
      'sessions': [
        for (final ExplorationSession s in sessions)
          <String, Object?>{
            'id': s.id,
            'startedAt': s.startedAt,
            'endedAt': s.endedAt,
            'walkDistanceM': s.walkDistanceM,
            'walkDurationS': s.walkDurationS,
            'steps': s.steps,
            'newCells': s.newCells,
            'dongGains': SessionRepository.decodeDongGains(s.dongGains),
            'pinCount': s.pinCount,
            'route': routeMap[s.id],
          },
      ],
    };
  }

  /// 서버에 올릴 gzip 백업 파일(명세서 8-1)을 만든다.
  Future<List<int>> exportRealBackupGzip({
    required String appVersion,
    int? createdAtMs,
  }) async {
    final Map<String, Object?> payload = await exportRealBackupPayload(
      appVersion: appVersion,
      createdAtMs: createdAtMs,
    );
    return gzip.encode(utf8.encode(jsonEncode(payload)));
  }

  /// 서버에서 받은 gzip 백업 파일을 복원한다.
  Future<RestoreMergeResult> restoreRealBackupGzip(List<int> bytes) {
    final Object? payload = jsonDecode(utf8.decode(gzip.decode(bytes)));
    return restoreRealBackupPayload(payload! as Map<String, Object?>);
  }

  /// 백업 맵을 명세서 8-4 복원 규칙으로 기기 데이터와 합친다. 한 트랜잭션으로 처리한다.
  ///
  /// `formatVersion`이 이 앱이 아는 값보다 크면 [BackupTooNewException]을 던진다.
  Future<RestoreMergeResult> restoreRealBackupPayload(
    Map<String, Object?> payload,
  ) async {
    final int version = (payload['formatVersion'] as num?)?.toInt() ?? 0;
    if (version > backupFormatVersion) {
      throw BackupTooNewException(version);
    }
    final String real = DataSourceMode.real.dbValue;
    int mergedVisited = 0;
    int mergedPassed = 0;
    int mergedPins = 0;
    int mergedSessions = 0;

    await _db.transaction(() async {
      // 규칙 2·3: 칸은 합집합, 같은 칸이면 이른 first_at. 행정동·reachable·중심은 다시 계산
      // 칸은 cell_id 하나에 한 행이라, 같은 칸이 DEMO로 있으면 REAL로 바꾼다(규칙 6)
      for (final (int cellId, int firstAt) in _cellPairs(
        payload['visitedCells'],
      )) {
        final center = _cells.center(cellId);
        final resolution = _conquest.resolveCell(
          cellRes10: cellId,
          centerLat: center.lat,
          centerLng: center.lng,
        );
        final VisitedCell? row = await _db
            .into(_db.visitedCells)
            .insertReturningOrNull(
              VisitedCellsCompanion.insert(
                cellId: cellId,
                firstAt: firstAt,
                source: Value(real),
                dongCode: Value(resolution.dongCode),
                reachable: Value(resolution.reachable),
                centerLat: center.lat,
                centerLng: center.lng,
              ),
              onConflict: DoUpdate(
                (old) => VisitedCellsCompanion(
                  firstAt: Value(firstAt),
                  source: Value(real),
                ),
                where: (old) =>
                    old.firstAt.isBiggerThanValue(firstAt) |
                    old.source.equals(real).not(),
              ),
            );
        if (row != null) mergedVisited++;
      }

      for (final (int cellId, int firstAt) in _cellPairs(
        payload['passedCells'],
      )) {
        final PassedCell? row = await _db
            .into(_db.passedCells)
            .insertReturningOrNull(
              PassedCellsCompanion.insert(
                cellId: cellId,
                firstAt: firstAt,
                source: Value(real),
              ),
              onConflict: DoUpdate(
                (old) => PassedCellsCompanion(
                  firstAt: Value(firstAt),
                  source: Value(real),
                ),
                where: (old) =>
                    old.firstAt.isBiggerThanValue(firstAt) |
                    old.source.equals(real).not(),
              ),
            );
        if (row != null) mergedPassed++;
      }

      // 규칙 4: 핀은 id로 합치고 updatedAt이 큰 쪽을 남긴다. 칸·행정동은 위경도로 다시 계산
      for (final Map<Object?, Object?> item in _objects(payload['pins'])) {
        final String id = item['id']! as String;
        final int incomingUpdatedAt = (item['updatedAt']! as num).toInt();
        final Pin? existing = await (_db.select(
          _db.pins,
        )..where((t) => t.id.equals(id))).getSingleOrNull();
        if (existing != null && existing.updatedAt >= incomingUpdatedAt) {
          continue;
        }

        final double lat = (item['lat']! as num).toDouble();
        final double lng = (item['lng']! as num).toDouble();
        final int cellId = _cells.cellAt(lat, lng, 10);
        final String? dongCode = _conquest
            .resolveCell(cellRes10: cellId, centerLat: lat, centerLng: lng)
            .dongCode;
        await _db
            .into(_db.pins)
            .insertOnConflictUpdate(
              PinsCompanion.insert(
                id: id,
                source: Value(real),
                createdAt: (item['createdAt']! as num).toInt(),
                updatedAt: incomingUpdatedAt,
                deleted: Value((item['deleted'] as bool?) ?? false),
                pickMethod: item['pickMethod']! as String,
                lat: lat,
                lng: lng,
                accuracyM: Value((item['accuracyM'] as num?)?.toDouble()),
                fixedAt: Value((item['fixedAt'] as num?)?.toInt()),
                adjusted: Value(item['adjusted'] as bool?),
                placeName: Value(item['placeName'] as String?),
                cellId: cellId,
                dongCode: Value(dongCode),
                memo: Value((item['memo'] as String?) ?? ''),
                photoPath: Value(existing?.photoPath),
              ),
            );
        mergedPins++;
      }

      // 규칙 5: 탐험 기록은 끝난 뒤 바뀌지 않으므로 기기에 없는 id만 넣는다
      for (final Map<Object?, Object?> item in _objects(payload['sessions'])) {
        final String id = item['id']! as String;
        final ExplorationSession? existing = await (_db.select(
          _db.explorationSessions,
        )..where((t) => t.id.equals(id))).getSingleOrNull();
        if (existing != null) continue;

        final int startedAt = (item['startedAt']! as num).toInt();
        final int? endedAt = (item['endedAt'] as num?)?.toInt();
        await _db
            .into(_db.explorationSessions)
            .insert(
              ExplorationSessionsCompanion.insert(
                id: id,
                source: Value(real),
                startedAt: startedAt,
                endedAt: Value(endedAt),
                walkDistanceM: Value(
                  (item['walkDistanceM'] as num?)?.toDouble() ?? 0.0,
                ),
                walkDurationS: Value(
                  (item['walkDurationS'] as num?)?.toInt() ?? 0,
                ),
                steps: Value((item['steps'] as num?)?.toInt() ?? 0),
                newCells: Value((item['newCells'] as num?)?.toInt() ?? 0),
                dongGains: Value(jsonEncode(item['dongGains'] ?? const {})),
                pinCount: Value((item['pinCount'] as num?)?.toInt() ?? 0),
                updatedAt: endedAt ?? startedAt,
              ),
            );

        final String? route = item['route'] as String?;
        if (route != null && route.isNotEmpty) {
          await _db
              .into(_db.sessionRoutes)
              .insertOnConflictUpdate(
                SessionRoutesCompanion.insert(
                  sessionId: id,
                  encodedPoints: route,
                ),
              );
        }
        mergedSessions++;
      }
    });

    return RestoreMergeResult(
      mergedVisitedCells: mergedVisited,
      mergedPassedCells: mergedPassed,
      mergedPins: mergedPins,
      mergedSessions: mergedSessions,
    );
  }

  /// 칸 ID를 명세서 8-2의 소문자 16진수 15자리 문자열로 바꾼다.
  static String _cellHex(int cellId) =>
      cellId.toRadixString(16).padLeft(15, '0');

  static Iterable<(int, int)> _cellPairs(Object? raw) sync* {
    for (final Object? pair in raw as List? ?? const []) {
      final List<Object?> p = pair! as List<Object?>;
      yield (int.parse(p[0]! as String, radix: 16), (p[1]! as num).toInt());
    }
  }

  static Iterable<Map<Object?, Object?>> _objects(Object? raw) =>
      (raw as List? ?? const []).cast<Map<Object?, Object?>>();
}

/// 백업 파일의 `formatVersion`이 앱보다 새로워 복원할 수 없을 때 던진다. "앱을 업데이트해 주세요"로 안내한다.
final class BackupTooNewException implements Exception {
  const BackupTooNewException(this.formatVersion);

  final int formatVersion;

  @override
  String toString() => 'BackupTooNewException(formatVersion: $formatVersion)';
}

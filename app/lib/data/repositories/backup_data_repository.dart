import 'dart:convert';

import 'package:drift/drift.dart';

import '../database/app_database.dart';
import '../models/data_source_mode.dart';

/// 설계 5-8 수동 백업·복원을 위한 로컬 DB 직렬화/병합 저장소.
///
/// 규칙(설계 5-8):
/// - 대상은 `REAL` 데이터만 포함한다 (`DEMO`, 원시 `track_point`, 사진 파일 바이너리 제외).
/// - 복원 시 해금 칸·지나친 칸은 합집합으로 병합한다.
/// - 핀·탐험 기록은 UUID 기준으로 합치고, 같은 항목이면 `updated_at`이 최근인 쪽을 남긴다.
class BackupDataRepository {
  const BackupDataRepository(this._db);

  static const int backupFormatVersion = 1;

  final AppDatabase _db;

  /// 현재 기기의 `REAL` 데이터를 백업 JSON 맵으로 직렬화한다.
  Future<Map<String, Object?>> exportRealBackupPayload({
    int? exportedAtMs,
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
      'exportedAtMs': exportedAtMs ?? DateTime.now().millisecondsSinceEpoch,
      'visitedCells': visited
          .map(
            (c) => <String, Object?>{
              'cellId': c.cellId,
              'firstAt': c.firstAt,
              'dongCode': c.dongCode,
              'reachable': c.reachable,
              'centerLat': c.centerLat,
              'centerLng': c.centerLng,
            },
          )
          .toList(growable: false),
      'passedCells': passed
          .map(
            (c) => <String, Object?>{'cellId': c.cellId, 'firstAt': c.firstAt},
          )
          .toList(growable: false),
      'pins': pins
          .map(
            (p) => <String, Object?>{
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
              'cellId': p.cellId,
              'dongCode': p.dongCode,
              'memo': p.memo,
            },
          )
          .toList(growable: false),
      'sessions': sessions
          .map(
            (s) => <String, Object?>{
              'id': s.id,
              'startedAt': s.startedAt,
              'endedAt': s.endedAt,
              'walkDistanceM': s.walkDistanceM,
              'walkDurationS': s.walkDurationS,
              'steps': s.steps,
              'newCells': s.newCells,
              'dongGains': s.dongGains,
              'pinCount': s.pinCount,
              'updatedAt': s.updatedAt,
              'encodedRoute': routeMap[s.id],
            },
          )
          .toList(growable: false),
    };
  }

  /// 백업 JSON 문자열을 생성한다.
  Future<String> exportRealBackupJson({int? exportedAtMs}) async {
    final payload = await exportRealBackupPayload(exportedAtMs: exportedAtMs);
    return jsonEncode(payload);
  }

  /// 백업 JSON 페이로드를 설계 5-8 복원 규칙으로 병합한다.
  Future<RestoreMergeResult> restoreRealBackupPayload(
    Map<String, Object?> payload,
  ) async {
    final String real = DataSourceMode.real.dbValue;
    int mergedVisited = 0;
    int mergedPassed = 0;
    int mergedPins = 0;
    int mergedSessions = 0;

    await _db.transaction(() async {
      // 1. 해금 칸: 합집합 (이미 존재하면 무시, 기존 최초 시각 유지)
      final Object? rawVisited = payload['visitedCells'];
      if (rawVisited is List) {
        for (final Object? item in rawVisited) {
          if (item is! Map) {
            continue;
          }
          final VisitedCell? inserted = await _db
              .into(_db.visitedCells)
              .insertReturningOrNull(
                VisitedCellsCompanion.insert(
                  cellId: (item['cellId'] as num).toInt(),
                  firstAt: (item['firstAt'] as num).toInt(),
                  source: Value(real),
                  dongCode: Value(item['dongCode'] as String?),
                  reachable: Value((item['reachable'] as bool?) ?? true),
                  centerLat: (item['centerLat'] as num).toDouble(),
                  centerLng: (item['centerLng'] as num).toDouble(),
                ),
                mode: InsertMode.insertOrIgnore,
              );
          if (inserted != null) {
            mergedVisited++;
          }
        }
      }

      // 2. 지나친 칸: 합집합
      final Object? rawPassed = payload['passedCells'];
      if (rawPassed is List) {
        for (final Object? item in rawPassed) {
          if (item is! Map) {
            continue;
          }
          final PassedCell? inserted = await _db
              .into(_db.passedCells)
              .insertReturningOrNull(
                PassedCellsCompanion.insert(
                  cellId: (item['cellId'] as num).toInt(),
                  firstAt: (item['firstAt'] as num).toInt(),
                  source: Value(real),
                ),
                mode: InsertMode.insertOrIgnore,
              );
          if (inserted != null) {
            mergedPassed++;
          }
        }
      }

      // 3. 핀: UUID 기준 병합, updated_at이 최근인 쪽을 남김
      final Object? rawPins = payload['pins'];
      if (rawPins is List) {
        for (final Object? item in rawPins) {
          if (item is! Map) {
            continue;
          }
          final String id = item['id'] as String;
          final int incomingUpdatedAt = (item['updatedAt'] as num).toInt();
          final Pin? existing = await (_db.select(
            _db.pins,
          )..where((t) => t.id.equals(id))).getSingleOrNull();

          if (existing != null && existing.updatedAt >= incomingUpdatedAt) {
            continue;
          }

          await _db
              .into(_db.pins)
              .insertOnConflictUpdate(
                PinsCompanion.insert(
                  id: id,
                  source: Value(real),
                  createdAt: (item['createdAt'] as num).toInt(),
                  updatedAt: incomingUpdatedAt,
                  deleted: Value((item['deleted'] as bool?) ?? false),
                  pickMethod: item['pickMethod'] as String,
                  lat: (item['lat'] as num).toDouble(),
                  lng: (item['lng'] as num).toDouble(),
                  accuracyM: Value((item['accuracyM'] as num?)?.toDouble()),
                  fixedAt: Value((item['fixedAt'] as num?)?.toInt()),
                  adjusted: Value(item['adjusted'] as bool?),
                  placeName: Value(item['placeName'] as String?),
                  cellId: (item['cellId'] as num).toInt(),
                  dongCode: Value(item['dongCode'] as String?),
                  memo: Value((item['memo'] as String?) ?? ''),
                  photoPath: Value(existing?.photoPath),
                ),
              );
          mergedPins++;
        }
      }

      // 4. 탐험 세션 + 경로: UUID 기준 병합, updated_at이 최근인 쪽을 남김
      final Object? rawSessions = payload['sessions'];
      if (rawSessions is List) {
        for (final Object? item in rawSessions) {
          if (item is! Map) {
            continue;
          }
          final String id = item['id'] as String;
          final int startedAt = (item['startedAt'] as num).toInt();
          final int? endedAt = (item['endedAt'] as num?)?.toInt();
          final int incomingUpdatedAt =
              (item['updatedAt'] as num?)?.toInt() ?? endedAt ?? startedAt;

          final ExplorationSession? existing = await (_db.select(
            _db.explorationSessions,
          )..where((t) => t.id.equals(id))).getSingleOrNull();
          if (existing != null && existing.updatedAt >= incomingUpdatedAt) {
            continue;
          }

          await _db
              .into(_db.explorationSessions)
              .insertOnConflictUpdate(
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
                  dongGains: Value((item['dongGains'] as String?) ?? '{}'),
                  pinCount: Value((item['pinCount'] as num?)?.toInt() ?? 0),
                  updatedAt: incomingUpdatedAt,
                ),
              );

          final String? encodedRoute = item['encodedRoute'] as String?;
          if (encodedRoute != null && encodedRoute.isNotEmpty) {
            await _db
                .into(_db.sessionRoutes)
                .insertOnConflictUpdate(
                  SessionRoutesCompanion.insert(
                    sessionId: id,
                    encodedPoints: encodedRoute,
                  ),
                );
          }
          mergedSessions++;
        }
      }
    });

    return RestoreMergeResult(
      mergedVisitedCells: mergedVisited,
      mergedPassedCells: mergedPassed,
      mergedPins: mergedPins,
      mergedSessions: mergedSessions,
    );
  }
}

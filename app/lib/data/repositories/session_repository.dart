import 'dart:convert';

import 'package:drift/drift.dart';

import '../database/app_database.dart';
import '../models/data_source_mode.dart';

/// 탐험 세션 + 단순화 경로를 묶어 반환하는 불변 모델.
final class ExplorationSessionWithRoute {
  const ExplorationSessionWithRoute({
    required this.session,
    required this.routePoints,
  });

  final ExplorationSession session;
  final List<({double lat, double lng})> routePoints;
}

/// S4: 탐험 기록(`exploration_session`)과 단순화 경로(`session_route`) 저장소.
class SessionRepository {
  const SessionRepository(this._db);

  final AppDatabase _db;

  /// 탐험 세션을 생성하거나 갱신한다.
  Future<void> upsertSession({
    required String id,
    required DataSourceMode source,
    required int startedAtMs,
    int? endedAtMs,
    double walkDistanceM = 0.0,
    int walkDurationS = 0,
    int steps = 0,
    int newCells = 0,
    Map<String, double> dongGains = const <String, double>{},
    int pinCount = 0,
    int? updatedAtMs,
  }) async {
    final int effectiveUpdatedAt = updatedAtMs ?? endedAtMs ?? startedAtMs;
    await _db
        .into(_db.explorationSessions)
        .insertOnConflictUpdate(
          ExplorationSessionsCompanion.insert(
            id: id,
            source: Value(source.dbValue),
            startedAt: startedAtMs,
            endedAt: Value(endedAtMs),
            walkDistanceM: Value(walkDistanceM),
            walkDurationS: Value(walkDurationS),
            steps: Value(steps),
            newCells: Value(newCells),
            dongGains: Value(jsonEncode(dongGains)),
            pinCount: Value(pinCount),
            updatedAt: effectiveUpdatedAt,
          ),
        );
  }

  /// 단순화된 도보 경로 좌표 목록을 저장한다.
  Future<void> saveSessionRoute({
    required String sessionId,
    required List<({double lat, double lng})> points,
  }) async {
    final String encoded = jsonEncode(
      points.map((pt) => [pt.lat, pt.lng]).toList(growable: false),
    );
    await _db
        .into(_db.sessionRoutes)
        .insertOnConflictUpdate(
          SessionRoutesCompanion.insert(
            sessionId: sessionId,
            encodedPoints: encoded,
          ),
        );
  }

  /// 최신순 탐험 기록 목록을 조회한다.
  Future<List<ExplorationSession>> getSessions(DataSourceMode source) {
    return (_db.select(_db.explorationSessions)
          ..where((t) => t.source.equals(source.dbValue))
          ..orderBy([(t) => OrderingTerm.desc(t.startedAt)]))
        .get();
  }

  /// 최신순 탐험 기록 목록 스트림.
  Stream<List<ExplorationSession>> watchSessions(DataSourceMode source) {
    return (_db.select(_db.explorationSessions)
          ..where((t) => t.source.equals(source.dbValue))
          ..orderBy([(t) => OrderingTerm.desc(t.startedAt)]))
        .watch();
  }

  /// 세션과 경로를 함께 조회한다.
  Future<ExplorationSessionWithRoute?> getSessionWithRoute(String id) async {
    final ExplorationSession? session = await (_db.select(
      _db.explorationSessions,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    if (session == null) {
      return null;
    }
    final SessionRoute? routeRow = await (_db.select(
      _db.sessionRoutes,
    )..where((t) => t.sessionId.equals(id))).getSingleOrNull();

    return ExplorationSessionWithRoute(
      session: session,
      routePoints: decodeRoutePoints(routeRow?.encodedPoints),
    );
  }

  /// 인코딩된 JSON 좌표 문자열을 불변 리스트로 파싱한다.
  static List<({double lat, double lng})> decodeRoutePoints(String? encoded) {
    if (encoded == null || encoded.isEmpty) {
      return const <({double lat, double lng})>[];
    }
    final Object? decoded = jsonDecode(encoded);
    if (decoded is! List) {
      return const <({double lat, double lng})>[];
    }
    final List<({double lat, double lng})> result =
        <({double lat, double lng})>[];
    for (final Object? item in decoded) {
      if (item is List && item.length >= 2) {
        final Object? lat = item[0];
        final Object? lng = item[1];
        if (lat is num && lng is num) {
          result.add((lat: lat.toDouble(), lng: lng.toDouble()));
        }
      }
    }
    return List<({double lat, double lng})>.unmodifiable(result);
  }

  /// `dong_gains` JSON 문자열을 파싱한다.
  static Map<String, double> decodeDongGains(String rawJson) {
    if (rawJson.isEmpty) {
      return const <String, double>{};
    }
    final Object? decoded = jsonDecode(rawJson);
    if (decoded is! Map) {
      return const <String, double>{};
    }
    final Map<String, double> gains = <String, double>{};
    for (final MapEntry<Object?, Object?> entry in decoded.entries) {
      final Object? k = entry.key;
      final Object? v = entry.value;
      if (k is String && v is num) {
        gains[k] = v.toDouble();
      }
    }
    return Map<String, double>.unmodifiable(gains);
  }

  /// 데모 세션과 연결된 경로를 삭제한다 (`ON DELETE CASCADE` 활용).
  Future<int> clearDemoSessions() {
    return (_db.delete(
      _db.explorationSessions,
    )..where((t) => t.source.equals(DataSourceMode.demo.dbValue))).go();
  }
}

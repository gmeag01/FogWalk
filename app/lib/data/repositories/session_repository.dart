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
    final String encoded = encodeRoutePoints(points);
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

  /// [fromMs]~[toMs] 안에 처음 해금한 칸. 탐험 기록의 "새 칸"을 셀 때와 그릴 때 함께 쓴다.
  Future<List<VisitedCell>> getCellsFirstVisitedBetween({
    required String source,
    required int fromMs,
    required int toMs,
  }) {
    return (_db.select(_db.visitedCells)..where(
          (t) =>
              t.source.equals(source) & t.firstAt.isBetweenValues(fromMs, toMs),
        ))
        .get();
  }

  /// 좌표 목록을 Google Encoded Polyline(정밀도 5) 문자열로 바꾼다. 명세서 4-2.
  static String encodeRoutePoints(List<({double lat, double lng})> points) {
    final StringBuffer out = StringBuffer();
    int prevLat = 0;
    int prevLng = 0;
    void write(int delta) {
      int v = delta < 0 ? ~(delta << 1) : delta << 1;
      while (v >= 0x20) {
        out.writeCharCode((0x20 | (v & 0x1f)) + 63);
        v >>= 5;
      }
      out.writeCharCode(v + 63);
    }

    for (final pt in points) {
      final int lat = (pt.lat * 1e5).round();
      final int lng = (pt.lng * 1e5).round();
      write(lat - prevLat);
      write(lng - prevLng);
      prevLat = lat;
      prevLng = lng;
    }
    return out.toString();
  }

  /// Encoded Polyline 문자열을 불변 좌표 목록으로 바꾼다. 깨진 문자열이면 읽은 데까지만 돌려준다.
  static List<({double lat, double lng})> decodeRoutePoints(String? encoded) {
    // 예전 JSON 좌표 배열 형식은 버린다. 한반도 좌표의 폴리라인은 '['로 시작할 수 없다.
    if (encoded == null || encoded.isEmpty || encoded.startsWith('[')) {
      return const <({double lat, double lng})>[];
    }
    final List<({double lat, double lng})> result =
        <({double lat, double lng})>[];
    int i = 0;
    int lat = 0;
    int lng = 0;
    int? read() {
      int shift = 0;
      int v = 0;
      while (i < encoded.length) {
        final int b = encoded.codeUnitAt(i++) - 63;
        v |= (b & 0x1f) << shift;
        shift += 5;
        if (b < 0x20) {
          return (v & 1) != 0 ? ~(v >> 1) : v >> 1;
        }
      }
      return null;
    }

    while (i < encoded.length) {
      final int? dLat = read();
      final int? dLng = read();
      if (dLat == null || dLng == null) break;
      lat += dLat;
      lng += dLng;
      result.add((lat: lat / 1e5, lng: lng / 1e5));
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

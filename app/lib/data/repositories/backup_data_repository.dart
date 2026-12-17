import 'dart:convert';
import 'dart:io' show gzip;

import 'package:drift/drift.dart';

import '../database/app_database.dart';
import '../models/data_source_mode.dart';

/// 복원한 해금 칸의 중심 좌표·행정동·갈 수 있는 칸 여부를 기기의 `conquest.db`로 다시 구한다 (명세 8-4 규칙 3).
typedef RestoredCellResolver =
    ({double centerLat, double centerLng, String? dongCode, bool reachable})
    Function(int cellRes10);

/// 복원한 핀의 res 10 칸과 행정동을 좌표로 다시 구한다 (명세 8-1: 백업에 넣지 않는 값).
typedef RestoredPinResolver = ({int cellRes10, String? dongCode}) Function(
  double lat,
  double lng,
);

/// 백업의 `formatVersion`이 앱이 아는 값보다 클 때 던진다 (명세 8-4 규칙 1).
final class BackupTooNewException implements Exception {
  const BackupTooNewException(this.formatVersion);

  final int formatVersion;

  @override
  String toString() => '앱을 업데이트해 주세요 (백업 형식 v$formatVersion)';
}

/// 명세 8장 백업 파일 형식 v1을 만들고 읽는 저장소.
///
/// 대상은 `source=REAL` 행만이다. `track_point`, 사진, `settings`,
/// 다시 계산할 수 있는 값(`dong_code`, `reachable`, 중심 좌표, 핀의 `cell_id`)은 넣지 않는다.
class BackupDataRepository {
  const BackupDataRepository(
    this._db, {
    required this._resolveCell,
    required this._resolvePin,
  });

  static const int backupFormatVersion = 1;

  final AppDatabase _db;
  final RestoredCellResolver _resolveCell;
  final RestoredPinResolver _resolvePin;

  /// 현재 기기의 `REAL` 데이터를 명세 8-2 구조의 맵으로 만든다.
  Future<Map<String, Object?>> exportRealBackupPayload({
    required String appVersion,
    required String conquestDbVersion,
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
    // 명세 8-3: endedAt이 필수라 끝난 탐험 기록만 넣는다.
    final List<ExplorationSession> sessions = await (_db.select(
      _db.explorationSessions,
    )..where((t) => t.source.equals(real) & t.endedAt.isNotNull())).get();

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
      'conquestDbVersion': conquestDbVersion,
      'visitedCells': [
        for (final c in visited) [_cellToHex(c.cellId), c.firstAt],
      ],
      'passedCells': [
        for (final c in passed) [_cellToHex(c.cellId), c.firstAt],
      ],
      'pins': [
        for (final p in pins)
          <String, Object?>{
            'id': p.id,
            'createdAt': p.createdAt,
            'updatedAt': p.updatedAt,
            'deleted': p.deleted,
            'pickMethod': p.pickMethod,
            'lat': _round6(p.lat),
            'lng': _round6(p.lng),
            'accuracyM': p.accuracyM,
            'fixedAt': p.fixedAt,
            'adjusted': p.adjusted,
            'placeName': p.placeName,
            'memo': p.memo,
          },
      ],
      'sessions': [
        for (final s in sessions)
          <String, Object?>{
            'id': s.id,
            'startedAt': s.startedAt,
            'endedAt': s.endedAt,
            'walkDistanceM': s.walkDistanceM,
            'walkDurationS': s.walkDurationS,
            'steps': s.steps,
            'newCells': s.newCells,
            'dongGains': jsonDecode(s.dongGains),
            'pinCount': s.pinCount,
            if (routeMap[s.id] case final String route when route.isNotEmpty)
              'route': route,
          },
      ],
    };
  }

  /// 명세 8-1: UTF-8 JSON을 gzip으로 압축한 백업 파일 바이트.
  Future<List<int>> exportRealBackupFile({
    required String appVersion,
    required String conquestDbVersion,
    int? createdAtMs,
  }) async {
    final payload = await exportRealBackupPayload(
      appVersion: appVersion,
      conquestDbVersion: conquestDbVersion,
      createdAtMs: createdAtMs,
    );
    return gzip.encode(utf8.encode(jsonEncode(payload)));
  }

  /// gzip 백업 파일을 풀어 [restoreRealBackupPayload]로 합친다.
  Future<RestoreMergeResult> restoreRealBackupFile(List<int> bytes) {
    final Object? decoded = jsonDecode(utf8.decode(gzip.decode(bytes)));
    if (decoded is! Map<String, Object?>) {
      throw const FormatException('백업 최상위가 JSON 객체가 아님');
    }
    return restoreRealBackupPayload(decoded);
  }

  /// 명세 8-4 규칙으로 백업을 기기 DB에 합친다. 형식이 틀리면 [FormatException],
  /// 더 새 형식이면 [BackupTooNewException]을 던지고 기기 데이터는 그대로 둔다.
  Future<RestoreMergeResult> restoreRealBackupPayload(
    Map<String, Object?> payload,
  ) async {
    final int version = _int(payload, 'formatVersion');
    if (version > backupFormatVersion) {
      throw BackupTooNewException(version);
    }
    final String real = DataSourceMode.real.dbValue;
    int mergedVisited = 0;
    int mergedPassed = 0;
    int mergedPins = 0;
    int mergedSessions = 0;

    await _db.transaction(() async {
      // 규칙 2·3: 합집합, 같은 칸이면 이른 first_at. 메타데이터는 기기에서 다시 구한다.
      for (final (int cellId, int firstAt) in _cellPairs(
        payload,
        'visitedCells',
      )) {
        final meta = _resolveCell(cellId);
        final bool existed = await _exists('visited_cell', cellId, real);
        await _db.customStatement(
          'INSERT INTO visited_cell '
          '(cell_id, first_at, source, dong_code, reachable, center_lat, center_lng) '
          'VALUES (?, ?, ?, ?, ?, ?, ?) '
          'ON CONFLICT(cell_id, source) DO UPDATE SET '
          'first_at = MIN(first_at, excluded.first_at)',
          [
            cellId,
            firstAt,
            real,
            meta.dongCode,
            meta.reachable ? 1 : 0,
            meta.centerLat,
            meta.centerLng,
          ],
        );
        if (!existed) mergedVisited++;
      }

      for (final (int cellId, int firstAt) in _cellPairs(
        payload,
        'passedCells',
      )) {
        final bool existed = await _exists('passed_cell', cellId, real);
        await _db.customStatement(
          'INSERT INTO passed_cell (cell_id, first_at, source) VALUES (?, ?, ?) '
          'ON CONFLICT(cell_id, source) DO UPDATE SET '
          'first_at = MIN(first_at, excluded.first_at)',
          [cellId, firstAt, real],
        );
        if (!existed) mergedPassed++;
      }

      // 규칙 4: id로 합치고 updatedAt이 큰 쪽을 남긴다. 기기 사진은 유지한다.
      for (final Map<String, Object?> item in _maps(payload, 'pins')) {
        final String id = _string(item, 'id');
        final int incomingUpdatedAt = _int(item, 'updatedAt');
        final Pin? existing = await (_db.select(
          _db.pins,
        )..where((t) => t.id.equals(id))).getSingleOrNull();
        if (existing != null && existing.updatedAt >= incomingUpdatedAt) {
          continue;
        }

        final double lat = _double(item, 'lat');
        final double lng = _double(item, 'lng');
        final pinMeta = _resolvePin(lat, lng);
        await _db
            .into(_db.pins)
            .insertOnConflictUpdate(
              PinsCompanion.insert(
                id: id,
                source: Value(real),
                createdAt: _int(item, 'createdAt'),
                updatedAt: incomingUpdatedAt,
                deleted: Value(_bool(item, 'deleted')),
                pickMethod: _string(item, 'pickMethod'),
                lat: lat,
                lng: lng,
                accuracyM: Value(_optDouble(item, 'accuracyM')),
                fixedAt: Value(_optInt(item, 'fixedAt')),
                adjusted: Value(_opt<bool>(item, 'adjusted')),
                placeName: Value(_opt<String>(item, 'placeName')),
                cellId: pinMeta.cellRes10,
                dongCode: Value(pinMeta.dongCode),
                memo: Value(_opt<String>(item, 'memo') ?? ''),
                photoPath: Value(existing?.photoPath),
              ),
            );
        mergedPins++;
      }

      // 규칙 5: 탐험 기록은 끝난 뒤 바뀌지 않으므로 기기에 없을 때만 넣는다.
      for (final Map<String, Object?> item in _maps(payload, 'sessions')) {
        final String id = _string(item, 'id');
        final int endedAt = _int(item, 'endedAt');
        final Object? gains = item['dongGains'];
        if (gains is! Map) {
          throw const FormatException('dongGains가 객체가 아님');
        }
        final ExplorationSession? inserted = await _db
            .into(_db.explorationSessions)
            .insertReturningOrNull(
              ExplorationSessionsCompanion.insert(
                id: id,
                source: Value(real),
                startedAt: _int(item, 'startedAt'),
                endedAt: Value(endedAt),
                walkDistanceM: Value(_double(item, 'walkDistanceM')),
                walkDurationS: Value(_int(item, 'walkDurationS')),
                steps: Value(_int(item, 'steps')),
                newCells: Value(_int(item, 'newCells')),
                dongGains: Value(jsonEncode(gains)),
                pinCount: Value(_int(item, 'pinCount')),
                updatedAt: endedAt,
              ),
              mode: InsertMode.insertOrIgnore,
            );
        if (inserted == null) continue;

        final String? route = _opt<String>(item, 'route');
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

  Future<bool> _exists(String table, int cellId, String src) async {
    final rows = await _db
        .customSelect(
          'SELECT 1 FROM $table WHERE cell_id = ? AND source = ? LIMIT 1',
          variables: [Variable.withInt(cellId), Variable.withString(src)],
        )
        .get();
    return rows.isNotEmpty;
  }
}

/// 명세 8-2: 칸 ID는 H3 표준 문자열(소문자 16진수)로 쓴다.
String _cellToHex(int cellId) => cellId.toRadixString(16);

double _round6(double v) => double.parse(v.toStringAsFixed(6));

Iterable<(int, int)> _cellPairs(
  Map<String, Object?> payload,
  String key,
) sync* {
  for (final Object? pair in _list(payload, key)) {
    if (pair is! List ||
        pair.length != 2 ||
        pair[0] is! String ||
        pair[1] is! int) {
      throw FormatException('$key 항목은 [칸 ID 문자열, first_at] 쌍이어야 함', pair);
    }
    final int? cellId = int.tryParse(pair[0] as String, radix: 16);
    if (cellId == null) {
      throw FormatException('$key의 칸 ID가 16진수가 아님', pair[0]);
    }
    yield (cellId, pair[1] as int);
  }
}

List<Object?> _list(Map<String, Object?> map, String key) {
  final Object? v = map[key];
  if (v is List) return v;
  throw FormatException('$key 배열이 없음');
}

Iterable<Map<String, Object?>> _maps(Map<String, Object?> map, String key) =>
    _list(map, key).map((Object? item) {
      if (item is Map<String, Object?>) return item;
      throw FormatException('$key 항목이 객체가 아님', item);
    });

T? _opt<T>(Map<String, Object?> map, String key) {
  final Object? v = map[key];
  if (v == null || v is T) return v as T?;
  throw FormatException('$key 형식 오류', v);
}

T _req<T>(Map<String, Object?> map, String key) =>
    _opt<T>(map, key) ?? (throw FormatException('$key 필드가 없음'));

int _int(Map<String, Object?> map, String key) => _req<int>(map, key);
int? _optInt(Map<String, Object?> map, String key) => _opt<int>(map, key);
double _double(Map<String, Object?> map, String key) =>
    _req<num>(map, key).toDouble();
double? _optDouble(Map<String, Object?> map, String key) =>
    _opt<num>(map, key)?.toDouble();
String _string(Map<String, Object?> map, String key) => _req<String>(map, key);
bool _bool(Map<String, Object?> map, String key) => _req<bool>(map, key);

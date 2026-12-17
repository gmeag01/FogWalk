import 'package:drift/drift.dart';

/// 1. 걸어서 해금한 칸 (H3 res 10) — 설계 5-3, 로드맵 5-4.
///
/// REAL/DEMO 세계를 완전히 분리하기 위해 `(cell_id, source)` 복합 PK를 사용한다.
@TableIndex(
  name: 'idx_visited_cell_bbox',
  columns: {#source, #centerLat, #centerLng},
)
@TableIndex(
  name: 'idx_visited_cell_dong',
  columns: {#source, #dongCode, #reachable},
)
class VisitedCells extends Table {
  @override
  String get tableName => 'visited_cell';

  IntColumn get cellId => integer().named('cell_id')();
  IntColumn get firstAt => integer().named('first_at')();
  TextColumn get source => text().withDefault(const Constant('REAL'))();
  TextColumn get dongCode => text().named('dong_code').nullable()();
  BoolColumn get reachable => boolean().withDefault(const Constant(true))();
  RealColumn get centerLat => real().named('center_lat')();
  RealColumn get centerLng => real().named('center_lng')();

  @override
  Set<Column<Object>> get primaryKey => {cellId, source};
}

/// 2. 차량·자전거 등으로 지나친 칸 (H3 res 9) — 설계 5-3, 로드맵 5-4.
class PassedCells extends Table {
  @override
  String get tableName => 'passed_cell';

  IntColumn get cellId => integer().named('cell_id')();
  IntColumn get firstAt => integer().named('first_at')();
  TextColumn get source => text().withDefault(const Constant('REAL'))();

  @override
  Set<Column<Object>> get primaryKey => {cellId, source};
}

/// 3. 보물 핀 — 설계 5-3 & 5-7 pin 컬럼 표 그대로 반영.
@TableIndex(
  name: 'idx_pin_source_active',
  columns: {#source, #deleted, #createdAt},
)
class Pins extends Table {
  @override
  String get tableName => 'pin';

  TextColumn get id => text()();
  TextColumn get source => text().withDefault(const Constant('REAL'))();
  IntColumn get createdAt => integer().named('created_at')();
  IntColumn get updatedAt => integer().named('updated_at')();
  BoolColumn get deleted => boolean().withDefault(const Constant(false))();
  TextColumn get pickMethod => text().named('pick_method')();
  RealColumn get lat => real()();
  RealColumn get lng => real()();
  RealColumn get accuracyM => real().named('accuracy_m').nullable()();
  IntColumn get fixedAt => integer().named('fixed_at').nullable()();
  BoolColumn get adjusted => boolean().nullable()();
  TextColumn get placeName => text().named('place_name').nullable()();
  IntColumn get cellId => integer().named('cell_id')();
  TextColumn get dongCode => text().named('dong_code').nullable()();
  TextColumn get memo => text().withDefault(const Constant(''))();
  TextColumn get photoPath => text().named('photo_path').nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// 4. 해금 판정용 최근 원시 위치 — 설계 5-3 (서버로 전송하지 않으며 단기 보관 후 정리).
@TableIndex(
  name: 'idx_track_point_source_time',
  columns: {#source, #recordedAt},
)
class TrackPoints extends Table {
  @override
  String get tableName => 'track_point';

  IntColumn get id => integer().autoIncrement()();
  TextColumn get source => text().withDefault(const Constant('REAL'))();
  IntColumn get recordedAt => integer().named('recorded_at')();
  RealColumn get lat => real()();
  RealColumn get lng => real()();
  RealColumn get accuracyM => real().named('accuracy_m')();
}

/// 5. 탐험 기록 세션 (탐험 ON~OFF 한 건) — 설계 5-3 & 5-7-1.
@TableIndex(
  name: 'idx_exploration_session_source_time',
  columns: {#source, #startedAt},
)
class ExplorationSessions extends Table {
  @override
  String get tableName => 'exploration_session';

  TextColumn get id => text()();
  TextColumn get source => text().withDefault(const Constant('REAL'))();
  IntColumn get startedAt => integer().named('started_at')();
  IntColumn get endedAt => integer().named('ended_at').nullable()();
  RealColumn get walkDistanceM =>
      real().named('walk_distance_m').withDefault(const Constant(0.0))();
  IntColumn get walkDurationS =>
      integer().named('walk_duration_s').withDefault(const Constant(0))();
  IntColumn get steps => integer().withDefault(const Constant(0))();
  IntColumn get newCells =>
      integer().named('new_cells').withDefault(const Constant(0))();
  TextColumn get dongGains =>
      text().named('dong_gains').withDefault(const Constant('{}'))();
  IntColumn get pinCount =>
      integer().named('pin_count').withDefault(const Constant(0))();
  IntColumn get updatedAt => integer().named('updated_at')();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// 6. 단순화한 도보 경로 (기기에만 보관, 공유 카드·기록 목록에 사용) — 설계 5-3.
class SessionRoutes extends Table {
  @override
  String get tableName => 'session_route';

  TextColumn get sessionId => text()
      .named('session_id')
      .references(ExplorationSessions, #id, onDelete: KeyAction.cascade)();
  TextColumn get encodedPoints => text().named('encoded_points')();

  @override
  Set<Column<Object>> get primaryKey => {sessionId};
}

/// 7. 앱 설정(온보딩 진행 상태, 데모 여부 등) — 설계 5-3.
class Settings extends Table {
  @override
  String get tableName => 'settings';

  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column<Object>> get primaryKey => {key};
}

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;

import '../flavor.dart';
import 'cell_hierarchy_resolver.dart';
import 'conquest_models.dart';
import 'wkb_geometry.dart';

/// 로드맵 5-5 `conquest.db` 읽기 전용 SQLite 에셋 로더.
///
/// 테이블 계약(로드맵 5-5):
/// - `meta(key TEXT PK, value TEXT)` — `version`
/// - `dong(dong_code TEXT PK, name TEXT, sigungu_code TEXT, sido_code TEXT, reachable_cells INTEGER, boundary BLOB)`
/// - `dong_candidate(cell_res7 INTEGER, dong_code TEXT)`
/// - `excluded_cell(cell INTEGER PK)` — 압축한 제외 칸 ID (res 5~10)
/// - `region(code TEXT PK, level TEXT, name TEXT, reachable_cells INTEGER, boundary BLOB)`
class ConquestAssetDb {
  ConquestAssetDb._(this._db, this._cellResolver, {this.wasUpdated = false});

  static const String defaultAssetPath = 'assets/conquest/conquest.db';
  static const int candidateParentRes = 7;
  static const int minExcludedParentRes = 5;
  static const int maxExcludedParentRes = 10;
  static const String versionAssetName = 'conquest.version';
  static const String supportedSchema = '1';

  /// 이번 실행에서 에셋을 새 버전으로 복사했는지 여부.
  final bool wasUpdated;

  final sqlite.Database _db;
  final CellHierarchyResolver _cellResolver;
  final Map<String, WkbBoundary> _dongBoundaryCache = <String, WkbBoundary>{};
  bool _closed = false;

  /// 이미 열려 있는 SQLite 인스턴스(테스트 또는 인메모리 DB)로 생성한다.
  factory ConquestAssetDb.fromDatabase({
    required sqlite.Database database,
    required CellHierarchyResolver cellResolver,
  }) {
    return ConquestAssetDb._(database, cellResolver);
  }

  /// 앱 에셋을 앱 내부 저장소로 복사한 뒤 읽기 전용으로 연다.
  ///
  /// 에셋 옆의 `conquest.version`(빌드 스크립트가 `meta.version`을 적은 파일)과
  /// 복사본의 `meta.version`이 다를 때만 큰 에셋을 읽어 덮어쓴다 (명세 4-3).
  /// 덮어쓰면 [wasUpdated]가 `true`이고, 호출한 쪽은 해금 칸의 행정동을 다시 계산한다.
  static Future<ConquestAssetDb> openFromAsset({
    required CellHierarchyResolver cellResolver,
    String assetPath = defaultAssetPath,
    String localFileName = 'conquest.db',
  }) async {
    final String assetVersion = (await rootBundle.loadString(
      p.join(p.dirname(assetPath), versionAssetName),
    )).trim();

    final Directory supportDir = await getApplicationSupportDirectory();
    final File targetFile = File(p.join(supportDir.path, localFileName));

    final bool updated =
        !await targetFile.exists() ||
        _readMetaVersion(targetFile.path) != assetVersion;
    if (updated) {
      final ByteData data = await rootBundle.load(assetPath);
      await targetFile.parent.create(recursive: true);
      // 쓰다가 앱이 죽어도 반쯤 쓴 파일을 열지 않도록 임시 파일에 쓰고 바꾼다.
      final File tmp = File('${targetFile.path}.tmp');
      await tmp.writeAsBytes(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
        flush: true,
      );
      await tmp.rename(targetFile.path);
    }

    final sqlite.Database db = sqlite.sqlite3.open(
      targetFile.path,
      mode: sqlite.OpenMode.readOnly,
    );
    final String? schema = _metaValue(db, 'schema');
    if (schema != supportedSchema) {
      db.close();
      throw StateError('지원하지 않는 conquest.db schema: $schema');
    }
    return ConquestAssetDb._(db, cellResolver, wasUpdated: updated);
  }

  static String? _readMetaVersion(String path) {
    final sqlite.Database db = sqlite.sqlite3.open(
      path,
      mode: sqlite.OpenMode.readOnly,
    );
    try {
      return _metaValue(db, 'version');
    } on sqlite.SqliteException {
      return null; // 깨진 복사본은 다시 복사한다.
    } finally {
      db.close();
    }
  }

  static String? _metaValue(sqlite.Database db, String key) {
    final sqlite.ResultSet rows = db.select(
      'SELECT value FROM meta WHERE key = ? LIMIT 1',
      <Object?>[key],
    );
    return rows.isEmpty ? null : rows.first['value'] as String?;
  }

  /// 에셋을 연다. 개발 빌드와 데모 빌드에서만 실패 시 샘플 인메모리 DB로 대신하고,
  /// 실제 릴리스 빌드에서는 엉뚱한 정복률을 보여 주지 않도록 예외를 그대로 던진다.
  static Future<ConquestAssetDb> openAssetOrFallbackSample({
    required CellHierarchyResolver cellResolver,
    String assetPath = defaultAssetPath,
  }) async {
    try {
      return await openFromAsset(
        cellResolver: cellResolver,
        assetPath: assetPath,
      );
    } catch (e) {
      if (kReleaseMode && !isDemoBuild) rethrow;
      debugPrint('conquest.db를 열지 못해 샘플 DB를 씁니다: $e');
      return ConquestAssetDb.createSampleInMemory(cellResolver: cellResolver);
    }
  }

  /// `meta` 테이블의 `version` 값을 조회한다.
  String? getVersion() => _metaValue(_db, 'version');

  /// 설계 5-6: 칸의 부모(res 10→5)를 한 번의 색인 조회로 확인해 제외 칸 여부를 판정한다.
  bool isExcludedCell(int cellRes10) {
    final List<int> lineage = <int>[];
    for (int res = maxExcludedParentRes; res >= minExcludedParentRes; res--) {
      lineage.add(
        res == maxExcludedParentRes
            ? cellRes10
            : _cellResolver.parent(cellRes10, res),
      );
    }
    final String placeholders = List<String>.filled(
      lineage.length,
      '?',
    ).join(',');
    final sqlite.ResultSet rows = _db.select(
      'SELECT 1 FROM excluded_cell WHERE cell IN ($placeholders) LIMIT 1',
      lineage,
    );
    return rows.isNotEmpty;
  }

  /// 설계 5-6: `cellRes10`의 res 7 부모 칸으로 후보 행정동을 좁히고,
  /// 후보가 여럿일 때만 단순화한 WKB 경계 안에 칸 중심이 있는지 본다.
  DongInfo? findDongForCell({
    required int cellRes10,
    required double centerLat,
    required double centerLng,
  }) {
    final int res7Parent = _cellResolver.parent(cellRes10, candidateParentRes);
    final sqlite.ResultSet candidateRows = _db.select(
      '''
      SELECT d.dong_code, d.name, d.sigungu_code, d.sido_code,
             d.reachable_cells, d.boundary
      FROM dong_candidate c
      INNER JOIN dong d ON d.dong_code = c.dong_code
      WHERE c.cell_res7 = ?
      ''',
      <Object?>[res7Parent],
    );

    // 명세 4-3: 후보가 하나면 그대로 쓴다. 단순화한 경계 때문에 가장자리 칸이 빠지지 않게 한다.
    final bool onlyCandidate = candidateRows.length == 1;
    for (final sqlite.Row row in candidateRows) {
      final String dongCode = row['dong_code'] as String;
      final WkbBoundary? boundary = onlyCandidate
          ? null
          : _resolveDongBoundary(dongCode, row['boundary'] as Uint8List?);
      if (onlyCandidate ||
          (boundary != null && boundary.containsPoint(centerLat, centerLng))) {
        return DongInfo(
          dongCode: dongCode,
          name: row['name'] as String,
          sigunguCode: row['sigungu_code'] as String,
          sidoCode: row['sido_code'] as String,
          reachableCells: (row['reachable_cells'] as num).toInt(),
        );
      }
    }
    return null;
  }

  /// 좌표(lat, lng)로부터 res 10 칸을 계산해 행정동을 조회한다 (핀 저장 등).
  DongInfo? findDongForPoint({required double lat, required double lng}) {
    final int cellRes10 = _cellResolver.cellAt(lat, lng, 10);
    return findDongForCell(
      cellRes10: cellRes10,
      centerLat: lat,
      centerLng: lng,
    );
  }

  /// 행정동 코드로 행정동 메타데이터를 조회한다.
  DongInfo? getDong(String dongCode) {
    final sqlite.ResultSet rows = _db.select(
      '''
      SELECT dong_code, name, sigungu_code, sido_code, reachable_cells
      FROM dong
      WHERE dong_code = ?
      LIMIT 1
      ''',
      <Object?>[dongCode],
    );
    if (rows.isEmpty) {
      return null;
    }
    final sqlite.Row row = rows.first;
    return DongInfo(
      dongCode: row['dong_code'] as String,
      name: row['name'] as String,
      sigunguCode: row['sigungu_code'] as String,
      sidoCode: row['sido_code'] as String,
      reachableCells: (row['reachable_cells'] as num).toInt(),
    );
  }

  /// 전체 행정동 메타데이터 목록을 조회한다.
  List<DongInfo> getAllDongs() {
    final sqlite.ResultSet rows = _db.select('''
      SELECT dong_code, name, sigungu_code, sido_code, reachable_cells
      FROM dong
      ORDER BY dong_code ASC
      ''');
    return List<DongInfo>.unmodifiable(
      rows.map(
        (row) => DongInfo(
          dongCode: row['dong_code'] as String,
          name: row['name'] as String,
          sigunguCode: row['sigungu_code'] as String,
          sidoCode: row['sido_code'] as String,
          reachableCells: (row['reachable_cells'] as num).toInt(),
        ),
      ),
    );
  }

  /// 시·군·구 또는 시·도 지역 메타데이터 목록을 조회한다.
  List<RegionInfo> getRegions(RegionLevel level) {
    final sqlite.ResultSet rows = _db.select(
      '''
      SELECT code, level, name, reachable_cells
      FROM region
      WHERE level = ?
      ORDER BY code ASC
      ''',
      <Object?>[level.dbValue],
    );
    return List<RegionInfo>.unmodifiable(
      rows.map(
        (row) => RegionInfo(
          code: row['code'] as String,
          level: RegionLevel.fromDbValue(row['level'] as String),
          name: row['name'] as String,
          reachableCells: (row['reachable_cells'] as num).toInt(),
        ),
      ),
    );
  }

  /// A 파트 지역 밝기 렌더러에서 사용할 지역 경계 WKB를 조회한다.
  WkbBoundary? getRegionBoundary(String regionCode) {
    final sqlite.ResultSet rows = _db.select(
      'SELECT boundary FROM region WHERE code = ? LIMIT 1',
      <Object?>[regionCode],
    );
    if (rows.isEmpty) {
      return null;
    }
    final Uint8List? blob = rows.first['boundary'] as Uint8List?;
    if (blob == null || blob.isEmpty) {
      return null;
    }
    return WkbCodec.decode(blob);
  }

  WkbBoundary? _resolveDongBoundary(String dongCode, Uint8List? rawBlob) {
    final WkbBoundary? cached = _dongBoundaryCache[dongCode];
    if (cached != null) {
      return cached;
    }
    if (rawBlob == null || rawBlob.isEmpty) {
      return null;
    }
    final WkbBoundary parsed = WkbCodec.decode(rawBlob);
    _dongBoundaryCache[dongCode] = parsed;
    return parsed;
  }

  void close() {
    if (!_closed) {
      _closed = true;
      _dongBoundaryCache.clear();
      _db.close();
    }
  }

  /// 로드맵 5-5 스키마와 동일한 SQLite 테이블을 생성한다 (테스트·샘플 빌더 공용).
  static void createSchema(sqlite.Database db) {
    db.execute('''
      CREATE TABLE meta (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      );
      CREATE TABLE dong (
        dong_code TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        sigungu_code TEXT NOT NULL,
        sido_code TEXT NOT NULL,
        reachable_cells INTEGER NOT NULL,
        boundary BLOB NOT NULL
      );
      CREATE INDEX idx_dong_sigungu ON dong(sigungu_code);
      CREATE TABLE dong_candidate (
        cell_res7 INTEGER NOT NULL,
        dong_code TEXT NOT NULL
      );
      CREATE INDEX idx_dong_candidate_res7 ON dong_candidate(cell_res7);
      CREATE TABLE excluded_cell (
        cell INTEGER PRIMARY KEY
      );
      CREATE TABLE region (
        code TEXT PRIMARY KEY,
        level TEXT NOT NULL,
        name TEXT NOT NULL,
        reachable_cells INTEGER NOT NULL,
        boundary BLOB NOT NULL
      );
      CREATE INDEX idx_region_level ON region(level);
    ''');
  }

  /// D 파트의 전국 `conquest.db` 산출물 이전 단계에서 앱 UI와 계산을 검증하기 위한
  /// 서울 성수동·역삼동·광화문 샘플 인메모리 DB를 생성한다.
  static ConquestAssetDb createSampleInMemory({
    required CellHierarchyResolver cellResolver,
  }) {
    final sqlite.Database db = sqlite.sqlite3.openInMemory();
    createSchema(db);

    db.execute(
      "INSERT INTO meta (key, value) VALUES ('version', 'sample-20261216+dev'), ('schema', '1')",
    );

    final List<
      ({
        String dongCode,
        String name,
        String sigunguCode,
        String sigunguName,
        String sidoCode,
        String sidoName,
        int reachableCells,
        double minLat,
        double maxLat,
        double minLng,
        double maxLng,
      })
    >
    sampleDongs = [
      (
        dongCode: '1120069000',
        name: '성수2가3동',
        sigunguCode: '11200',
        sigunguName: '성동구',
        sidoCode: '11',
        sidoName: '서울특별시',
        reachableCells: 10,
        minLat: 37.5400,
        maxLat: 37.5520,
        minLng: 127.0480,
        maxLng: 127.0660,
      ),
      (
        dongCode: '1168064000',
        name: '역삼1동',
        sigunguCode: '11680',
        sigunguName: '강남구',
        sidoCode: '11',
        sidoName: '서울특별시',
        reachableCells: 20,
        minLat: 37.4920,
        maxLat: 37.5080,
        minLng: 127.0240,
        maxLng: 127.0440,
      ),
      (
        dongCode: '1111061500',
        name: '종로1·2·3·4가동',
        sigunguCode: '11110',
        sigunguName: '종로구',
        sidoCode: '11',
        sidoName: '서울특별시',
        reachableCells: 16,
        minLat: 37.5650,
        maxLat: 37.5800,
        minLng: 126.9700,
        maxLng: 126.9950,
      ),
    ];

    final Map<String, int> sigunguTotals = <String, int>{};
    final Map<String, String> sigunguNames = <String, String>{};
    int seoulTotal = 0;

    for (final d in sampleDongs) {
      final Uint8List wkb = WkbCodec.encodePolygon(<GeoPoint>[
        (lat: d.minLat, lng: d.minLng),
        (lat: d.minLat, lng: d.maxLng),
        (lat: d.maxLat, lng: d.maxLng),
        (lat: d.maxLat, lng: d.minLng),
        (lat: d.minLat, lng: d.minLng),
      ]);

      db.execute(
        '''
        INSERT INTO dong (dong_code, name, sigungu_code, sido_code, reachable_cells, boundary)
        VALUES (?, ?, ?, ?, ?, ?)
        ''',
        <Object?>[
          d.dongCode,
          d.name,
          d.sigunguCode,
          d.sidoCode,
          d.reachableCells,
          wkb,
        ],
      );

      // 사각형 내부 샘플 점들의 res 7 부모들을 dong_candidate에 등록
      final Set<int> res7Parents = <int>{};
      for (double lat = d.minLat; lat <= d.maxLat + 0.0001; lat += 0.002) {
        for (double lng = d.minLng; lng <= d.maxLng + 0.0001; lng += 0.002) {
          final int cell10 = cellResolver.cellAt(lat, lng, 10);
          res7Parents.add(cellResolver.parent(cell10, candidateParentRes));
        }
      }
      for (final int p7 in res7Parents) {
        db.execute(
          'INSERT INTO dong_candidate (cell_res7, dong_code) VALUES (?, ?)',
          <Object?>[p7, d.dongCode],
        );
      }

      sigunguTotals[d.sigunguCode] =
          (sigunguTotals[d.sigunguCode] ?? 0) + d.reachableCells;
      sigunguNames[d.sigunguCode] = d.sigunguName;
      seoulTotal += d.reachableCells;
    }

    final Uint8List emptyPoly = WkbCodec.encodePolygon(const <GeoPoint>[
      (lat: 37.4, lng: 126.8),
      (lat: 37.4, lng: 127.2),
      (lat: 37.7, lng: 127.2),
      (lat: 37.7, lng: 126.8),
      (lat: 37.4, lng: 126.8),
    ]);

    for (final entry in sigunguTotals.entries) {
      db.execute(
        '''
        INSERT INTO region (code, level, name, reachable_cells, boundary)
        VALUES (?, 'sigungu', ?, ?, ?)
        ''',
        <Object?>[entry.key, sigunguNames[entry.key]!, entry.value, emptyPoly],
      );
    }

    db.execute(
      '''
      INSERT INTO region (code, level, name, reachable_cells, boundary)
      VALUES ('11', 'sido', '서울특별시', ?, ?)
      ''',
      <Object?>[seoulTotal, emptyPoly],
    );

    return ConquestAssetDb._(db, cellResolver);
  }
}

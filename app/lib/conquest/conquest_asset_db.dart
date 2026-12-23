import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;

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
  ConquestAssetDb._(this._db, this._cellResolver);

  static const String defaultAssetPath = 'assets/conquest/conquest.db';
  static const String defaultVersionAssetPath =
      'assets/conquest/conquest.version';
  static const int candidateParentRes = 7;
  static const int minExcludedParentRes = 5;
  static const int maxExcludedParentRes = 10;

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

  /// 디스크 경로의 읽기 전용 SQLite 파일(`conquest.db`)을 직접 연다.
  static ConquestAssetDb openFromFile({
    required String filePath,
    required CellHierarchyResolver cellResolver,
  }) {
    final sqlite.Database db = sqlite.sqlite3.open(
      filePath,
      mode: sqlite.OpenMode.readOnly,
    );
    return ConquestAssetDb._(db, cellResolver);
  }

  /// 앱 에셋(`assets/conquest/conquest.db`)을 앱 내부 저장소로 복사한 뒤 읽기 전용으로 연다.
  ///
  /// `conquest.version`이 로컬 캐시 버전과 일치하면 53MB 에셋을 다시 읽지 않고
  /// 기존 복사본을 즉시 열어 앱 초기 구동 지연을 방지한다.
  static Future<ConquestAssetDb> openFromAsset({
    required CellHierarchyResolver cellResolver,
    String assetPath = defaultAssetPath,
    String versionAssetPath = defaultVersionAssetPath,
    String localFileName = 'conquest.db',
  }) async {
    final Directory supportDir = await getApplicationSupportDirectory();
    final File targetFile = File(p.join(supportDir.path, localFileName));
    final File versionFile = File('${targetFile.path}.version');

    String? bundledVersion;
    try {
      bundledVersion = (await rootBundle.loadString(versionAssetPath)).trim();
    } catch (_) {
      bundledVersion = null;
    }

    final bool targetExists =
        await targetFile.exists() && await targetFile.length() > 0;
    if (targetExists && bundledVersion != null && await versionFile.exists()) {
      final String cachedVersion = (await versionFile.readAsString()).trim();
      if (cachedVersion == bundledVersion) {
        return openFromFile(
          filePath: targetFile.path,
          cellResolver: cellResolver,
        );
      }
    }

    final ByteData data = await rootBundle.load(assetPath);
    final Uint8List assetBytes = data.buffer.asUint8List(
      data.offsetInBytes,
      data.lengthInBytes,
    );

    if (!targetExists ||
        bundledVersion != null ||
        await targetFile.length() != assetBytes.length) {
      await targetFile.parent.create(recursive: true);
      final File tempFile = File('${targetFile.path}.tmp');
      await tempFile.writeAsBytes(assetBytes, flush: true);
      if (await targetFile.exists()) {
        await targetFile.delete();
      }
      await tempFile.rename(targetFile.path);
      if (bundledVersion != null) {
        await versionFile.writeAsString(bundledVersion, flush: true);
      }
    }

    return openFromFile(filePath: targetFile.path, cellResolver: cellResolver);
  }

  /// 에셋이 있으면 열고, 아직 없으면 로컬 검증용 샘플 인메모리 DB를 열어 반환한다.
  static Future<ConquestAssetDb> openAssetOrFallbackSample({
    required CellHierarchyResolver cellResolver,
    String assetPath = defaultAssetPath,
  }) async {
    try {
      return await openFromAsset(
        cellResolver: cellResolver,
        assetPath: assetPath,
      );
    } catch (_) {
      return ConquestAssetDb.createSampleInMemory(cellResolver: cellResolver);
    }
  }

  /// `meta` 테이블의 `version` 값을 조회한다.
  String? getVersion() {
    final sqlite.ResultSet rows = _db.select(
      "SELECT value FROM meta WHERE key = 'version' LIMIT 1",
    );
    if (rows.isEmpty) {
      return null;
    }
    return rows.first['value'] as String?;
  }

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

  /// 설계 5-6: `cellRes10`의 res 7 부모 칸으로 후보 행정동을 좁힌 뒤
  /// 단순화한 WKB 행정동 경계 내부 포함 여부를 판정한다.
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

    for (final sqlite.Row row in candidateRows) {
      final String dongCode = row['dong_code'] as String;
      final WkbBoundary? boundary = _resolveDongBoundary(
        dongCode,
        row['boundary'] as Uint8List?,
      );
      if (boundary != null && boundary.containsPoint(centerLat, centerLng)) {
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

  /// 행정동 경계. 지역 정복률 화면의 동네 그림에 쓴다.
  WkbBoundary? getDongBoundary(String dongCode) {
    final sqlite.ResultSet rows = _db.select(
      'SELECT boundary FROM dong WHERE dong_code = ? LIMIT 1',
      <Object?>[dongCode],
    );
    return rows.isEmpty
        ? null
        : _resolveDongBoundary(dongCode, rows.first['boundary'] as Uint8List?);
  }

  /// 동 이름 옆에 쓰는 시·군·구 이름. 구 이름은 여러 시에 있어 "서울 종로구"처럼 시를 붙인다.
  String regionLabel({required String sigunguCode, required String sidoCode}) {
    String name(String code) {
      final sqlite.ResultSet rows = _db.select(
        'SELECT name FROM region WHERE code = ? LIMIT 1',
        <Object?>[code],
      );
      return rows.isEmpty ? '' : rows.first['name'] as String;
    }

    final String sigungu = name(sigunguCode);
    final String sido = name(sidoCode);
    if (!sido.endsWith('시')) return sigungu;
    final String city = sido.replaceFirst(RegExp(r'(통합특별|특별자치|특별|광역)시$'), '');
    return sigungu.startsWith(city) ? sigungu : '$city $sigungu';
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
      "INSERT INTO meta (key, value) VALUES ('version', 'sample-20261216+dev')",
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

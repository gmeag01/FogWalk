import 'dart:io';

import 'package:app/conquest/cell_hierarchy_resolver.dart';
import 'package:app/conquest/conquest_asset_db.dart';
import 'package:app/conquest/conquest_models.dart';
import 'package:app/conquest/conquest_service.dart';
import 'package:app/data/database/app_database.dart';
import 'package:app/data/models/data_source_mode.dart';
import 'package:app/data/repositories/cell_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;

/// 호스트 테스트(Windows/Linux CI)에서 `h3.dll` 없이 실제 `conquest.db`의
/// H3 v4 칸 ID·계층 조회를 검증하기 위한 경량 Resolver.
final class _FixedHierarchyResolver implements CellHierarchyResolver {
  const _FixedHierarchyResolver({
    required this.seongsuRes10,
    required this.seongsuRes7,
    required this.excludedRes10,
    required this.excludedAncestor,
  });

  final int seongsuRes10;
  final int seongsuRes7;
  final int excludedRes10;
  final int excludedAncestor;

  @override
  int cellAt(double lat, double lng, int res) {
    if (res == 10 && (lat - 37.5446).abs() < 0.001) {
      return seongsuRes10;
    }
    return excludedRes10;
  }

  @override
  int parent(int cell, int res) {
    if (cell == seongsuRes10 && res == 7) {
      return seongsuRes7;
    }
    if (cell == excludedRes10 && res == 5) {
      return excludedAncestor;
    }
    return cell;
  }

  @override
  ({double lat, double lng}) center(int cell) => (lat: 37.5446, lng: 127.0557);
}

void main() {
  test('전국 conquest.db 에셋의 버전·후보동·제외 칸·정복률 집계가 정상 동작한다', () async {
    final File dbFile = File('assets/conquest/conquest.db');
    final File versionFile = File('assets/conquest/conquest.version');
    expect(dbFile.existsSync(), isTrue);
    expect(versionFile.existsSync(), isTrue);

    // 실제 전국 DB에서 성수동 res 7 후보 칸과 제외 칸 ID 1건씩 샘플링
    final sqlite.Database probe = sqlite.sqlite3.open(
      dbFile.path,
      mode: sqlite.OpenMode.readOnly,
    );
    final sqlite.Row seongsuRow = probe.select('''
      SELECT d.dong_code, d.name, d.reachable_cells, c.cell_res7
      FROM dong d
      INNER JOIN dong_candidate c ON c.dong_code = d.dong_code
      WHERE d.name LIKE '%성수2가3동%'
      LIMIT 1
    ''').first;
    final int seongsuRes7 = (seongsuRow['cell_res7'] as num).toInt();
    final String seongsuCode = seongsuRow['dong_code'] as String;
    final int excludedId =
        (probe.select('SELECT cell FROM excluded_cell LIMIT 1').first['cell']
                as num)
            .toInt();
    probe.close();

    const int seongsuCell10 = 1000000001;
    const int excludedCell10 = 2000000002;
    final _FixedHierarchyResolver resolver = _FixedHierarchyResolver(
      seongsuRes10: seongsuCell10,
      seongsuRes7: seongsuRes7,
      excludedRes10: excludedCell10,
      excludedAncestor: excludedId,
    );

    final ConquestAssetDb assetDb = ConquestAssetDb.openFromFile(
      filePath: dbFile.path,
      cellResolver: resolver,
    );
    final AppDatabase appDb = AppDatabase.inMemory();
    final ConquestService conquestService = ConquestService(
      cellRepository: CellRepository(appDb),
      assetDb: assetDb,
    );

    addTearDown(() async {
      assetDb.close();
      await appDb.close();
    });

    // 1. meta.version이 conquest.version 파일과 일치한다.
    expect(assetDb.getVersion(), versionFile.readAsStringSync().trim());

    // 2. 성수2가3동 메타데이터 및 후보·경계 조회가 동작한다.
    final DongInfo? dongInfo = assetDb.getDong(seongsuCode);
    expect(dongInfo, isNotNull);
    expect(dongInfo!.name, contains('성수2가3동'));
    expect(dongInfo.reachableCells, greaterThan(0));

    // 3. excluded_cell 색인 조회로 제외 칸을 판정한다.
    expect(assetDb.isExcludedCell(seongsuCell10), isFalse);
    expect(assetDb.isExcludedCell(excludedCell10), isTrue);

    // 4. ConquestService가 전국 DB 기준으로 해금 칸과 정복률을 집계한다.
    final res = await conquestService.recordUnlockedCell(
      cellRes10: seongsuCell10,
      firstAtMs: 1000,
      source: DataSourceMode.real,
      centerLat: 37.5446,
      centerLng: 127.0557,
    );
    expect(res.isNewlyUnlocked, isTrue);

    final DongConquestProgress? progress = await conquestService
        .getDongProgress(dongCode: seongsuCode, source: DataSourceMode.real);
    expect(progress, isNotNull);
    expect(progress!.totalReachableCells, dongInfo.reachableCells);
  });
}

import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'tables.dart';

part 'app_database.g.dart';

/// S4: 안개 탐험 지도 로컬 SQLite(Drift) 데이터베이스.
///
/// 설계 5-3 및 로드맵 5-4의 7개 테이블을 관리한다.
@DriftDatabase(
  tables: [
    VisitedCells,
    PassedCells,
    Pins,
    TrackPoints,
    ExplorationSessions,
    SessionRoutes,
    Settings,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.executor);

  /// 앱 전용 문서 디렉터리에 SQLite 파일을 생성/오픈한다.
  factory AppDatabase.openLocal({String fileName = 'fog_explorer.sqlite'}) {
    return AppDatabase(
      LazyDatabase(() async {
        final Directory docsDir = await getApplicationDocumentsDirectory();
        final File file = File(p.join(docsDir.path, fileName));
        return NativeDatabase.createInBackground(file);
      }),
    );
  }

  /// 테스트 및 임시 검증용 인메모리 DB를 생성한다.
  factory AppDatabase.inMemory() {
    return AppDatabase(NativeDatabase.memory());
  }

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (Migrator m) async {
      await m.createAll();
    },
    beforeOpen: (OpeningDetails details) async {
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );
}

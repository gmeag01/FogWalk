import 'dart:io';

import 'package:app/conquest/cell_hierarchy_resolver.dart';
import 'package:app/conquest/conquest_asset_db.dart';
import 'package:app/data/database/app_database.dart';
import 'package:app/data/models/data_source_mode.dart';
import 'package:app/data/repositories/pin_repository.dart';
import 'package:app/pins/naver_map_launcher.dart';
import 'package:app/pins/pin_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late ConquestAssetDb conquestDb;
  late PinService pinService;
  late Directory tempDocsDir;

  setUp(() async {
    db = AppDatabase.inMemory();
    const resolver = GridCellHierarchyResolver();
    conquestDb = ConquestAssetDb.createSampleInMemory(cellResolver: resolver);
    tempDocsDir = await Directory.systemTemp.createTemp('fog_pin_test_');
    pinService = PinService(
      pinRepository: PinRepository(db),
      conquestAssetDb: conquestDb,
      cellResolver: resolver,
      appDocumentsDirectoryProvider: () async => tempDocsDir,
    );
  });

  tearDown(() async {
    conquestDb.close();
    await db.close();
    if (await tempDocsDir.exists()) {
      await tempDocsDir.delete(recursive: true);
    }
  });

  test('사진을 바꾸거나 지우면 이전 사진 파일을 지운다', () async {
    final File first = File('${tempDocsDir.path}/a.jpg');
    final File second = File('${tempDocsDir.path}/b.jpg');
    await first.writeAsBytes(const <int>[1]);
    await second.writeAsBytes(const <int>[2]);

    final Pin pin = await pinService.createPin(
      source: DataSourceMode.real,
      pickMethod: PinPickMethod.longPress,
      lat: 37.5446,
      lng: 127.0557,
      sourcePhotoFilePath: first.path,
    );
    final File oldStored = (await pinService.resolvePhotoFile(pin.photoPath))!;

    await pinService.updatePin(
      pinId: pin.id,
      newSourcePhotoFilePath: second.path,
    );
    expect(await oldStored.exists(), isFalse);

    final String? newPath = (await PinRepository(db).getPinById(pin.id))!
        .photoPath;
    final File newStored = (await pinService.resolvePhotoFile(newPath))!;
    await pinService.updatePin(pinId: pin.id, removePhoto: true);
    expect(await newStored.exists(), isFalse);
  });

  test('핀 3가지 저장 방식, 사진 상대 경로 복사, 다이어리 제목 폴백 검증', () async {
    final File dummyPhoto = File('${tempDocsDir.path}/camera_raw.jpg');
    await dummyPhoto.writeAsBytes(const <int>[1, 2, 3, 4]);

    final int ts = DateTime(2026, 12, 31, 14, 30).millisecondsSinceEpoch;

    // 1. 길게 누르기 (이름 없음 -> "성수2가3동 · 2026.12.31" 폴백)
    final Pin longPressPin = await pinService.createPin(
      source: DataSourceMode.real,
      pickMethod: PinPickMethod.longPress,
      lat: 37.5446,
      lng: 127.0557,
      memo: '첫 줄 메모\n둘째 줄 메모',
      sourcePhotoFilePath: dummyPhoto.path,
      createdAtMs: ts,
    );
    expect(longPressPin.dongCode, '1120069000');
    expect(longPressPin.accuracyM, isNull); // MY_LOCATION 전용 컬럼
    expect(longPressPin.photoPath, startsWith('pin_photos'));
    final File? storedFile = await pinService.resolvePhotoFile(
      longPressPin.photoPath,
    );
    expect(storedFile, isNotNull);

    // 2. 장소 아이콘 (이름 있음)
    await pinService.createPin(
      source: DataSourceMode.real,
      pickMethod: PinPickMethod.symbol,
      lat: 37.5450,
      lng: 127.0560,
      placeName: '서울숲 카페',
      createdAtMs: ts + 1000,
    );

    // 3. 지금 내 위치 (accuracy/fixedAt/adjusted 저장)
    final Pin myLocPin = await pinService.createPin(
      source: DataSourceMode.real,
      pickMethod: PinPickMethod.myLocation,
      lat: 37.5455,
      lng: 127.0565,
      accuracyM: 9.2,
      fixedAtMs: ts + 2000,
      adjusted: false,
      createdAtMs: ts + 2000,
    );
    expect(myLocPin.accuracyM, 9.2);
    expect(myLocPin.fixedAt, ts + 2000);
    expect(myLocPin.adjusted, isFalse);

    final List<PinViewItem> active = await pinService.getActivePins(
      DataSourceMode.real,
    );
    expect(active.length, 3);
    // 최신순 정렬
    expect(active[1].displayTitle, '서울숲 카페');
    expect(active[2].displayTitle, '성수2가3동 · 2026.12.31');
    expect(active[2].memoPreview, '첫 줄 메모');

    // 소프트 삭제 시 활성 목록에서 제외
    await pinService.deletePin(longPressPin.id);
    expect((await pinService.getActivePins(DataSourceMode.real)).length, 2);
  });

  test('네이버 지도 도보 길찾기 URL 스킴 및 웹 폴백 생성 검증', () {
    final Uri appUri = NaverMapLauncher.buildAppWalkRouteUri(
      destLat: 37.5446,
      destLng: 127.0557,
      destName: '성수 카페',
    );
    expect(appUri.scheme, 'nmap');
    expect(appUri.host, 'route');
    expect(appUri.path, '/walk');
    expect(appUri.queryParameters['dlat'], '37.5446000');
    expect(appUri.queryParameters['dlng'], '127.0557000');
    expect(appUri.queryParameters['dname'], '성수 카페');

    final Uri webUri = NaverMapLauncher.buildWebFallbackUri(
      destLat: 37.5446,
      destLng: 127.0557,
      destName: '성수 카페',
    );
    expect(webUri.scheme, 'https');
    expect(webUri.host, 'map.naver.com');
  });
}

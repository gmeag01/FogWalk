import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import '../conquest/cell_hierarchy_resolver.dart';
import '../conquest/conquest_asset_db.dart';
import '../conquest/conquest_models.dart';
import '../data/database/app_database.dart';
import '../data/models/data_source_mode.dart';
import '../data/repositories/pin_repository.dart';

/// 핀 + 행정동 표시 이름을 묶어 다이어리 UI에 전달하는 불변 뷰 모델.
final class PinViewItem {
  const PinViewItem({required this.pin, required this.dongName});

  final Pin pin;
  final String? dongName;

  /// 설계 5-7: 장소 이름이 있으면 이름을, 없으면 "행정동 이름 + 날짜"를 제목으로 보여준다.
  String get displayTitle {
    final String? name = pin.placeName?.trim();
    if (name != null && name.isNotEmpty) {
      return name;
    }
    final DateTime dt = DateTime.fromMillisecondsSinceEpoch(pin.createdAt);
    final String dateText =
        '${dt.year}.${dt.month.toString().padLeft(2, '0')}.${dt.day.toString().padLeft(2, '0')}';
    final String area = (dongName != null && dongName!.isNotEmpty)
        ? dongName!
        : '저장한 장소';
    return '$area · $dateText';
  }

  /// 메모 첫 줄 미리보기.
  String get memoPreview {
    final String trimmed = pin.memo.trim();
    if (trimmed.isEmpty) {
      return '';
    }
    return trimmed.split('\n').first;
  }

  PinPickMethod get pickMethod => PinPickMethod.fromDbValue(pin.pickMethod);
}

/// S7: 보물 핀 저장·수정·삭제 및 사진 파일 관리 서비스 (설계 5-7).
///
/// - 네트워크 없이 기기 내부에서 동작한다.
/// - 핀 저장은 칸 해금과 연결하지 않는다(설계 5-7 Step 6).
/// - 사진은 앱 전용 폴더(`pin_photos/`)로 복사한 뒤 상대 경로만 DB에 저장한다.
class PinService {
  PinService({
    required this.pinRepository,
    required this.conquestAssetDb,
    required this.cellResolver,
    Uuid? uuid,
    Future<Directory> Function()? appDocumentsDirectoryProvider,
  }) : _uuid = uuid ?? const Uuid(),
       _appDocumentsDirectoryProvider =
           appDocumentsDirectoryProvider ?? getApplicationDocumentsDirectory;

  static const String photoSubDirName = 'pin_photos';

  final PinRepository pinRepository;
  final ConquestAssetDb conquestAssetDb;
  final CellHierarchyResolver cellResolver;
  final Uuid _uuid;
  final Future<Directory> Function() _appDocumentsDirectoryProvider;

  /// 새 보물 핀을 저장한다 (LONG_PRESS / SYMBOL / MY_LOCATION 모두 지원).
  Future<Pin> createPin({
    required DataSourceMode source,
    required PinPickMethod pickMethod,
    required double lat,
    required double lng,
    double? accuracyM,
    int? fixedAtMs,
    bool? adjusted,
    String? placeName,
    String memo = '',
    String? sourcePhotoFilePath,
    int? createdAtMs,
  }) async {
    final String id = _uuid.v4();
    final int nowMs = createdAtMs ?? DateTime.now().millisecondsSinceEpoch;
    final int cellRes10 = cellResolver.cellAt(lat, lng, 10);
    final DongInfo? dong = conquestAssetDb.findDongForCell(
      cellRes10: cellRes10,
      centerLat: lat,
      centerLng: lng,
    );

    String? storedRelativePhotoPath;
    if (sourcePhotoFilePath != null && sourcePhotoFilePath.isNotEmpty) {
      storedRelativePhotoPath = await copyPhotoToAppStorage(
        pinId: id,
        sourceFilePath: sourcePhotoFilePath,
      );
    }

    final String? normalizedName =
        (placeName != null && placeName.trim().isNotEmpty)
        ? placeName.trim()
        : null;

    return pinRepository.insertPin(
      id: id,
      source: source,
      createdAtMs: nowMs,
      pickMethod: pickMethod,
      lat: lat,
      lng: lng,
      cellId: cellRes10,
      accuracyM: pickMethod == PinPickMethod.myLocation ? accuracyM : null,
      fixedAtMs: pickMethod == PinPickMethod.myLocation ? fixedAtMs : null,
      adjusted: pickMethod == PinPickMethod.myLocation ? adjusted : null,
      placeName: normalizedName,
      dongCode: dong?.dongCode,
      memo: memo.trim(),
      photoPath: storedRelativePhotoPath,
    );
  }

  /// 기존 핀의 장소명·메모·사진을 수정한다.
  Future<bool> updatePin({
    required String pinId,
    String? placeName,
    String? memo,
    String? newSourcePhotoFilePath,
    bool removePhoto = false,
    int? updatedAtMs,
  }) async {
    final int nowMs = updatedAtMs ?? DateTime.now().millisecondsSinceEpoch;
    String? newRelativePath;
    if (newSourcePhotoFilePath != null && newSourcePhotoFilePath.isNotEmpty) {
      newRelativePath = await copyPhotoToAppStorage(
        pinId: pinId,
        sourceFilePath: newSourcePhotoFilePath,
      );
    }

    final String? oldPhotoPath = (await pinRepository.getPinById(pinId))
        ?.photoPath;
    final bool updated = await pinRepository.updatePin(
      id: pinId,
      updatedAtMs: nowMs,
      placeName: placeName?.trim(),
      memo: memo?.trim(),
      photoPath: newRelativePath,
      clearPhotoPath: removePhoto,
    );
    // DB가 바뀐 뒤에만 이전 사진을 지운다. 순서가 반대면 실패 시 사진만 사라진다.
    if (updated && (newRelativePath != null || removePhoto)) {
      final File? oldFile = await resolvePhotoFile(oldPhotoPath);
      if (oldFile != null && oldPhotoPath != newRelativePath) {
        await oldFile.delete();
      }
    }
    return updated;
  }

  /// 핀을 소프트 삭제한다 (`deleted = true`).
  Future<bool> deletePin(String pinId, {int? deletedAtMs}) {
    return pinRepository.softDeletePin(
      id: pinId,
      updatedAtMs: deletedAtMs ?? DateTime.now().millisecondsSinceEpoch,
    );
  }

  /// 활성 핀 목록을 행정동 이름과 함께 최신순으로 감시한다.
  Stream<List<PinViewItem>> watchActivePins(DataSourceMode source) {
    return pinRepository.watchActivePins(source).map(_decoratePins);
  }

  /// 활성 핀 목록을 한 번 조회한다.
  Future<List<PinViewItem>> getActivePins(DataSourceMode source) async {
    final List<Pin> pins = await pinRepository.getActivePins(source);
    return _decoratePins(pins);
  }

  List<PinViewItem> _decoratePins(List<Pin> pins) {
    return List<PinViewItem>.unmodifiable(
      pins.map((Pin pin) {
        final String? dongCode = pin.dongCode;
        final String? dongName = dongCode != null
            ? conquestAssetDb.getDong(dongCode)?.name
            : null;
        return PinViewItem(pin: pin, dongName: dongName);
      }),
    );
  }

  /// 촬영/선택한 사진을 앱 전용 폴더(`pin_photos/`)로 복사하고 상대 경로를 반환한다.
  Future<String> copyPhotoToAppStorage({
    required String pinId,
    required String sourceFilePath,
  }) async {
    final File sourceFile = File(sourceFilePath);
    if (!await sourceFile.exists()) {
      throw FileSystemException('사진 파일을 찾을 수 없습니다.', sourceFilePath);
    }

    final Directory docsDir = await _appDocumentsDirectoryProvider();
    final Directory photoDir = Directory(p.join(docsDir.path, photoSubDirName));
    if (!await photoDir.exists()) {
      await photoDir.create(recursive: true);
    }

    final String ext = p.extension(sourceFilePath).isNotEmpty
        ? p.extension(sourceFilePath)
        : '.jpg';
    final String fileName =
        '${pinId}_${DateTime.now().millisecondsSinceEpoch}$ext';
    final String relativePath = p.join(photoSubDirName, fileName);
    final String destPath = p.join(docsDir.path, relativePath);

    await sourceFile.copy(destPath);
    return relativePath;
  }

  /// DB에 저장된 상대 경로를 실제 파일 경로로 복원한다.
  Future<File?> resolvePhotoFile(String? relativePhotoPath) async {
    if (relativePhotoPath == null || relativePhotoPath.isEmpty) {
      return null;
    }
    final Directory docsDir = await _appDocumentsDirectoryProvider();
    final File file = File(p.join(docsDir.path, relativePhotoPath));
    return await file.exists() ? file : null;
  }
}

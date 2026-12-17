import '../data/models/data_source_mode.dart';
import '../data/repositories/cell_repository.dart';
import 'conquest_asset_db.dart';
import 'conquest_models.dart';

/// S6(앱 쪽): 행정동·시군구·시도 정복률 계산 및 해금 칸 메타데이터 판정 서비스.
///
/// 설계 5-6 규칙:
/// - 분모: `conquest.db`에 저장된 행정동별 "갈 수 있는 칸(`reachable_cells`)" 수
/// - 분자: 해금된 칸(`visited_cell`) 중 `reachable == true`인 칸만 해당 행정동에 집계
/// - 제외: 지나친 칸(`passed_cell`), 갈 수 없는 칸(`excluded_cell`), 다른 모드의 칸(`REAL`/`DEMO` 격리)
class ConquestService {
  const ConquestService({required this.cellRepository, required this.assetDb});

  final CellRepository cellRepository;
  final ConquestAssetDb assetDb;

  /// 해금 시점에 칸의 행정동(`dong_code`)과 갈 수 있는 칸 여부(`reachable`)를 판정한다.
  ///
  /// `excluded_cell`(res 10→5 부모 포함)에 속하면 `reachable = false`로 반환한다.
  /// 안개는 걷히되 정복률 분자에는 포함되지 않는다(설계 5-6).
  CellConquestResolution resolveCell({
    required int cellRes10,
    required double centerLat,
    required double centerLng,
  }) {
    final bool excluded = assetDb.isExcludedCell(cellRes10);
    final DongInfo? dong = assetDb.findDongForCell(
      cellRes10: cellRes10,
      centerLat: centerLat,
      centerLng: centerLng,
    );
    return CellConquestResolution(
      dongCode: dong?.dongCode,
      dongName: dong?.name,
      reachable: !excluded,
    );
  }

  /// 해금 엔진의 `CellUnlocked` 이벤트를 받아 행정동/갈 수 있는 칸 여부를 판정한 뒤
  /// `visited_cell`에 저장한다.
  Future<({bool isNewlyUnlocked, CellConquestResolution resolution})>
  recordUnlockedCell({
    required int cellRes10,
    required int firstAtMs,
    required DataSourceMode source,
    required double centerLat,
    required double centerLng,
  }) async {
    final CellConquestResolution resolution = resolveCell(
      cellRes10: cellRes10,
      centerLat: centerLat,
      centerLng: centerLng,
    );
    final bool inserted = await cellRepository.recordUnlockedCell(
      cellId: cellRes10,
      firstAtMs: firstAtMs,
      source: source,
      centerLat: centerLat,
      centerLng: centerLng,
      dongCode: resolution.dongCode,
      reachable: resolution.reachable,
    );
    return (isNewlyUnlocked: inserted, resolution: resolution);
  }

  /// `conquest.db`가 새 버전으로 바뀌면 모든 해금 칸의 행정동과 갈 수 있는 칸 여부를 다시 구한다 (명세 4-3).
  Future<void> recomputeVisitedCells() async {
    for (final DataSourceMode source in DataSourceMode.values) {
      final cells = await cellRepository.getAllUnlockedCells(source);
      final changed = <int, ({String? dongCode, bool reachable})>{};
      for (final cell in cells) {
        final r = resolveCell(
          cellRes10: cell.cellId,
          centerLat: cell.centerLat,
          centerLng: cell.centerLng,
        );
        if (r.dongCode != cell.dongCode || r.reachable != cell.reachable) {
          changed[cell.cellId] = (dongCode: r.dongCode, reachable: r.reachable);
        }
      }
      if (changed.isNotEmpty) {
        await cellRepository.updateConquestMeta(source, changed);
      }
    }
  }

  /// 현재 좌표가 속한 행정동의 정복률 현황을 계산한다 (지도 상단 배너용).
  Future<DongConquestProgress?> getProgressAtPoint({
    required double lat,
    required double lng,
    required DataSourceMode source,
  }) async {
    final DongInfo? dong = assetDb.findDongForPoint(lat: lat, lng: lng);
    if (dong == null) {
      return null;
    }
    return getDongProgress(dongCode: dong.dongCode, source: source);
  }

  /// 특정 행정동의 정복률 현황을 계산한다.
  Future<DongConquestProgress?> getDongProgress({
    required String dongCode,
    required DataSourceMode source,
  }) async {
    final DongInfo? dong = assetDb.getDong(dongCode);
    if (dong == null) {
      return null;
    }
    final int unlocked = await cellRepository.countReachableUnlockedInDong(
      source: source,
      dongCode: dongCode,
    );
    return DongConquestProgress(
      dongCode: dong.dongCode,
      dongName: dong.name,
      sigunguCode: dong.sigunguCode,
      sidoCode: dong.sidoCode,
      unlockedReachableCells: unlocked,
      totalReachableCells: dong.reachableCells,
    );
  }

  /// 전체 정복률 요약(행정동·시군구·시도 정복률, 방문 시군구 수, 7단계 안개 밝기 맵)을 계산한다.
  Future<ConquestSummary> getConquestSummary(DataSourceMode source) async {
    final Map<String, int> unlockedByDong = await cellRepository
        .countReachableUnlockedByDong(source);
    final List<DongInfo> allDongs = assetDb.getAllDongs();
    final List<RegionInfo> allSigungus = assetDb.getRegions(
      RegionLevel.sigungu,
    );
    final List<RegionInfo> allSidos = assetDb.getRegions(RegionLevel.sido);

    final Map<String, int> unlockedBySigungu = <String, int>{};
    final Map<String, int> unlockedBySido = <String, int>{};
    final List<DongConquestProgress> dongProgressList =
        <DongConquestProgress>[];
    int totalUnlockedReachable = 0;

    for (final DongInfo dong in allDongs) {
      final int unlocked = unlockedByDong[dong.dongCode] ?? 0;
      if (unlocked > 0) {
        totalUnlockedReachable += unlocked;
        unlockedBySigungu[dong.sigunguCode] =
            (unlockedBySigungu[dong.sigunguCode] ?? 0) + unlocked;
        unlockedBySido[dong.sidoCode] =
            (unlockedBySido[dong.sidoCode] ?? 0) + unlocked;
        dongProgressList.add(
          DongConquestProgress(
            dongCode: dong.dongCode,
            dongName: dong.name,
            sigunguCode: dong.sigunguCode,
            sidoCode: dong.sidoCode,
            unlockedReachableCells: unlocked,
            totalReachableCells: dong.reachableCells,
          ),
        );
      }
    }

    // 정복률 높은 순, 동률이면 해금 칸 수 많은 순
    dongProgressList.sort((a, b) {
      final int byRate = b.ratePercent.compareTo(a.ratePercent);
      if (byRate != 0) return byRate;
      return b.unlockedReachableCells.compareTo(a.unlockedReachableCells);
    });

    final List<RegionConquestProgress> sigunguProgressList = allSigungus
        .map(
          (r) => RegionConquestProgress(
            code: r.code,
            level: RegionLevel.sigungu,
            name: r.name,
            unlockedReachableCells: unlockedBySigungu[r.code] ?? 0,
            totalReachableCells: r.reachableCells,
          ),
        )
        .toList(growable: false);

    final List<RegionConquestProgress> sidoProgressList = allSidos
        .map(
          (r) => RegionConquestProgress(
            code: r.code,
            level: RegionLevel.sido,
            name: r.name,
            unlockedReachableCells: unlockedBySido[r.code] ?? 0,
            totalReachableCells: r.reachableCells,
          ),
        )
        .toList(growable: false);

    // 설계 5-6: 해금 칸이 1개 이상인 시·군·구 수
    final int visitedSigunguCount = unlockedBySigungu.values
        .where((count) => count > 0)
        .length;

    return ConquestSummary(
      visitedSigunguCount: visitedSigunguCount,
      totalSigunguCount: allSigungus.length,
      totalUnlockedReachableCells: totalUnlockedReachable,
      dongProgress: dongProgressList,
      sigunguProgress: sigunguProgressList,
      sidoProgress: sidoProgressList,
    );
  }

  /// 탐험 시작 전·후의 행정동별 해금 칸 수를 비교해 정복률 증가폭(%) 맵을 계산한다 (설계 5-7-1).
  Map<String, double> computeDongGainsPercent({
    required Map<String, int> beforeCountsByDong,
    required Map<String, int> afterCountsByDong,
  }) {
    final Map<String, double> gains = <String, double>{};
    for (final MapEntry<String, int> entry in afterCountsByDong.entries) {
      final int before = beforeCountsByDong[entry.key] ?? 0;
      final int delta = entry.value - before;
      if (delta <= 0) {
        continue;
      }
      final DongInfo? dong = assetDb.getDong(entry.key);
      if (dong == null || dong.reachableCells <= 0) {
        continue;
      }
      final double beforeRate = ((before / dong.reachableCells) * 100.0).clamp(
        0.0,
        100.0,
      );
      final double afterRate = ((entry.value / dong.reachableCells) * 100.0)
          .clamp(0.0, 100.0);
      final double gain = afterRate - beforeRate;
      if (gain > 0) {
        gains[entry.key] = double.parse(gain.toStringAsFixed(2));
      }
    }
    return Map<String, double>.unmodifiable(gains);
  }
}

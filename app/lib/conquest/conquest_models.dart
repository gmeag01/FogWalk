import '../theme/app_tokens.dart';

/// 행정동 정복률 배지 단계 (설계 5-6: 25/50/75/90/100%, 100%면 '정복' 배지).
enum ConquestBadgeTier {
  none('탐험 중', 0),
  tier25('25%', 25),
  tier50('50%', 50),
  tier75('75%', 75),
  tier90('90%', 90),
  conquered('정복', 100);

  const ConquestBadgeTier(this.label, this.thresholdPercent);

  final String label;
  final int thresholdPercent;

  static ConquestBadgeTier fromRatePercent(double ratePercent) {
    if (ratePercent >= 100.0) return ConquestBadgeTier.conquered;
    if (ratePercent >= 90.0) return ConquestBadgeTier.tier90;
    if (ratePercent >= 75.0) return ConquestBadgeTier.tier75;
    if (ratePercent >= 50.0) return ConquestBadgeTier.tier50;
    if (ratePercent >= 25.0) return ConquestBadgeTier.tier25;
    return ConquestBadgeTier.none;
  }
}

/// 지역 경계 단위 (`region` 표의 `level` 컬럼, 로드맵 5-5).
enum RegionLevel {
  sigungu('sigungu', '시·군·구'),
  sido('sido', '시·도');

  const RegionLevel(this.dbValue, this.label);

  final String dbValue;
  final String label;

  static RegionLevel fromDbValue(String value) {
    return value == 'sido' ? RegionLevel.sido : RegionLevel.sigungu;
  }
}

/// `conquest.db`의 `dong` 메타데이터 (경계 BLOB 제외 경량 DTO).
final class DongInfo {
  const DongInfo({
    required this.dongCode,
    required this.name,
    required this.sigunguCode,
    required this.sidoCode,
    required this.reachableCells,
  });

  final String dongCode;
  final String name;
  final String sigunguCode;
  final String sidoCode;
  final int reachableCells;
}

/// `conquest.db`의 `region` 메타데이터.
final class RegionInfo {
  const RegionInfo({
    required this.code,
    required this.level,
    required this.name,
    required this.reachableCells,
  });

  final String code;
  final RegionLevel level;
  final String name;
  final int reachableCells;
}

/// 칸 해금 시점에 계산되는 행정동·갈 수 있는 칸 여부 판정 결과 (설계 5-6).
final class CellConquestResolution {
  const CellConquestResolution({
    required this.dongCode,
    required this.dongName,
    required this.reachable,
  });

  final String? dongCode;
  final String? dongName;
  final bool reachable;
}

/// 특정 행정동의 정복률 현황.
final class DongConquestProgress {
  const DongConquestProgress({
    required this.dongCode,
    required this.dongName,
    required this.sigunguCode,
    required this.sidoCode,
    required this.unlockedReachableCells,
    required this.totalReachableCells,
  });

  final String dongCode;
  final String dongName;
  final String sigunguCode;
  final String sidoCode;
  final int unlockedReachableCells;
  final int totalReachableCells;

  /// 정복률(%) — 0.0 ~ 100.0 범위로 클램프한다.
  double get ratePercent {
    if (totalReachableCells <= 0) {
      return 0.0;
    }
    final double raw = (unlockedReachableCells / totalReachableCells) * 100.0;
    return raw.clamp(0.0, 100.0);
  }

  /// 다음 단계(25·50·75·90·100%)와 거기까지 남은 칸 수. 다 열었거나 칸이 없으면 null.
  ({int percent, int remainingCells})? get nextMilestone {
    if (totalReachableCells <= 0 || isConquered) return null;
    final int percent = milestonePercents.firstWhere(
      (int p) => ratePercent < p,
    );
    final int needed = (totalReachableCells * percent / 100).ceil();
    return (percent: percent, remainingCells: needed - unlockedReachableCells);
  }

  static const List<int> milestonePercents = <int>[25, 50, 75, 90, 100];

  ConquestBadgeTier get badgeTier =>
      ConquestBadgeTier.fromRatePercent(ratePercent);

  bool get isConquered =>
      totalReachableCells > 0 && unlockedReachableCells >= totalReachableCells;
}

/// 시·군·구 또는 시·도 단위의 정복률 및 7단계 안개 불투명도 (설계 5-5).
final class RegionConquestProgress {
  const RegionConquestProgress({
    required this.code,
    required this.level,
    required this.name,
    required this.unlockedReachableCells,
    required this.totalReachableCells,
  });

  final String code;
  final RegionLevel level;
  final String name;
  final int unlockedReachableCells;
  final int totalReachableCells;

  double get ratePercent {
    if (totalReachableCells <= 0) {
      return 0.0;
    }
    return ((unlockedReachableCells / totalReachableCells) * 100.0).clamp(
      0.0,
      100.0,
    );
  }

  /// 설계 5-5: 지역 정복률에 따른 7단계 안개 불투명도 (0.93 -> 0.15).
  double get fogOpacity => AppFogTokens.opacityForRatePercent(ratePercent);
}

/// 다이어리 및 지도 HUD에서 사용하는 전체 정복률 요약 (설계 5-6 & 5-10).
final class ConquestSummary {
  ConquestSummary({
    required this.visitedSigunguCount,
    required this.totalSigunguCount,
    required this.totalUnlockedReachableCells,
    required List<DongConquestProgress> dongProgress,
    required List<RegionConquestProgress> sigunguProgress,
    required List<RegionConquestProgress> sidoProgress,
  }) : dongProgress = List<DongConquestProgress>.unmodifiable(dongProgress),
       sigunguProgress = List<RegionConquestProgress>.unmodifiable(
         sigunguProgress,
       ),
       sidoProgress = List<RegionConquestProgress>.unmodifiable(sidoProgress);

  final int visitedSigunguCount;
  final int totalSigunguCount;
  final int totalUnlockedReachableCells;
  final List<DongConquestProgress> dongProgress;
  final List<RegionConquestProgress> sigunguProgress;
  final List<RegionConquestProgress> sidoProgress;

  /// 100% 정복('정복' 배지)을 달성한 행정동 목록.
  List<DongConquestProgress> get conqueredDongs =>
      dongProgress.where((d) => d.isConquered).toList(growable: false);

  /// A 파트 안개 렌더러(S5 지역 밝기)에 바로 전달할 수 있는 지역별 불투명도 맵.
  Map<String, double> fogOpacityMapFor(RegionLevel level) {
    final List<RegionConquestProgress> list = level == RegionLevel.sido
        ? sidoProgress
        : sigunguProgress;
    return Map<String, double>.unmodifiable(<String, double>{
      for (final RegionConquestProgress item in list)
        item.code: item.fogOpacity,
    });
  }
}

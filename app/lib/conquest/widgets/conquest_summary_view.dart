import 'package:material_ui/material_ui.dart';

import '../../theme/app_icons.dart';
import '../../theme/app_tokens.dart';
import '../conquest_models.dart';

/// 설계 5-6 & `FogWalk.html`(05 지역 정복률): 다이어리의 정복률 요약 화면.
///
/// - 상단 대표 행정동 대형 라임 정복률(48px) + 보행 가능 칸 비율 + 다음 단계까지 남은 칸 안내
/// - 방문한 지역 카드 리스트(`#152E40`, `rx 18`, 우측 라임 % + 화살표)
/// - 시·군·구 / 시·도별 7단계 안개 밝기 및 하단 안내 캡션
class ConquestSummaryView extends StatelessWidget {
  const ConquestSummaryView({
    super.key,
    required this.summary,
    this.isDemoMode = false,
  });

  final ConquestSummary summary;
  final bool isDemoMode;

  @override
  Widget build(BuildContext context) {
    final List<DongConquestProgress> conquered = summary.conqueredDongs;
    final DongConquestProgress? topDong = summary.dongProgress.isNotEmpty
        ? summary.dongProgress.first
        : null;

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.page,
        AppSpacing.lg,
        AppSpacing.page,
        AppSpacing.xl,
      ),
      children: [
        if (topDong != null) ...[
          _HeroDongSection(progress: topDong, isDemoMode: isDemoMode),
          const SizedBox(height: AppSpacing.xl),
        ],
        _OverviewMetricsRow(summary: summary, isDemoMode: isDemoMode),
        const SizedBox(height: AppSpacing.xl),
        if (conquered.isNotEmpty) ...[
          const _SectionTitle(title: '정복 완료 행정동', icon: AppIcons.conquest),
          const SizedBox(height: AppSpacing.xs),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: conquered
                .map(
                  (d) => Chip(
                    avatar: const Icon(
                      AppIcons.conquest,
                      size: 16,
                      color: AppColors.amber,
                    ),
                    label: Text(d.dongName),
                  ),
                )
                .toList(growable: false),
          ),
          const SizedBox(height: AppSpacing.xl),
        ],
        _SectionTitle(
          title: '방문한 지역 (${summary.dongProgress.length})',
          icon: AppIcons.explore,
        ),
        const SizedBox(height: AppSpacing.sm),
        if (summary.dongProgress.isEmpty)
          const _EmptyCard(
            message: '아직 도보로 해금한 보행 가능 칸이 없습니다.\n탐험을 시작해 첫 번째 행정동을 열어보세요.',
          )
        else
          ...summary.dongProgress.map(
            (dong) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _DongProgressRowCard(progress: dong),
            ),
          ),
        const SizedBox(height: AppSpacing.lg),
        const _SectionTitle(title: '시·군·구 지역 밝기 (확대 9~10)', icon: AppIcons.fog),
        const SizedBox(height: AppSpacing.sm),
        ...summary.sigunguProgress.map(
          (region) => Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _RegionFogCard(progress: region),
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        const _SectionTitle(title: '시·도 지역 밝기 (확대 8 이하)', icon: AppIcons.fog),
        const SizedBox(height: AppSpacing.sm),
        ...summary.sidoProgress.map(
          (region) => Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _RegionFogCard(progress: region),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        const Text(
          '차량으로 지나간 칸은 정복률에서 빠져요.',
          style: TextStyle(color: AppColors.muted, fontSize: 14),
        ),
      ],
    );
  }
}

class _HeroDongSection extends StatelessWidget {
  const _HeroDongSection({required this.progress, required this.isDemoMode});

  final DongConquestProgress progress;
  final bool isDemoMode;

  @override
  Widget build(BuildContext context) {
    final String? milestoneHint = _nextMilestoneHint(progress);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                progress.dongName,
                style: const TextStyle(
                  color: AppColors.paper,
                  fontSize: 26,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.4,
                ),
              ),
            ),
            if (isDemoMode)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: AppColors.amber.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
                child: const Text(
                  'DEMO 집계',
                  style: TextStyle(
                    color: AppColors.amber,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          '${progress.ratePercent.toStringAsFixed(1)}%',
          style: TextStyle(
            color: progress.isConquered ? AppColors.amber : AppColors.lime,
            fontSize: 48,
            fontWeight: FontWeight.w700,
            letterSpacing: -1.0,
            height: 1.1,
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          '걸어서 연 칸 ${progress.unlockedReachableCells}개  /  보행 가능 칸 ${progress.totalReachableCells}개',
          style: const TextStyle(color: AppColors.muted, fontSize: 15),
        ),
        const SizedBox(height: AppSpacing.md),
        ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.pill),
          child: LinearProgressIndicator(
            value: (progress.ratePercent / 100.0).clamp(0.0, 1.0),
            minHeight: 6,
            backgroundColor: AppColors.edge,
            valueColor: AlwaysStoppedAnimation<Color>(
              progress.isConquered ? AppColors.amber : AppColors.lime,
            ),
          ),
        ),
        if (milestoneHint != null) ...[
          const SizedBox(height: AppSpacing.sm),
          Text(
            milestoneHint,
            style: const TextStyle(
              color: AppColors.lime,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ],
    );
  }

  static String? _nextMilestoneHint(DongConquestProgress progress) {
    if (progress.totalReachableCells <= 0) return null;
    if (progress.isConquered) return '이 행정동을 100% 정복했어요!';
    const List<int> targets = <int>[25, 50, 75, 90, 100];
    for (final int target in targets) {
      if (progress.ratePercent < target) {
        final int neededTotal = (progress.totalReachableCells * target / 100.0)
            .ceil();
        final int remain = (neededTotal - progress.unlockedReachableCells)
            .clamp(1, 999999);
        return '$target%까지 $remain칸 남았어요.';
      }
    }
    return null;
  }
}

class _OverviewMetricsRow extends StatelessWidget {
  const _OverviewMetricsRow({required this.summary, required this.isDemoMode});

  final ConquestSummary summary;
  final bool isDemoMode;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.panel,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: AppColors.edge),
      ),
      child: Row(
        children: [
          Expanded(
            child: _MetricTile(
              label: '방문 시·군·구',
              value: '${summary.visitedSigunguCount}곳',
              subValue: '전체 ${summary.totalSigunguCount}곳 중',
            ),
          ),
          Expanded(
            child: _MetricTile(
              label: '정복 행정동',
              value: '${summary.conqueredDongs.length}곳',
              subValue: '100% 달성',
            ),
          ),
          Expanded(
            child: _MetricTile(
              label: '해금 칸(유효)',
              value: '${summary.totalUnlockedReachableCells}',
              subValue: isDemoMode ? 'DEMO 기준' : '보행 가능 칸',
            ),
          ),
        ],
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({
    required this.label,
    required this.value,
    required this.subValue,
  });

  final String label;
  final String value;
  final String subValue;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 4),
        Text(
          value,
          style: const TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w700,
            color: AppColors.lime,
          ),
        ),
        Text(
          subValue,
          style: const TextStyle(fontSize: 12, color: AppColors.muted),
        ),
      ],
    );
  }
}

/// `FogWalk.html`(05 지역 정복률) 방문한 지역 카드 (height ~76, rx 18, `#152E40`).
class _DongProgressRowCard extends StatelessWidget {
  const _DongProgressRowCard({required this.progress});

  final DongConquestProgress progress;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
      decoration: BoxDecoration(
        color: AppColors.panel,
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  progress.dongName,
                  style: const TextStyle(
                    color: AppColors.paper,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${progress.unlockedReachableCells} / ${progress.totalReachableCells}칸',
                  style: const TextStyle(color: AppColors.muted, fontSize: 13),
                ),
              ],
            ),
          ),
          Text(
            '${progress.ratePercent.toStringAsFixed(1)}%',
            style: TextStyle(
              color: progress.isConquered ? AppColors.amber : AppColors.lime,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(width: 8),
          const Icon(
            Icons.chevron_right_rounded,
            color: AppColors.muted,
            size: 20,
          ),
        ],
      ),
    );
  }
}

class _RegionFogCard extends StatelessWidget {
  const _RegionFogCard({required this.progress});

  final RegionConquestProgress progress;

  @override
  Widget build(BuildContext context) {
    final double opacity = progress.fogOpacity;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      decoration: BoxDecoration(
        color: AppColors.panel,
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
      child: Row(
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: AppColors.lime,
              borderRadius: BorderRadius.circular(AppRadius.sm),
            ),
            child: Container(
              decoration: BoxDecoration(
                color: AppColors.ink.withValues(alpha: opacity),
                borderRadius: BorderRadius.circular(AppRadius.sm),
                border: Border.all(color: AppColors.edge),
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  progress.name,
                  style: const TextStyle(
                    color: AppColors.paper,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '정복률 ${progress.ratePercent.toStringAsFixed(2)}% · '
                  '${progress.unlockedReachableCells}/${progress.totalReachableCells}칸',
                  style: const TextStyle(color: AppColors.muted, fontSize: 13),
                ),
              ],
            ),
          ),
          Text(
            '안개 ${(opacity * 100).round()}%',
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: AppColors.aqua,
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title, required this.icon});

  final String title;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 18, color: AppColors.lime),
        const SizedBox(width: 8),
        Text(
          title,
          style: const TextStyle(
            color: AppColors.paper,
            fontSize: 20,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.3,
          ),
        ),
      ],
    );
  }
}

class _EmptyCard extends StatelessWidget {
  const _EmptyCard({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.xl),
      decoration: BoxDecoration(
        color: AppColors.panel,
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
      child: Text(
        message,
        textAlign: TextAlign.center,
        style: const TextStyle(
          color: AppColors.muted,
          fontSize: 14,
          height: 1.5,
        ),
      ),
    );
  }
}

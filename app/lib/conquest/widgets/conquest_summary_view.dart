import 'package:material_ui/material_ui.dart';

import '../../data/models/data_source_mode.dart';
import '../../data/repositories/session_repository.dart';
import '../../theme/app_icons.dart';
import '../../theme/app_tokens.dart';
import '../conquest_models.dart';
import '../conquest_service.dart';
import '../wkb_geometry.dart';
import 'current_dong_conquest_banner.dart';
import 'dong_shape.dart';

typedef _ConquestData = ({
  ConquestSummary summary,
  DongConquestProgress? hero,
  DongShapeData? shape,
});

/// 지역 정복률 화면과 다이어리의 정복률 탭이 함께 쓰는 내용(DESIGN.md 11-4).
///
/// 목록에서 동을 누르면 그 동의 가운데 좌표를 돌려주며 화면을 닫는다.
class ConquestSummaryView extends StatefulWidget {
  const ConquestSummaryView({
    super.key,
    required this.source,
    required this.conquestService,
    required this.sessionRepository,
    this.currentDongCode,
  });

  final DataSourceMode source;
  final ConquestService conquestService;
  final SessionRepository sessionRepository;

  /// 지금 있는 동. 모르면 정복률이 가장 높은 동을 크게 보여 준다.
  final String? currentDongCode;

  @override
  State<ConquestSummaryView> createState() => _ConquestSummaryViewState();
}

class _ConquestSummaryViewState extends State<ConquestSummaryView> {
  late Future<_ConquestData> _data = _load();

  Future<_ConquestData> _load() async {
    final ConquestService service = widget.conquestService;
    final ConquestSummary summary = await service.getConquestSummary(
      widget.source,
    );
    final String? code =
        widget.currentDongCode ?? summary.dongProgress.firstOrNull?.dongCode;
    if (code == null) return (summary: summary, hero: null, shape: null);
    return (
      summary: summary,
      hero: await service.getDongProgress(
        dongCode: code,
        source: widget.source,
      ),
      shape: await DongShapeData.load(
        dongCode: code,
        source: widget.source,
        conquestService: service,
        sessions: widget.sessionRepository,
      ),
    );
  }

  String _region(DongConquestProgress d) => widget.conquestService.assetDb
      .regionLabel(sigunguCode: d.sigunguCode, sidoCode: d.sidoCode);

  void _showOnMap(DongConquestProgress dong) {
    final WkbBoundary? b = widget.conquestService.assetDb.getDongBoundary(
      dong.dongCode,
    );
    if (b == null) return;
    Navigator.of(context).pop<GeoPoint>((
      lat: (b.minLat + b.maxLat) / 2,
      lng: (b.minLng + b.maxLng) / 2,
    ));
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<_ConquestData>(
    future: _data,
    builder: (BuildContext context, AsyncSnapshot<_ConquestData> snap) {
      final _ConquestData? data = snap.data;
      if (data == null) {
        return Center(
          child: snap.hasError
              ? const Text('정복률 정보를 불러오지 못했어요.')
              : const CircularProgressIndicator(),
        );
      }
      final DongConquestProgress? hero = data.hero;
      final DongShapeData? shape = data.shape;
      final List<DongConquestProgress> visited = data.summary.dongProgress;
      final List<DongConquestProgress> others = visited
          .where((DongConquestProgress d) => d.dongCode != hero?.dongCode)
          .toList();
      return RefreshIndicator(
        onRefresh: () async {
          setState(() => _data = _load());
          await _data;
        },
        child: ListView(
          padding: const EdgeInsets.fromLTRB(22, 14, 22, AppSpacing.xl),
          children: [
            if (shape != null) ...[
              DongShape(data: shape),
              const SizedBox(height: 10),
            ],
            if (hero != null) ...[
              _Hero(
                progress: hero,
                region: _region(hero),
                isCurrent: widget.currentDongCode != null,
              ),
              const SizedBox(height: AppSpacing.xl),
            ],
            if (visited.isEmpty)
              const Text(
                '아직 걸어서 연 칸이 없어요.\n탐험을 시작해 첫 번째 동네를 열어 보세요.',
                style: TextStyle(
                  color: AppColors.muted,
                  fontSize: 14,
                  height: 1.5,
                ),
              )
            else
              Row(
                children: [
                  Expanded(
                    child: Text.rich(
                      TextSpan(
                        text: '걸어 본 동네 ',
                        children: [
                          TextSpan(
                            text: '${visited.length}',
                            style: numberStyle(18),
                          ),
                          const TextSpan(text: '곳'),
                        ],
                      ),
                      style: const TextStyle(
                        color: AppColors.paper,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  // CQ-4
                  Text(
                    '시·군·구 ${data.summary.visitedSigunguCount}곳',
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            const SizedBox(height: 4),
            for (final (int i, DongConquestProgress d) in others.indexed) ...[
              if (i > 0) const Divider(),
              _DongRow(
                progress: d,
                region: _region(d),
                onTap: () => _showOnMap(d),
              ),
            ],
            const SizedBox(height: AppSpacing.md),
            const Text(
              '차량으로 지나간 칸은 정복률에서 빠져요.',
              style: TextStyle(color: AppColors.muted, fontSize: 13),
            ),
          ],
        ),
      );
    },
  );
}

class _Hero extends StatelessWidget {
  const _Hero({
    required this.progress,
    required this.region,
    required this.isCurrent,
  });

  final DongConquestProgress progress;
  final String region;
  final bool isCurrent;

  @override
  Widget build(BuildContext context) {
    final next = progress.nextMilestone;
    const TextStyle muted = TextStyle(color: AppColors.muted, fontSize: 13);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '${isCurrent ? '지금 있는 곳' : '가장 많이 연 곳'} · $region ${progress.dongName}',
          style: const TextStyle(color: AppColors.muted, fontSize: 14),
        ),
        const SizedBox(height: 2),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: Text.rich(
                TextSpan(
                  text: progress.ratePercent.toStringAsFixed(1),
                  children: [TextSpan(text: '%', style: numberStyle(28))],
                ),
                style: numberStyle(64),
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                const Text('걸어서 연 칸', style: muted),
                Text.rich(
                  TextSpan(
                    text: '${progress.unlockedReachableCells}',
                    style: numberStyle(20),
                    children: [
                      TextSpan(
                        text: ' / ${progress.totalReachableCells}',
                        style: numberStyle(16, color: AppColors.muted),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
              ],
            ),
          ],
        ),
        const SizedBox(height: 10),
        _MilestoneBar(ratePercent: progress.ratePercent),
        const SizedBox(height: 8),
        if (progress.isConquered)
          // CQ-3
          Align(
            alignment: Alignment.centerLeft,
            child: ConquestBadgeChip(ratePercent: progress.ratePercent),
          )
        else if (next != null)
          Text.rich(
            TextSpan(
              text: '${next.percent}%까지 ',
              children: [
                TextSpan(
                  text: '${next.remainingCells}칸',
                  style: const TextStyle(color: AppColors.lime),
                ),
                const TextSpan(text: ' 남았어요'),
              ],
            ),
            style: const TextStyle(
              color: AppColors.paper,
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
      ],
    );
  }
}

/// 25·50·75·90·100 눈금이 있는 막대.
class _MilestoneBar extends StatelessWidget {
  const _MilestoneBar({required this.ratePercent});

  final double ratePercent;

  static const double _labelWidth = 24;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 28,
    child: LayoutBuilder(
      builder: (_, BoxConstraints box) => Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            top: 4,
            left: 0,
            right: 0,
            child: ProgressTrack(value: ratePercent / 100, height: 4),
          ),
          for (final int m in DongConquestProgress.milestonePercents)
            Positioned(
              left: m == 100
                  ? box.maxWidth - _labelWidth
                  : box.maxWidth * m / 100 - _labelWidth / 2,
              width: _labelWidth,
              child: Column(
                // 100은 막대 밖으로 나가지 않게 오른쪽 끝에 맞춘다
                crossAxisAlignment: m == 100
                    ? CrossAxisAlignment.end
                    : CrossAxisAlignment.center,
                children: [
                  Container(
                    width: 2,
                    height: 12,
                    color: ratePercent >= m
                        ? AppColors.lime
                        : AppColors.disabled,
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '$m',
                    // 눈금 숫자는 간격이 좁아 큰 글자 설정에서도 키우지 않는다
                    textScaler: TextScaler.noScaling,
                    style: numberStyle(
                      12,
                      color: ratePercent >= m
                          ? AppColors.paper
                          : AppColors.muted,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    ),
  );
}

class _DongRow extends StatelessWidget {
  const _DongRow({
    required this.progress,
    required this.region,
    required this.onTap,
  });

  final DongConquestProgress progress;
  final String region;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 13),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        progress.dongName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.paper,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (progress.isConquered) ...[
                      const SizedBox(width: 6),
                      ConquestBadgeChip(
                        ratePercent: progress.ratePercent,
                        compact: true,
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  '$region · ${progress.unlockedReachableCells} / ${progress.totalReachableCells}칸',
                  style: const TextStyle(color: AppColors.muted, fontSize: 13),
                ),
                const SizedBox(height: 8),
                ProgressTrack(value: progress.ratePercent / 100, height: 3),
              ],
            ),
          ),
          SizedBox(
            width: 78,
            child: Text.rich(
              TextSpan(
                text: progress.ratePercent.toStringAsFixed(1),
                children: [TextSpan(text: '%', style: numberStyle(14))],
              ),
              textAlign: TextAlign.right,
              style: numberStyle(24),
            ),
          ),
        ],
      ),
    ),
  );
}

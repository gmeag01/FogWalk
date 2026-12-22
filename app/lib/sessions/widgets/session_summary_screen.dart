import 'package:material_ui/material_ui.dart';

import '../../conquest/conquest_asset_db.dart';
import '../../data/database/app_database.dart';
import '../../data/repositories/session_repository.dart';
import '../../theme/app_tokens.dart';
import '../session_summary.dart';
import 'session_sketch.dart';
import 'share_card_screen.dart';

/// 와이어프레임 `06 탐험 요약 (#summary)`. 탐험 OFF 직후와 다이어리의 지난 기록이 함께 쓴다(SES-3·7).
class SessionSummaryScreen extends StatefulWidget {
  const SessionSummaryScreen({
    super.key,
    required this.sessionId,
    required this.sessionRepository,
    required this.conquestAssetDb,
    this.onOpenDiary,
  });

  final String sessionId;
  final SessionRepository sessionRepository;
  final ConquestAssetDb conquestAssetDb;

  /// `[기록 보러 가기]`. 다이어리에서 열었으면 null로 두어 버튼을 숨긴다.
  final VoidCallback? onOpenDiary;

  @override
  State<SessionSummaryScreen> createState() => _SessionSummaryScreenState();
}

class _SessionSummaryScreenState extends State<SessionSummaryScreen> {
  late final Future<SessionSummary?> _summary = SessionSummary.load(
    widget.sessionId,
    sessions: widget.sessionRepository,
    assetDb: widget.conquestAssetDb,
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.ink,
      appBar: AppBar(title: const Text('탐험 요약'), centerTitle: true),
      body: FutureBuilder<SessionSummary?>(
        future: _summary,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          final SessionSummary? summary = snapshot.data;
          if (summary == null) {
            return const Center(child: Text('탐험 기록을 불러오지 못했습니다.'));
          }
          return _SummaryBody(
            summary: summary,
            onOpenDiary: widget.onOpenDiary,
          );
        },
      ),
    );
  }
}

class _SummaryBody extends StatelessWidget {
  const _SummaryBody({required this.summary, required this.onOpenDiary});

  final SessionSummary summary;
  final VoidCallback? onOpenDiary;

  @override
  Widget build(BuildContext context) {
    final ExplorationSession s = summary.session;
    final double? gain = summary.dongGain;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.page,
          0,
          AppSpacing.page,
          AppSpacing.md,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: ListView(
                children: [
                  Container(
                    height: 236,
                    padding: const EdgeInsets.all(AppSpacing.xl),
                    decoration: BoxDecoration(
                      color: AppColors.panel,
                      borderRadius: BorderRadius.circular(AppRadius.xl),
                    ),
                    child: summary.route.isEmpty && summary.newCells.isEmpty
                        ? const Center(
                            child: Text(
                              '걸은 경로가 없어요.',
                              style: TextStyle(color: AppColors.muted),
                            ),
                          )
                        : SessionSketch(
                            route: summary.route,
                            newCells: summary.newCells,
                            routeColor: AppColors.lime,
                            cellColor: AppColors.raised,
                            showEnds: true,
                          ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  Text(
                    _title(summary),
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  const SizedBox(height: AppSpacing.xxs),
                  Text.rich(
                    TextSpan(
                      text: formatDate(s.startedAt),
                      children: [
                        if (gain != null && gain > 0) ...[
                          const TextSpan(text: ' · 정복률 '),
                          TextSpan(
                            text: '+${gain.toStringAsFixed(1)}%p',
                            style: const TextStyle(
                              color: AppColors.lime,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ],
                    ),
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontSize: 15,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Row(
                    children: [
                      _Metric('도보 거리', formatKm(s.walkDistanceM)),
                      const SizedBox(width: 10),
                      _Metric('도보 시간', formatWalkTime(s.walkDurationS)),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      _Metric('걸음', formatCount(s.steps)),
                      const SizedBox(width: 10),
                      _Metric('저장한 핀', '${s.pinCount}개'),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),
                ],
              ),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => ShareCardScreen(summary: summary),
                ),
              ),
              child: const Text('공유 카드 만들기'),
            ),
            if (onOpenDiary != null) ...[
              const SizedBox(height: AppSpacing.xs),
              OutlinedButton(
                onPressed: onOpenDiary,
                child: const Text('기록 보러 가기'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  static String _title(SessionSummary summary) {
    final int cells = summary.session.newCells;
    final String? dong = summary.dongName;
    if (cells == 0) return dong == null ? '탐험을 마쳤어요' : '$dong을 걸었어요';
    return <String>[?summary.place, '$cells칸을 열었어요'].join(' ');
  }
}

class _Metric extends StatelessWidget {
  const _Metric(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.panel,
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: const TextStyle(
              color: AppColors.paper,
              fontSize: 24,
              fontWeight: FontWeight.w700,
            ),
          ),
          Text(
            label,
            style: const TextStyle(color: AppColors.muted, fontSize: 13),
          ),
        ],
      ),
    ),
  );
}

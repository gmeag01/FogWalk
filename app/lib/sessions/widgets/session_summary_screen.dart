import 'package:material_ui/material_ui.dart';

import '../../conquest/conquest_asset_db.dart';
import '../../conquest/widgets/current_dong_conquest_banner.dart';
import '../../data/database/app_database.dart';
import '../../data/models/data_source_mode.dart';
import '../../data/repositories/session_repository.dart';
import '../../home/map_sheet.dart';
import '../../pins/pin_service.dart';
import '../../pins/widgets/pin_photo.dart';
import '../../theme/app_tokens.dart';
import '../session_recorder.dart';
import '../session_summary.dart';
import 'session_map.dart';
import 'share_card_screen.dart';

typedef _SummaryData = ({
  SessionSummary summary,
  List<PinViewItem> pins,
  double? rateAfter,
});

/// 와이어프레임 `06 탐험 요약 (#summary)`. 탐험을 끝낸 직후와 다이어리의 지난 기록이 함께
/// 쓴다(SES-3·7). 배치는 DESIGN.md 11-2를 따른다.
class SessionSummaryScreen extends StatefulWidget {
  const SessionSummaryScreen({
    super.key,
    required this.sessionId,
    required this.sessionRepository,
    required this.conquestAssetDb,
    required this.pinService,
  });

  final String sessionId;
  final SessionRepository sessionRepository;
  final ConquestAssetDb conquestAssetDb;
  final PinService pinService;

  @override
  State<SessionSummaryScreen> createState() => _SessionSummaryScreenState();
}

class _SessionSummaryScreenState extends State<SessionSummaryScreen> {
  static const double _mapHeight = 372;
  static const double _sheetTop = 350;

  late final Future<_SummaryData?> _data = _load();

  Future<_SummaryData?> _load() async {
    final SessionSummary? summary = await SessionSummary.load(
      widget.sessionId,
      sessions: widget.sessionRepository,
      assetDb: widget.conquestAssetDb,
    );
    if (summary == null) return null;
    final ExplorationSession s = summary.session;
    final List<PinViewItem> pins = await widget.pinService.getActivePins(
      DataSourceMode.fromDbValue(s.source),
    );
    return (
      summary: summary,
      pins: pins
          .where(
            (PinViewItem p) =>
                p.pin.createdAt >= s.startedAt &&
                p.pin.createdAt <= (s.endedAt ?? s.startedAt),
          )
          .toList(),
      rateAfter: await dongRateAtEnd(
        summary,
        sessions: widget.sessionRepository,
        assetDb: widget.conquestAssetDb,
      ),
    );
  }

  void _share(SessionSummary summary) => Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => ShareCardScreen(summary: summary)),
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.panel,
      body: FutureBuilder<_SummaryData?>(
        future: _data,
        builder: (context, snapshot) {
          final _SummaryData? data = snapshot.data;
          return Stack(
            fit: StackFit.expand,
            children: [
              if (snapshot.connectionState != ConnectionState.done)
                const Center(child: CircularProgressIndicator())
              else if (data == null)
                const Center(child: Text('탐험 기록을 불러오지 못했어요.'))
              else
                _body(data),
              Positioned(
                top: 0,
                left: AppSpacing.md,
                right: AppSpacing.md,
                child: SafeArea(
                  bottom: false,
                  child: Padding(
                    padding: const EdgeInsets.only(top: AppSpacing.xs),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        MapCircleButton(
                          tooltip: MaterialLocalizations.of(context)
                              .backButtonTooltip,
                          onTap: () => Navigator.of(context).maybePop(),
                          child: const Icon(
                            Icons.arrow_back_ios_new_rounded,
                            size: 18,
                          ),
                        ),
                        if (data != null)
                          MapCircleButton(
                            tooltip: '공유',
                            onTap: () => _share(data.summary),
                            child: const Icon(
                              Icons.ios_share_rounded,
                              size: 20,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _body(_SummaryData data) {
    final SessionSummary summary = data.summary;
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) =>
          SingleChildScrollView(
            child: Stack(
              children: [
                SizedBox(
                  height: _mapHeight,
                  width: double.infinity,
                  child: summary.route.isEmpty && summary.newCells.isEmpty
                      ? const ColoredBox(
                          color: AppColors.fog,
                          child: Center(
                            child: Text(
                              '걸은 경로가 없어요.',
                              style: TextStyle(color: AppColors.muted),
                            ),
                          ),
                        )
                      : SessionMap(
                          route: summary.route,
                          newCells: summary.newCells,
                          pins: <LatLng>[
                            for (final PinViewItem p in data.pins)
                              (lat: p.pin.lat, lng: p.pin.lng),
                          ],
                          coveredBottom: _mapHeight - _sheetTop,
                        ),
                ),
                Container(
                  margin: const EdgeInsets.only(top: _sheetTop),
                  constraints: BoxConstraints(
                    minHeight: constraints.maxHeight > _sheetTop
                        ? constraints.maxHeight - _sheetTop
                        : 0,
                  ),
                  width: double.infinity,
                  decoration: const BoxDecoration(
                    color: AppColors.panel,
                    borderRadius: BorderRadius.vertical(
                      top: Radius.circular(AppRadius.xl),
                    ),
                  ),
                  child: SafeArea(
                    top: false,
                    child: Align(
                      alignment: Alignment.topCenter,
                      heightFactor: 1,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(
                          maxWidth: AppLayout.maxPhoneContentWidth,
                        ),
                        child: _sheet(data),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
    );
  }

  Widget _sheet(_SummaryData data) {
    final SessionSummary summary = data.summary;
    final ExplorationSession s = summary.session;
    final DateTime started = DateTime.fromMillisecondsSinceEpoch(s.startedAt);
    final double? after = data.rateAfter;
    return Padding(
      padding: const EdgeInsets.all(22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '${formatDate(s.startedAt)} ${formatWeekday(started)}요일 · ${formatTime(s.startedAt)}',
            style: const TextStyle(color: AppColors.muted, fontSize: 13),
          ),
          const SizedBox(height: 6),
          Text.rich(
            _title(summary),
            style: const TextStyle(
              color: AppColors.paper,
              fontSize: 28,
              height: 1.3,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.4,
            ),
          ),
          const SizedBox(height: 18),
          Wrap(
            spacing: 28,
            runSpacing: 12,
            children: [
              NumberMetric(
                (s.walkDistanceM / 1000).toStringAsFixed(2),
                'km',
                size: 34,
              ),
              NumberMetric(formatClock(s.walkDurationS), '도보 시간', size: 34),
              NumberMetric(formatCount(s.steps), '걸음', size: 34),
            ],
          ),
          if (after != null) ...[
            const SizedBox(height: 22),
            _RateChange(
              dongName: summary.dongName ?? '',
              after: after,
              gain: summary.dongGain ?? 0,
            ),
          ],
          if (data.pins.isNotEmpty) ...[
            const SizedBox(height: 18),
            _PinsRow(pins: data.pins, pinService: widget.pinService),
          ],
          const SizedBox(height: 20),
          FilledButton(
            onPressed: () => _share(summary),
            child: const Text('공유 카드 만들기'),
          ),
        ],
      ),
    );
  }

  static TextSpan _title(SessionSummary summary) {
    final int cells = summary.session.newCells;
    final String? dong = summary.dongName;
    if (cells == 0) {
      return TextSpan(text: dong == null ? '탐험을 마쳤어요' : '$dong을 걸었어요');
    }
    return TextSpan(
      children: [
        if (summary.place != null) TextSpan(text: '${summary.place}\n'),
        const TextSpan(text: '새 칸 '),
        TextSpan(
          text: '$cells',
          style: numberStyle(36, color: AppColors.lime),
        ),
        const TextSpan(text: '개를 열었어요'),
      ],
    );
  }
}

/// `29.1 → 36.7% +7.6%p`와 늘어난 구간을 칠한 막대.
class _RateChange extends StatelessWidget {
  const _RateChange({
    required this.dongName,
    required this.after,
    required this.gain,
  });

  final String dongName;
  final double after;
  final double gain;

  @override
  Widget build(BuildContext context) {
    final double before = (after - gain).clamp(0, 100);
    return Column(
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Expanded(
              child: Text(
                '$dongName 정복률',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppColors.paper,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Text.rich(
              TextSpan(
                children: [
                  if (gain > 0) ...[
                    TextSpan(
                      text: before.toStringAsFixed(1),
                      style: numberStyle(16, color: AppColors.muted),
                    ),
                    // 숫자 글꼴에는 화살표가 없다
                    const TextSpan(
                      text: ' → ',
                      style: TextStyle(color: AppColors.muted, fontSize: 13),
                    ),
                  ],
                  TextSpan(
                    text: '${after.toStringAsFixed(1)}%',
                    style: numberStyle(18),
                  ),
                  if (gain > 0)
                    TextSpan(
                      text: ' +${gain.toStringAsFixed(1)}%p',
                      style: numberStyle(16, color: AppColors.lime),
                    ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ProgressTrack(value: after / 100, from: before / 100, height: 6),
      ],
    );
  }
}

class _PinsRow extends StatelessWidget {
  const _PinsRow({required this.pins, required this.pinService});

  final List<PinViewItem> pins;
  final PinService pinService;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      for (final PinViewItem item in pins.take(2))
        Padding(
          padding: const EdgeInsets.only(right: 6),
          child: PinPhoto(
            item: item,
            pinService: pinService,
            width: 40,
            height: 40,
            radius: 8,
          ),
        ),
      const SizedBox(width: 4),
      Expanded(
        child: Text.rich(
          TextSpan(
            text: '핀 ',
            children: [
              TextSpan(
                text: '${pins.length}개',
                style: const TextStyle(
                  color: AppColors.paper,
                  fontWeight: FontWeight.w700,
                ),
              ),
              TextSpan(
                text:
                    ' · ${pins.first.displayTitle}'
                    '${pins.length > 1 ? ' 외 ${pins.length - 1}곳' : ''}',
              ),
            ],
          ),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: AppColors.muted, fontSize: 13),
        ),
      ),
    ],
  );
}

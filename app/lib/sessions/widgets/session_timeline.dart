import 'package:material_ui/material_ui.dart';

import '../../conquest/conquest_asset_db.dart';
import '../../data/database/app_database.dart';
import '../../data/repositories/session_repository.dart';
import '../../pins/pin_service.dart';
import '../../pins/widgets/pin_photo.dart';
import '../../theme/app_icons.dart';
import '../../theme/app_tokens.dart';
import '../session_summary.dart';
import 'session_sketch.dart';
import 'session_summary_screen.dart';

DateTime _dayOf(int epochMs) {
  final DateTime d = DateTime.fromMillisecondsSinceEpoch(epochMs);
  return DateTime(d.year, d.month, d.day);
}

/// 다이어리 기록 탭의 날짜 타임라인(DESIGN.md 11-3). [sessions]는 최신순이다.
class SessionTimeline extends StatelessWidget {
  const SessionTimeline({
    super.key,
    required this.sessions,
    required this.pins,
    required this.sessionRepository,
    required this.conquestAssetDb,
    required this.pinService,
    required this.onPinTap,
  });

  final List<ExplorationSession> sessions;
  final List<PinViewItem> pins;
  final SessionRepository sessionRepository;
  final ConquestAssetDb conquestAssetDb;
  final PinService pinService;
  final ValueChanged<PinViewItem> onPinTap;

  @override
  Widget build(BuildContext context) {
    final Map<DateTime, List<PinViewItem>> pinsByDay =
        <DateTime, List<PinViewItem>>{};
    for (final PinViewItem p in pins) {
      (pinsByDay[_dayOf(p.pin.createdAt)] ??= <PinViewItem>[]).add(p);
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(22, 20, 22, AppSpacing.xl),
      itemCount: sessions.length,
      itemBuilder: (BuildContext context, int i) {
        final ExplorationSession s = sessions[i];
        final DateTime day = _dayOf(s.startedAt);
        final DateTime? prev = i == 0
            ? null
            : _dayOf(sessions[i - 1].startedAt);
        final DateTime? next = i + 1 == sessions.length
            ? null
            : _dayOf(sessions[i + 1].startedAt);
        final bool newMonth =
            prev == null || prev.year != day.year || prev.month != day.month;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (newMonth)
              Padding(
                padding: EdgeInsets.only(top: i == 0 ? 0 : 12, bottom: 16),
                child: _MonthHeader(
                  month: day.month,
                  sessions: sessions.where((ExplorationSession o) {
                    final DateTime d = _dayOf(o.startedAt);
                    return d.year == day.year && d.month == day.month;
                  }).toList(),
                ),
              ),
            _TimelineRow(
              key: ValueKey<String>(s.id),
              session: s,
              showDate: prev != day,
              // 그날 핀은 그날의 마지막 줄 아래에 한 번만 보여 준다
              pins: next == day
                  ? const <PinViewItem>[]
                  : pinsByDay[day] ?? const <PinViewItem>[],
              sessionRepository: sessionRepository,
              conquestAssetDb: conquestAssetDb,
              pinService: pinService,
              onPinTap: onPinTap,
            ),
          ],
        );
      },
    );
  }
}

class _MonthHeader extends StatelessWidget {
  const _MonthHeader({required this.month, required this.sessions});

  final int month;
  final List<ExplorationSession> sessions;

  @override
  Widget build(BuildContext context) {
    double meters = 0;
    int cells = 0;
    for (final ExplorationSession s in sessions) {
      meters += s.walkDistanceM;
      cells += s.newCells;
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Text.rich(
          TextSpan(
            children: [
              TextSpan(text: '$month', style: numberStyle(26)),
              const TextSpan(text: '월'),
            ],
          ),
          style: const TextStyle(
            color: AppColors.paper,
            fontSize: 22,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            '${sessions.length}번 걸음 · ${(meters / 1000).toStringAsFixed(1)} km · 새 칸 $cells',
            style: const TextStyle(color: AppColors.muted, fontSize: 13),
          ),
        ),
      ],
    );
  }
}

class _TimelineRow extends StatefulWidget {
  const _TimelineRow({
    super.key,
    required this.session,
    required this.showDate,
    required this.pins,
    required this.sessionRepository,
    required this.conquestAssetDb,
    required this.pinService,
    required this.onPinTap,
  });

  final ExplorationSession session;
  final bool showDate;
  final List<PinViewItem> pins;
  final SessionRepository sessionRepository;
  final ConquestAssetDb conquestAssetDb;
  final PinService pinService;
  final ValueChanged<PinViewItem> onPinTap;

  @override
  State<_TimelineRow> createState() => _TimelineRowState();
}

class _TimelineRowState extends State<_TimelineRow> {
  late final Future<SessionSummary?> _summary = SessionSummary.load(
    widget.session.id,
    sessions: widget.sessionRepository,
    assetDb: widget.conquestAssetDb,
  );

  void _open() => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => SessionSummaryScreen(
        sessionId: widget.session.id,
        sessionRepository: widget.sessionRepository,
        conquestAssetDb: widget.conquestAssetDb,
        pinService: widget.pinService,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final DateTime day = _dayOf(widget.session.startedAt);
    return Stack(
      children: [
        // 날짜 사이를 잇는 선. 날짜가 있으면 요일 아래에서 시작한다
        Positioned(
          left: 21.5,
          top: widget.showDate ? 54 : 0,
          bottom: 6,
          width: 1,
          child: const ColoredBox(color: AppColors.edge),
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 44,
              child: widget.showDate
                  ? Column(
                      children: [
                        Text('${day.day}', style: numberStyle(30)),
                        const SizedBox(height: 2),
                        Text(
                          formatWeekday(day),
                          style: const TextStyle(
                            color: AppColors.muted,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    )
                  : null,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    InkWell(
                      onTap: _open,
                      borderRadius: BorderRadius.circular(12),
                      child: FutureBuilder<SessionSummary?>(
                        future: _summary,
                        builder: (_, AsyncSnapshot<SessionSummary?> snap) =>
                            _record(snap.data),
                      ),
                    ),
                    if (widget.pins.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      _pinPhotos(),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _record(SessionSummary? summary) {
    final ExplorationSession s = widget.session;
    const TextStyle muted = TextStyle(color: AppColors.muted, fontSize: 13);
    return Row(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Container(
            width: 76,
            height: 76,
            color: AppColors.fog,
            child: summary == null
                ? null
                : SessionSketch(
                    route: summary.route,
                    newCells: summary.newCells,
                    routeColor: RouteMapColors.route,
                    cellColor: RouteMapColors.cell,
                    padding: const EdgeInsets.all(8),
                    strokeWidth: 3,
                  ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                summary == null ? '' : summary.dongName ?? '동 밖에서 걸었어요',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppColors.paper,
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '${formatTime(s.startedAt)} · ${formatWalkTime(s.walkDurationS)}',
                style: muted,
              ),
              const SizedBox(height: 5),
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: (s.walkDistanceM / 1000).toStringAsFixed(2),
                      style: numberStyle(20),
                    ),
                    const TextSpan(text: ' km  ·  새 칸 '),
                    TextSpan(
                      text: '${s.newCells}',
                      style: numberStyle(18, color: AppColors.lime),
                    ),
                  ],
                ),
                style: muted,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _pinPhotos() {
    final int more = widget.pins.length - 2;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final (int i, PinViewItem pin)
                in widget.pins.take(2).indexed) ...[
              if (i > 0) const SizedBox(width: 8),
              Flexible(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 122),
                  child: InkWell(
                    onTap: () => widget.onPinTap(pin),
                    borderRadius: BorderRadius.circular(10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        PinPhoto(
                          item: pin,
                          pinService: widget.pinService,
                          width: 122,
                          height: 84,
                          radius: 10,
                        ),
                        const SizedBox(height: 5),
                        Row(
                          children: [
                            const Icon(
                              AppIcons.pin,
                              size: 13,
                              color: AppColors.muted,
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                pin.displayTitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: AppColors.paper,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
        if (more > 0) ...[
          const SizedBox(height: 4),
          Text(
            '이날 남긴 핀 $more개 더',
            style: const TextStyle(color: AppColors.muted, fontSize: 12),
          ),
        ],
      ],
    );
  }
}

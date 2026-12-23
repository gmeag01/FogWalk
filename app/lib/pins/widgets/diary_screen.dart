import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../conquest/conquest_asset_db.dart';
import '../../conquest/conquest_service.dart';
import '../../conquest/widgets/conquest_summary_view.dart';
import '../../data/database/app_database.dart';
import '../../data/models/data_source_mode.dart';
import '../../data/repositories/session_repository.dart';
import '../../onboarding/onboarding_service.dart';
import '../../sessions/widgets/session_timeline.dart';
import '../../theme/app_icons.dart';
import '../../theme/app_theme.dart';
import '../../theme/app_tokens.dart';
import '../../theme/fold_constrained_layout.dart';
import '../naver_map_launcher.dart';
import '../pin_service.dart';
import 'pin_editor_sheet.dart';
import 'pin_photo.dart';

/// 와이어프레임 `11 다이어리 · 기록 (#diary)` & `12 다이어리 · 핀 (#pins)` & `05 정복률`.
///
/// 배치는 DESIGN.md 11-3을 따른다. 정복률 탭에서 고른 동의 가운데 좌표를 돌려줄 수 있다.
class DiaryScreen extends StatelessWidget {
  const DiaryScreen({
    super.key,
    required this.source,
    required this.pinService,
    required this.conquestService,
    required this.sessionRepository,
    required this.onBackToMap,
    this.onboardingService,
    this.currentDongCode,
    this.initialTabIndex = 0,
    this.onAddPinRequested,
  });

  final DataSourceMode source;
  final PinService pinService;
  final ConquestService conquestService;
  final SessionRepository sessionRepository;
  final OnboardingService? onboardingService;
  final String? currentDongCode;
  final int initialTabIndex;
  final VoidCallback? onAddPinRequested;
  final VoidCallback onBackToMap;

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 3,
    initialIndex: initialTabIndex.clamp(0, 2),
    child: Scaffold(
      backgroundColor: AppColors.ink,
      appBar: largeTitleAppBar('다이어리'),
      body: FoldConstrainedLayout(
        child: SafeArea(
          top: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 22),
                child: TabBar(
                  isScrollable: true,
                  tabAlignment: TabAlignment.start,
                  labelPadding: EdgeInsets.only(right: 22),
                  // 밑줄이 글자 폭에만 그어지게 오른쪽 간격을 뺀다
                  indicatorPadding: EdgeInsets.only(right: 22),
                  indicatorSize: TabBarIndicatorSize.tab,
                  indicator: UnderlineTabIndicator(
                    borderSide: BorderSide(color: AppColors.paper, width: 2),
                  ),
                  dividerColor: AppColors.divider,
                  labelColor: AppColors.paper,
                  unselectedLabelColor: AppColors.muted,
                  labelStyle: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                  unselectedLabelStyle: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                  tabs: [
                    Tab(text: '기록'),
                    Tab(text: '핀'),
                    Tab(text: '정복률'),
                  ],
                ),
              ),
              Expanded(
                child: TabBarView(
                  children: [
                    _SessionHistoryTab(
                      source: source,
                      sessionRepository: sessionRepository,
                      conquestAssetDb: conquestService.assetDb,
                      pinService: pinService,
                      onboardingService: onboardingService,
                      onStartExploring: onBackToMap,
                    ),
                    _PinListTab(
                      source: source,
                      pinService: pinService,
                      onboardingService: onboardingService,
                      onAddPinRequested: onAddPinRequested,
                    ),
                    ConquestSummaryView(
                      source: source,
                      conquestService: conquestService,
                      sessionRepository: sessionRepository,
                      currentDongCode: currentDongCode,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// 와이어프레임 `11 다이어리 · 기록 (#diary)` 탭.
class _SessionHistoryTab extends StatefulWidget {
  const _SessionHistoryTab({
    required this.source,
    required this.sessionRepository,
    required this.conquestAssetDb,
    required this.pinService,
    required this.onboardingService,
    required this.onStartExploring,
  });

  final DataSourceMode source;
  final SessionRepository sessionRepository;
  final ConquestAssetDb conquestAssetDb;
  final PinService pinService;
  final OnboardingService? onboardingService;
  final VoidCallback onStartExploring;

  @override
  State<_SessionHistoryTab> createState() => _SessionHistoryTabState();
}

class _SessionHistoryTabState extends State<_SessionHistoryTab> {
  late final Stream<List<ExplorationSession>> _sessions = widget
      .sessionRepository
      .watchSessions(widget.source);
  late final Stream<List<PinViewItem>> _pins = widget.pinService
      .watchActivePins(widget.source);

  @override
  Widget build(BuildContext context) => StreamBuilder<List<ExplorationSession>>(
    stream: _sessions,
    builder: (context, sessions) {
      final List<ExplorationSession>? items = sessions.data;
      if (items == null) return const SizedBox.shrink();
      if (items.isEmpty) {
        return _DiaryEmptyState(
          title: '아직 탐험 기록이 없어요.',
          description: '걸으면 여기에 쌓여요.',
          actionLabel: '탐험 시작하기',
          onAction: widget.onStartExploring,
        );
      }
      return StreamBuilder<List<PinViewItem>>(
        stream: _pins,
        builder: (context, pins) => SessionTimeline(
          sessions: items,
          pins: pins.data ?? const <PinViewItem>[],
          sessionRepository: widget.sessionRepository,
          conquestAssetDb: widget.conquestAssetDb,
          pinService: widget.pinService,
          onPinTap: (PinViewItem item) => _openPinDetail(
            context,
            item: item,
            pinService: widget.pinService,
            source: widget.source,
            onboardingService: widget.onboardingService,
          ),
        ),
      );
    },
  );
}

void _openPinDetail(
  BuildContext context, {
  required PinViewItem item,
  required PinService pinService,
  required DataSourceMode source,
  required OnboardingService? onboardingService,
}) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (_) => PinDetailScreen(
      item: item,
      pinService: pinService,
      source: source,
      onboardingService: onboardingService,
    ),
  ),
);

/// 와이어프레임 `12 다이어리 · 핀 (#pins)` 탭.
class _PinListTab extends StatelessWidget {
  const _PinListTab({
    required this.source,
    required this.pinService,
    this.onboardingService,
    this.onAddPinRequested,
  });

  final DataSourceMode source;
  final PinService pinService;
  final OnboardingService? onboardingService;
  final VoidCallback? onAddPinRequested;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<PinViewItem>>(
      stream: pinService.watchActivePins(source),
      builder: (context, snapshot) {
        final List<PinViewItem> items = snapshot.data ?? const <PinViewItem>[];
        if (items.isEmpty) {
          return _DiaryEmptyState(
            icon: AppIcons.pin,
            title: '아직 남긴 핀이 없어요.',
            description: '지도를 길게 누르거나 내 위치에 핀을 남겨 보세요.',
            actionLabel: onAddPinRequested != null ? '첫 보물 핀 남기기' : null,
            onAction: onAddPinRequested,
          );
        }

        final PinViewItem featured = items.first;

        return ListView(
          padding: const EdgeInsets.all(22),
          children: [
            // 와이어프레임 12: 상단 대표 핀 프리뷰(190pt, rx 20)
            GestureDetector(
              onTap: () => _openDetail(context, featured),
              child: PinPhoto(
                item: featured,
                pinService: pinService,
                width: double.infinity,
                height: 190,
                radius: AppRadius.lg,
              ),
            ),
            const SizedBox(height: 12),
            for (final PinViewItem item in items) ...[
              _PinRow(item: item, onTap: () => _openDetail(context, item)),
              const Divider(),
            ],
          ],
        );
      },
    );
  }

  void _openDetail(BuildContext context, PinViewItem item) => _openPinDetail(
    context,
    item: item,
    pinService: pinService,
    source: source,
    onboardingService: onboardingService,
  );
}

class _PinRow extends StatelessWidget {
  const _PinRow({required this.item, required this.onTap});

  final PinViewItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final DateTime created = DateTime.fromMillisecondsSinceEpoch(
      item.pin.createdAt,
    );
    final String subtitle =
        '${item.dongName ?? item.pickMethod.label}   ·   ${created.month}월 ${created.day}일';

    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 15),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.displayTitle,
                      style: const TextStyle(
                        color: AppColors.paper,
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 13,
                        color: AppColors.muted,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: AppColors.muted),
            ],
          ),
        ),
      ),
    );
  }
}

class _DiaryEmptyState extends StatelessWidget {
  const _DiaryEmptyState({
    this.icon,
    required this.title,
    required this.description,
    this.actionLabel,
    this.onAction,
  });

  final IconData? icon;
  final String title;
  final String description;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox.square(
              dimension: 76,
              child: CustomPaint(
                painter: const _DashedHexPainter(
                  strokeColor: AppColors.fieldEdge,
                  fillColor: AppColors.raised,
                ),
                child: icon == null
                    ? null
                    : Center(
                        child: Icon(icon, size: 28, color: AppColors.muted),
                      ),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              title,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              description,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: AppSpacing.lg),
              OutlinedButton(
                onPressed: onAction,
                style: OutlinedButton.styleFrom(
                  backgroundColor: AppColors.raised,
                  foregroundColor: AppColors.paper,
                  side: BorderSide.none,
                  minimumSize: const Size(180, AppLayout.buttonHeight),
                ),
                child: Text(actionLabel!),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _DashedHexPainter extends CustomPainter {
  const _DashedHexPainter({required this.strokeColor, required this.fillColor});

  final Color strokeColor;
  final Color fillColor;

  @override
  void paint(Canvas canvas, Size size) {
    final Offset center = size.center(Offset.zero);
    final double radius = math.min(size.width, size.height) / 2 - 2;
    final List<Offset> vertices = <Offset>[
      for (int i = 0; i < 6; i++)
        Offset(
          center.dx + radius * math.cos((math.pi / 180) * (60 * i - 90)),
          center.dy + radius * math.sin((math.pi / 180) * (60 * i - 90)),
        ),
    ];

    final Path fillPath = Path()..addPolygon(vertices, true);
    canvas.drawPath(
      fillPath,
      Paint()..color = fillColor.withValues(alpha: 0.45),
    );

    final Paint strokePaint = Paint()
      ..color = strokeColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round;

    const double dashLength = 6.0;
    const double gapLength = 5.0;
    for (int i = 0; i < vertices.length; i++) {
      final Offset p1 = vertices[i];
      final Offset p2 = vertices[(i + 1) % vertices.length];
      final double edgeLength = (p2 - p1).distance;
      final Offset dir = (p2 - p1) / edgeLength;
      double dist = 0;
      while (dist < edgeLength) {
        final double next = math.min(dist + dashLength, edgeLength);
        canvas.drawLine(p1 + dir * dist, p1 + dir * next, strokePaint);
        dist = next + gapLength;
      }
    }
  }

  @override
  bool shouldRepaint(_DashedHexPainter oldDelegate) =>
      oldDelegate.strokeColor != strokeColor ||
      oldDelegate.fillColor != fillColor;
}

/// 와이어프레임 `10 핀 상세 (#detail)`: 사진, 장소명, 행정동·날짜, 메모, `[다시 가기]`(네이버 지도).
class PinDetailScreen extends StatelessWidget {
  const PinDetailScreen({
    super.key,
    required this.item,
    required this.pinService,
    required this.source,
    this.onboardingService,
  });

  final PinViewItem item;
  final PinService pinService;
  final DataSourceMode source;
  final OnboardingService? onboardingService;

  @override
  Widget build(BuildContext context) {
    final DateTime created = DateTime.fromMillisecondsSinceEpoch(
      item.pin.createdAt,
    );
    final String subtitle =
        '${item.dongName ?? item.pickMethod.label}   ·   ${created.month}월 ${created.day}일';

    return Scaffold(
      backgroundColor: AppColors.ink,
      appBar: AppBar(
        title: const Text('핀 상세'),
        centerTitle: true,
        actions: [
          IconButton(
            tooltip: '수정',
            icon: const Icon(Icons.edit_rounded),
            onPressed: () async {
              final bool? updated = await showModalBottomSheet<bool>(
                context: context,
                isScrollControlled: true,
                backgroundColor: AppColors.ink,
                builder: (_) => PinEditorSheet(
                  pinService: pinService,
                  onboardingService: onboardingService,
                  source: source,
                  pickMethod: item.pickMethod,
                  lat: item.pin.lat,
                  lng: item.pin.lng,
                  dongName: item.dongName,
                  initialPlaceName: item.pin.placeName,
                  initialMemo: item.pin.memo,
                  editingPinId: item.pin.id,
                ),
              );
              if (updated == true && context.mounted) {
                Navigator.of(context).pop();
              }
            },
          ),
          IconButton(
            tooltip: '삭제',
            icon: const Icon(
              Icons.delete_outline_rounded,
              color: AppColors.red,
            ),
            onPressed: () async {
              await pinService.deletePin(item.pin.id);
              if (context.mounted) {
                Navigator.of(context).pop();
              }
            },
          ),
        ],
      ),
      body: FoldConstrainedLayout(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.page,
              AppSpacing.sm,
              AppSpacing.page,
              AppSpacing.lg,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: ListView(
                    children: [
                      PinPhoto(
                        item: item,
                        pinService: pinService,
                        width: double.infinity,
                        height: 190,
                        radius: AppRadius.lg,
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      Text(
                        item.displayTitle,
                        style: const TextStyle(
                          color: AppColors.paper,
                          fontSize: 24,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.4,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        subtitle,
                        style: const TextStyle(
                          color: AppColors.muted,
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xl),
                      const Text(
                        '메모',
                        style: TextStyle(
                          color: AppColors.paper,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Container(
                        width: double.infinity,
                        constraints: const BoxConstraints(minHeight: 134),
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          color: AppColors.panel,
                          borderRadius: BorderRadius.circular(AppRadius.card),
                        ),
                        child: Text(
                          item.pin.memo.isNotEmpty
                              ? item.pin.memo
                              : '작성된 메모가 없습니다.',
                          style: TextStyle(
                            color: item.pin.memo.isNotEmpty
                                ? AppColors.paper
                                : AppColors.muted,
                            fontSize: 16,
                            height: 1.55,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                FilledButton(
                  onPressed: () async {
                    final bool ok = await NaverMapLauncher.openWalkDirections(
                      destLat: item.pin.lat,
                      destLng: item.pin.lng,
                      destName: item.displayTitle,
                    );
                    if (!ok && context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('네이버 지도 길찾기를 열 수 없습니다.')),
                      );
                    }
                  },
                  child: const Text('다시 가기'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

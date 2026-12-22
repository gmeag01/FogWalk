import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../conquest/conquest_asset_db.dart';
import '../../conquest/conquest_models.dart';
import '../../conquest/conquest_service.dart';
import '../../conquest/widgets/conquest_summary_view.dart';
import '../../data/database/app_database.dart';
import '../../data/models/data_source_mode.dart';
import '../../data/repositories/session_repository.dart';
import '../../onboarding/onboarding_service.dart';
import '../../sessions/session_summary.dart';
import '../../sessions/widgets/session_summary_screen.dart';
import '../../theme/app_icons.dart';
import '../../theme/app_tokens.dart';
import '../../theme/fold_constrained_layout.dart';
import '../naver_map_launcher.dart';
import '../pin_service.dart';
import 'pin_editor_sheet.dart';

/// 와이어프레임 `11 다이어리 · 기록 (#diary)` & `12 다이어리 · 핀 (#pins)` & `05 정복률`.
///
/// - 상단 3탭(`탐험 기록`, `저장한 핀`, `정복률`) + `lime` 3px 밑줄
/// - 하단 `[지도로 돌아가기]` (`raised #204055`, 56pt)
class DiaryScreen extends StatefulWidget {
  const DiaryScreen({
    super.key,
    required this.source,
    required this.pinService,
    required this.conquestService,
    this.sessionRepository,
    this.onboardingService,
    this.initialTabIndex = 0,
    this.showHeader = false,
    this.onAddPinRequested,
    this.onBackToMap,
  });

  final DataSourceMode source;
  final PinService pinService;
  final ConquestService conquestService;
  final SessionRepository? sessionRepository;
  final OnboardingService? onboardingService;
  final int initialTabIndex;
  final bool showHeader;
  final VoidCallback? onAddPinRequested;
  final VoidCallback? onBackToMap;

  @override
  State<DiaryScreen> createState() => _DiaryScreenState();
}

class _DiaryScreenState extends State<DiaryScreen> {
  late Future<ConquestSummary> _summaryFuture;

  @override
  void initState() {
    super.initState();
    _summaryFuture = widget.conquestService.getConquestSummary(widget.source);
  }

  @override
  void didUpdateWidget(covariant DiaryScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.source != widget.source) {
      _refreshSummary();
    }
  }

  void _refreshSummary() {
    setState(() {
      _summaryFuture = widget.conquestService.getConquestSummary(widget.source);
    });
  }

  @override
  Widget build(BuildContext context) {
    final Widget content = DefaultTabController(
      length: 3,
      initialIndex: widget.initialTabIndex.clamp(0, 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            color: AppColors.ink,
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
            child: const TabBar(
              indicatorColor: AppColors.lime,
              indicatorWeight: 3,
              indicatorSize: TabBarIndicatorSize.label,
              dividerColor: AppColors.divider,
              labelColor: AppColors.lime,
              unselectedLabelColor: AppColors.muted,
              labelStyle: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              unselectedLabelStyle: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
              tabs: [
                Tab(text: '탐험 기록'),
                Tab(text: '저장한 핀'),
                Tab(text: '정복률'),
              ],
            ),
          ),
          Expanded(
            child: TabBarView(
              children: [
                _SessionHistoryTab(
                  source: widget.source,
                  sessionRepository: widget.sessionRepository,
                  conquestAssetDb: widget.conquestService.assetDb,
                ),
                _PinListTab(
                  source: widget.source,
                  pinService: widget.pinService,
                  onboardingService: widget.onboardingService,
                  onAddPinRequested: widget.onAddPinRequested,
                ),
                FutureBuilder<ConquestSummary>(
                  future: _summaryFuture,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    final ConquestSummary? summary = snapshot.data;
                    if (summary == null) {
                      return const Center(child: Text('정복률 정보를 불러오지 못했습니다.'));
                    }
                    return RefreshIndicator(
                      onRefresh: () async => _refreshSummary(),
                      child: ConquestSummaryView(
                        summary: summary,
                        isDemoMode: widget.source == DataSourceMode.demo,
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
          if (widget.onBackToMap != null)
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.page,
                  AppSpacing.xs,
                  AppSpacing.page,
                  AppSpacing.md,
                ),
                child: OutlinedButton(
                  onPressed: widget.onBackToMap,
                  child: const Text('지도로 돌아가기'),
                ),
              ),
            ),
        ],
      ),
    );

    if (!widget.showHeader) {
      return content;
    }

    return Scaffold(
      backgroundColor: AppColors.ink,
      appBar: AppBar(title: const Text('다이어리'), centerTitle: true),
      body: FoldConstrainedLayout(child: content),
    );
  }
}

/// 와이어프레임 `11 다이어리 · 기록 (#diary)` 탭.
class _SessionHistoryTab extends StatelessWidget {
  const _SessionHistoryTab({
    required this.source,
    required this.sessionRepository,
    required this.conquestAssetDb,
  });

  final DataSourceMode source;
  final SessionRepository? sessionRepository;
  final ConquestAssetDb conquestAssetDb;

  @override
  Widget build(BuildContext context) {
    final SessionRepository? repo = sessionRepository;
    if (repo == null) {
      return const _DiaryEmptyState(
        icon: AppIcons.walk,
        title: '탐험 기록이 아직 없습니다.',
        description: '지도에서 탐험 ON → OFF를 완료하면\n도보 거리와 해금 칸 기록이 여기에 쌓여요.',
      );
    }

    return StreamBuilder<List<ExplorationSession>>(
      stream: repo.watchSessions(source),
      builder: (context, snapshot) {
        final List<ExplorationSession> sessions =
            snapshot.data ?? const <ExplorationSession>[];
        if (sessions.isEmpty) {
          return const _DiaryEmptyState(
            icon: AppIcons.walk,
            title: '탐험 기록이 아직 없습니다.',
            description: '지도에서 탐험 ON → OFF를 완료하면\n도보 거리와 해금 칸 기록이 여기에 쌓여요.',
          );
        }

        // 월별 그룹 헤더 + 카드 렌더링
        final List<Widget> children = <Widget>[];
        int? lastMonth;
        for (final ExplorationSession s in sessions) {
          final DateTime dt = DateTime.fromMillisecondsSinceEpoch(s.startedAt);
          if (lastMonth != dt.month) {
            if (children.isNotEmpty) {
              children.add(const SizedBox(height: AppSpacing.md));
            }
            children.add(
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                child: Text(
                  '${dt.month}월',
                  style: const TextStyle(
                    color: AppColors.paper,
                    fontSize: 23,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            );
            lastMonth = dt.month;
          }

          final String? topDongCode = topDongGain(s)?.key;
          final String? dongName = topDongCode == null
              ? null
              : conquestAssetDb.getDong(topDongCode)?.name;
          children.add(
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Material(
                color: AppColors.panel,
                borderRadius: BorderRadius.circular(AppRadius.card),
                child: InkWell(
                  borderRadius: BorderRadius.circular(AppRadius.card),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => SessionSummaryScreen(
                        sessionId: s.id,
                        sessionRepository: repo,
                        conquestAssetDb: conquestAssetDb,
                      ),
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 15,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                dongName ?? '새로 연 칸 ${s.newCells}칸',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: AppColors.paper,
                                  fontSize: 17,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '${formatDate(s.startedAt)}   ·   ${formatWalkTime(s.walkDurationS)}',
                                style: const TextStyle(
                                  color: AppColors.muted,
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          formatKm(s.walkDistanceM),
                          style: const TextStyle(
                            color: AppColors.lime,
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
                  ),
                ),
              ),
            ),
          );
        }

        return ListView(
          padding: const EdgeInsets.all(AppSpacing.page),
          children: children,
        );
      },
    );
  }
}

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
            title: '저장된 보물 핀이 아직 없습니다.',
            description: '지도를 길게 누르거나 내 위치에 핀을 저장해\n나만의 탐험 다이어리를 채워보세요.',
            actionLabel: onAddPinRequested != null ? '첫 보물 핀 남기기' : null,
            onAction: onAddPinRequested,
          );
        }

        final PinViewItem featured = items.first;

        return ListView(
          padding: const EdgeInsets.all(AppSpacing.page),
          children: [
            // 와이어프레임 12: 상단 대표 핀 프리뷰(190pt, rx 20)
            GestureDetector(
              onTap: () => _openDetail(context, featured),
              child: _FeaturedPinPreview(
                relativePath: featured.pin.photoPath,
                pinService: pinService,
              ),
            ),
            const SizedBox(height: 12),
            ...items.map(
              (PinViewItem item) => Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _PinCard(
                  item: item,
                  onTap: () => _openDetail(context, item),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  void _openDetail(BuildContext context, PinViewItem item) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PinDetailScreen(
          item: item,
          pinService: pinService,
          source: source,
          onboardingService: onboardingService,
        ),
      ),
    );
  }
}

class _FeaturedPinPreview extends StatelessWidget {
  const _FeaturedPinPreview({
    required this.relativePath,
    required this.pinService,
  });

  final String? relativePath;
  final PinService pinService;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<File?>(
      future: pinService.resolvePhotoFile(relativePath),
      builder: (context, snapshot) {
        final File? file = snapshot.data;
        if (file != null) {
          return ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.lg),
            child: Image.file(
              file,
              height: 190,
              width: double.infinity,
              fit: BoxFit.cover,
            ),
          );
        }
        return Container(
          height: 160,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.lg),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: <Color>[Color(0xFF254952), Color(0xFF152E40)],
            ),
          ),
          child: const Center(
            child: Icon(AppIcons.pin, size: 40, color: AppColors.lime),
          ),
        );
      },
    );
  }
}

class _PinCard extends StatelessWidget {
  const _PinCard({required this.item, required this.onTap});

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
      color: AppColors.panel,
      borderRadius: BorderRadius.circular(AppRadius.card),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.card),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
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
    required this.icon,
    required this.title,
    required this.description,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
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
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: AppColors.panel,
                borderRadius: BorderRadius.circular(AppRadius.lg),
                border: Border.all(color: AppColors.edge),
              ),
              child: Icon(icon, size: 30, color: AppColors.lime),
            ),
            const SizedBox(height: AppSpacing.md),
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: AppSpacing.xs),
            Text(
              description,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: AppSpacing.lg),
              FilledButton.icon(
                onPressed: onAction,
                icon: const Icon(AppIcons.pinAdd, size: 18),
                label: Text(actionLabel!),
              ),
            ],
          ],
        ),
      ),
    );
  }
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
                      _FeaturedPinPreview(
                        relativePath: item.pin.photoPath,
                        pinService: pinService,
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

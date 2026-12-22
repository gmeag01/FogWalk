import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../data/database/app_database.dart';
import '../../theme/app_tokens.dart';
import '../session_summary.dart';
import 'session_sketch.dart';

/// 와이어프레임 `07 공유 · 스토리 (#story)`, `08 공유 · 피드 (#square)`.
class ShareCardScreen extends StatefulWidget {
  const ShareCardScreen({super.key, required this.summary});

  final SessionSummary summary;

  @override
  State<ShareCardScreen> createState() => _ShareCardScreenState();
}

class _ShareCardScreenState extends State<ShareCardScreen> {
  final GlobalKey _cardKey = GlobalKey();
  late final SharedShape _shape = trimForSharing(
    widget.summary.route,
    widget.summary.newCells,
  );
  bool _square = false;
  bool _sharing = false;

  Future<void> _share() async {
    setState(() => _sharing = true);
    try {
      final RenderRepaintBoundary card =
          _cardKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      // 카드 폭 360 → 이미지 폭 1080
      final ui.Image image = await card.toImage(pixelRatio: 3);
      final ByteData? png = await image.toByteData(
        format: ui.ImageByteFormat.png,
      );
      image.dispose();
      final ShareResult result = await SharePlus.instance.share(
        ShareParams(
          files: <XFile>[
            XFile.fromData(png!.buffer.asUint8List(), mimeType: 'image/png'),
          ],
          fileNameOverrides: const <String>['fogwalk.png'],
          text: shareText(widget.summary),
        ),
      );
      if (mounted && result.status == ShareResultStatus.success) {
        Navigator.of(context).pop();
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('공유 카드를 보내지 못했습니다.')));
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.ink,
      appBar: AppBar(title: const Text('공유 카드'), centerTitle: true),
      body: SafeArea(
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
                child: FittedBox(
                  // 둥근 모서리는 미리보기에만 있고 보내는 이미지에는 없다
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(AppRadius.lg),
                    child: RepaintBoundary(
                      key: _cardKey,
                      child: _ShareCard(
                        summary: widget.summary,
                        shape: _shape,
                        square: _square,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              const Text(
                '경로 양 끝 200m는 공유에서 제외돼요.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.muted, fontSize: 13),
              ),
              DefaultTabController(
                length: 2,
                child: TabBar(
                  onTap: (int i) => setState(() => _square = i == 1),
                  indicatorColor: AppColors.lime,
                  indicatorWeight: 3,
                  indicatorSize: TabBarIndicatorSize.label,
                  dividerColor: Colors.transparent,
                  labelColor: AppColors.lime,
                  unselectedLabelColor: AppColors.muted,
                  labelStyle: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                  tabs: const [
                    Tab(text: '스토리 9:16'),
                    Tab(text: '피드 1:1'),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              FilledButton(
                onPressed: _sharing ? null : _share,
                child: const Text('공유하기'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// SES-6: 이미지와 함께 보내는 짧은 문구.
String shareText(SessionSummary summary) {
  final ExplorationSession s = summary.session;
  final String where = summary.dongName == null ? '' : '${summary.dongName}에서 ';
  final String km = formatKm(s.walkDistanceM);
  return s.newCells == 0
      ? '$where$km를 걸었어요. #FogWalk'
      : '$where$km를 걷고 안개 ${s.newCells}칸을 걷어 냈어요. #FogWalk';
}

/// 공유 이미지. 기기 테마·글자 크기와 상관없이 늘 같은 모양이다(DESIGN.md 4-6).
class _ShareCard extends StatelessWidget {
  const _ShareCard({
    required this.summary,
    required this.shape,
    required this.square,
  });

  static const Color _bg = Color(0xFF121417);
  static const Color _text = Color(0xFFF3F5F7);
  static const Color _textMuted = Color(0xFFA3ABB5);
  static const Color _accent = Color(0xFF5EE6A8);

  final SessionSummary summary;
  final SharedShape shape;
  final bool square;

  @override
  Widget build(BuildContext context) {
    final ExplorationSession s = summary.session;
    final String date = formatDate(s.startedAt);
    final String? dong = summary.dongName;
    return MediaQuery.withNoTextScaling(
      child: Container(
        width: 360,
        height: square ? 360 : 640,
        color: _bg,
        padding: const EdgeInsets.all(28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'FOGWALK',
              style: TextStyle(
                color: _accent,
                fontSize: 15,
                fontWeight: FontWeight.w700,
                letterSpacing: 3,
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: SessionSketch(
                  route: shape.route,
                  newCells: shape.newCells,
                  routeColor: _accent,
                  cellColor: _accent.withValues(alpha: 0.18),
                ),
              ),
            ),
            Text(
              '${formatKm(s.walkDistanceM)} · ${s.newCells}칸',
              style: const TextStyle(
                color: _text,
                fontSize: 32,
                fontWeight: FontWeight.w700,
              ),
            ),
            if (!square && dong != null)
              Text(
                '$dong을 걷다',
                style: const TextStyle(
                  color: _text,
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                ),
              ),
            const SizedBox(height: 4),
            Text(
              square
                  ? <String>[?dong, date].join(' · ')
                  : '${formatWalkTime(s.walkDurationS)} / '
                        '${formatCount(s.steps)}걸음 · $date',
              style: const TextStyle(color: _textMuted, fontSize: 15),
            ),
          ],
        ),
      ),
    );
  }
}

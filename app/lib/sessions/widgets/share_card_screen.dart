import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_naver_map/flutter_naver_map.dart';
// 지도 캡처에는 로고가 빠져서 플러그인의 로고를 직접 그린다. 공개된 진입점이 없다
// ignore: implementation_imports
import 'package:flutter_naver_map/src/widget/elements/naver_logo_widget.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../data/database/app_database.dart';
import '../../fog/naver_map_bootstrap.dart';
import '../../theme/app_tokens.dart';
import '../../theme/fold_constrained_layout.dart';
import '../session_summary.dart';
import 'session_map.dart';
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

  /// 200m를 잘라 남은 경로가 없으면 카드에는 집 근처일 수 있는 칸만 남는다.
  /// 그 칸을 지도에 올리면 위치가 드러나므로 지도를 깔지 않는다(SES-5).
  late final bool _useMap =
      NaverMapBootstrap.isInitialized && _shape.route.isNotEmpty;

  // 비율(1:1이면 true)마다 지도를 따로 캡처한다
  final Map<bool, ImageProvider> _maps = <bool, ImageProvider>{};
  final Map<bool, Completer<void>> _mapDone = <bool, Completer<void>>{
    false: Completer<void>(),
    true: Completer<void>(),
  };

  /// 네이티브 지도는 위젯 이미지 변환에 찍히지 않아서 캡처한 이미지를 카드에 넣는다.
  Future<void> _captureMap(NaverMapController controller, bool square) async {
    try {
      final File file = await controller.takeSnapshot(compressQuality: 95);
      final MemoryImage image = MemoryImage(await file.readAsBytes());
      await file.delete();
      if (!mounted) return;
      await precacheImage(image, context);
      if (mounted) setState(() => _maps[square] = image);
    } catch (_) {
      // 지도 없는 카드를 그대로 쓴다
    } finally {
      _finishMap(square);
    }
  }

  void _finishMap(bool square) {
    if (!_mapDone[square]!.isCompleted) _mapDone[square]!.complete();
  }

  Future<void> _share() async {
    setState(() => _sharing = true);
    try {
      if (_useMap) {
        final bool square = _square;
        // 오프라인이면 지도가 오지 않으니 잠깐만 기다리고 지도 없이 보낸다
        await _mapDone[square]!.future.timeout(
          const Duration(seconds: 5),
          onTimeout: () => _finishMap(square),
        );
        await WidgetsBinding.instance.endOfFrame;
        if (!mounted) return;
      }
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

  Widget _captureSource() {
    final bool square = _square;
    return RouteBackgroundMap(
      key: ValueKey<bool>(square),
      viewport: RouteViewport.fit(
        route: _shape.route,
        newCells: _shape.newCells,
        size: ShareCard.sizeOf(square: square),
        padding: ShareCard.sketchPadding(square: square),
      )!,
      onLoaded: (NaverMapController c) => _captureMap(c, square),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.ink,
      appBar: AppBar(title: const Text('공유 카드'), centerTitle: true),
      body: FoldConstrainedLayout(
        child: SafeArea(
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
                      child: Stack(
                        children: [
                          // 캡처가 끝날 때까지만 카드 뒤에 숨겨 둔다
                          if (_useMap && !_maps.containsKey(_square))
                            Positioned.fill(child: _captureSource()),
                          RepaintBoundary(
                            key: _cardKey,
                            child: ShareCard(
                              summary: widget.summary,
                              shape: _shape,
                              square: _square,
                              map: _maps[_square],
                            ),
                          ),
                        ],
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
                    indicatorColor: AppColors.paper,
                    indicatorWeight: 2,
                    indicatorSize: TabBarIndicatorSize.label,
                    dividerColor: Colors.transparent,
                    labelColor: AppColors.paper,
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
                  child: Text(_sharing ? '카드 준비 중' : '공유하기'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// SES-6: 이미지와 함께 보내는 짧은 문구.
String shareText(SessionSummary summary) {
  final ExplorationSession s = summary.session;
  final String where = summary.place == null ? '' : '${summary.place} ';
  final String km = formatKm(s.walkDistanceM);
  return s.newCells == 0
      ? '$where$km를 걸었어요. #FogWalk'
      : '$where$km를 걷고 안개 ${s.newCells}칸을 걷어 냈어요. #FogWalk';
}

/// 공유 이미지. 기기 테마·글자 크기와 상관없이 늘 같은 모양이다(DESIGN.md 4-6).
class ShareCard extends StatelessWidget {
  const ShareCard({
    super.key,
    required this.summary,
    required this.shape,
    required this.square,
    this.map,
  });

  // 지도를 깐 카드는 DESIGN.md 라이트 색, 지도 없는 카드는 다크 색을 쓴다
  Color get _bg => Color(map == null ? 0xFF121417 : 0xFFF5F7F8);
  Color get _text => Color(map == null ? 0xFFF3F5F7 : 0xFF17202A);
  Color get _textMuted => Color(map == null ? 0xFFA3ABB5 : 0xFF5F6B76);
  Color get _accent =>
      map == null ? const Color(0xFF5EE6A8) : RouteMapColors.route;
  static const double _margin = 28;

  static Size sizeOf({required bool square}) => Size(360, square ? 360 : 640);

  /// 위 워드마크와 아래 글자 자리를 뺀 그림 영역.
  static EdgeInsets sketchPadding({required bool square}) =>
      EdgeInsets.fromLTRB(_margin, 72, _margin, square ? 116 : 144);

  final SessionSummary summary;
  final SharedShape shape;
  final bool square;

  /// 카드와 같은 크기로 캡처한 지도. 없으면 어두운 바탕만 쓴다.
  final ImageProvider? map;

  @override
  Widget build(BuildContext context) {
    final ExplorationSession s = summary.session;
    final String date = formatDate(s.startedAt);
    final String? dong = summary.dongName;
    final EdgeInsets sketch = sketchPadding(square: square);
    final Size size = sizeOf(square: square);
    return MediaQuery.withNoTextScaling(
      child: Container(
        width: size.width,
        height: size.height,
        color: _bg,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (map != null) ...[
              Image(image: map!, fit: BoxFit.fill),
              // 지도 위에서도 글자가 읽히게 위아래만 바탕색으로 덮는다
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: <Color>[
                      _bg.withValues(alpha: 0.85),
                      _bg.withValues(alpha: 0),
                      _bg.withValues(alpha: 0),
                      _bg.withValues(alpha: 0.92),
                    ],
                    stops: <double>[
                      0,
                      sketch.top * 1.4 / size.height,
                      1 - sketch.bottom * 1.5 / size.height,
                      1 - sketch.bottom * 0.8 / size.height,
                    ],
                  ),
                ),
              ),
            ],
            SessionSketch(
              route: shape.route,
              newCells: shape.newCells,
              routeColor: _accent,
              cellColor: map == null
                  ? _accent.withValues(alpha: 0.18)
                  : RouteMapColors.cell,
              routeOutline: map == null ? null : RouteMapColors.outline,
              padding: sketch,
            ),
            Padding(
              padding: const EdgeInsets.all(_margin),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'FOGWALK',
                        style: TextStyle(
                          color: _accent,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 3,
                        ),
                      ),
                      if (map != null)
                        const NMapLogoWidget(
                          naverMapController: null,
                          logoClickEnable: false,
                        ),
                    ],
                  ),
                  const Spacer(),
                  Text(
                    '${formatKm(s.walkDistanceM)} · ${s.newCells}칸',
                    style: TextStyle(
                      color: _text,
                      fontSize: 32,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (!square && dong != null)
                    Text(
                      '$dong을 걷다',
                      style: TextStyle(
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
                    style: TextStyle(color: _textMuted, fontSize: 15),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

import 'dart:math' as math;

import 'package:flutter_naver_map/flutter_naver_map.dart';
import 'package:material_ui/material_ui.dart';

import '../../fog/naver_map_bootstrap.dart';
import '../../theme/app_tokens.dart';
import '../../theme/fold_constrained_layout.dart';
import '../../unlock/geo.dart';

/// 상태·예외 화면 설계 `#24 핀 위치 직접 옮기기 (#pin-adjust)` 확정 결과.
final class PinAdjustResult {
  const PinAdjustResult({required this.lat, required this.lng});

  final double lat;
  final double lng;
}

/// 대상 좌표가 마지막 측정점([anchorLat], [anchorLng]) 기준 [maxRadiusMeters] 오차 원 밖이면
/// 원 가장자리 좌표로 고정해 돌려준다 (`PIN-3`).
({double lat, double lng, bool clamped, double distanceMeters})
clampPinToErrorRadius({
  required double anchorLat,
  required double anchorLng,
  required double targetLat,
  required double targetLng,
  required double maxRadiusMeters,
}) {
  final double dist = distanceM(anchorLat, anchorLng, targetLat, targetLng);
  if (maxRadiusMeters <= 0 || dist <= maxRadiusMeters) {
    return (
      lat: targetLat,
      lng: targetLng,
      clamped: false,
      distanceMeters: dist,
    );
  }
  final double ratio = maxRadiusMeters / dist;
  return (
    lat: anchorLat + (targetLat - anchorLat) * ratio,
    lng: anchorLng + (targetLng - anchorLng) * ratio,
    clamped: true,
    distanceMeters: maxRadiusMeters,
  );
}

/// 상태·예외 화면 설계 `#24 핀 위치 직접 옮기기 (#pin-adjust)`, 요구사항 `PIN-3`.
///
/// 15초 안에 30m 이하 정밀 위치를 잡지 못했을 때 열리며,
/// 지도를 끌어 화면 가운데 고정 핀을 오차 원(최대 반경 100m) 안에서 맞춘다.
class PinAdjustScreen extends StatefulWidget {
  const PinAdjustScreen({
    super.key,
    required this.anchorLat,
    required this.anchorLng,
    this.radiusMeters = 100.0,
  });

  final double anchorLat;
  final double anchorLng;

  /// 오차 원 반경(m). 설계에 따라 최소 30m ~ 최대 100m로 제한한다.
  final double radiusMeters;

  @override
  State<PinAdjustScreen> createState() => _PinAdjustScreenState();
}

class _PinAdjustScreenState extends State<PinAdjustScreen> {
  static const double _fallbackCircleRadiusPx = 96.0;
  static const double _metersPerDegreeLat = 111320.0;

  NaverMapController? _mapController;
  bool _recentering = false;

  late double _selectedLat = widget.anchorLat;
  late double _selectedLng = widget.anchorLng;
  Offset _fallbackAnchorOffsetPx = Offset.zero;
  bool _hitBoundary = false;

  double get _effectiveRadiusMeters =>
      widget.radiusMeters.clamp(30.0, 100.0).toDouble();

  Future<void> _onMapReady(NaverMapController controller) async {
    _mapController = controller;
    final NLatLng anchor = NLatLng(widget.anchorLat, widget.anchorLng);
    try {
      await controller.addOverlayAll(<NAddableOverlay>{
        NCircleOverlay(
          id: 'pin_adjust_error_circle',
          center: anchor,
          radius: _effectiveRadiusMeters,
          color: AppColors.aqua.withValues(alpha: 0.14),
          outlineColor: AppColors.aqua,
          outlineWidth: 2,
        ),
        NCircleOverlay(
          id: 'pin_adjust_anchor_dot',
          center: anchor,
          radius: 2.5,
          color: AppColors.muted,
          outlineColor: AppColors.panel,
          outlineWidth: 1.5,
        ),
      });
    } catch (_) {
      // 오버레이 추가 실패 시에도 핀 위치 조정은 계속 진행한다.
    }
  }

  Future<void> _onCameraIdle() async {
    final NaverMapController? controller = _mapController;
    if (controller == null || _recentering) {
      return;
    }
    try {
      final NCameraPosition pos = await controller.getCameraPosition();
      final ({double lat, double lng, bool clamped, double distanceMeters})
      clamped = clampPinToErrorRadius(
        anchorLat: widget.anchorLat,
        anchorLng: widget.anchorLng,
        targetLat: pos.target.latitude,
        targetLng: pos.target.longitude,
        maxRadiusMeters: _effectiveRadiusMeters,
      );
      if (!mounted) return;
      setState(() {
        _selectedLat = clamped.lat;
        _selectedLng = clamped.lng;
        _hitBoundary = clamped.clamped;
      });
      if (clamped.clamped) {
        _recentering = true;
        try {
          await controller.updateCamera(
            NCameraUpdate.withParams(target: NLatLng(clamped.lat, clamped.lng)),
          );
        } finally {
          _recentering = false;
        }
      }
    } catch (_) {
      // 카메라 조회 실패는 무시하고 직전 유효 좌표를 유지한다.
    }
  }

  void _handleFallbackPanUpdate(DragUpdateDetails details) {
    // 지도를 드래그하면 마지막 측정점(anchor)이 손가락 방향으로 이동하므로
    // 중앙 고정 핀의 상대 좌표는 반대 방향(-delta)으로 변한다.
    final Offset nextAnchorOffset = _fallbackAnchorOffsetPx + details.delta;
    final double metersPerPx = _effectiveRadiusMeters / _fallbackCircleRadiusPx;
    final double eastMeters = -nextAnchorOffset.dx * metersPerPx;
    final double northMeters = nextAnchorOffset.dy * metersPerPx;
    final double cosLat = math
        .cos(widget.anchorLat * math.pi / 180.0)
        .abs()
        .clamp(0.1, 1.0);
    final double candidateLat =
        widget.anchorLat + (northMeters / _metersPerDegreeLat);
    final double candidateLng =
        widget.anchorLng + (eastMeters / (_metersPerDegreeLat * cosLat));

    final ({double lat, double lng, bool clamped, double distanceMeters})
    clamped = clampPinToErrorRadius(
      anchorLat: widget.anchorLat,
      anchorLng: widget.anchorLng,
      targetLat: candidateLat,
      targetLng: candidateLng,
      maxRadiusMeters: _effectiveRadiusMeters,
    );

    Offset visualAnchorOffset = nextAnchorOffset;
    if (clamped.clamped && nextAnchorOffset.distance > 0) {
      visualAnchorOffset =
          nextAnchorOffset *
          (_fallbackCircleRadiusPx / nextAnchorOffset.distance);
    }

    setState(() {
      _selectedLat = clamped.lat;
      _selectedLng = clamped.lng;
      _fallbackAnchorOffsetPx = visualAnchorOffset;
      _hitBoundary = clamped.clamped;
    });
  }

  @override
  Widget build(BuildContext context) {
    final int radiusLabel = _effectiveRadiusMeters.round();
    return Scaffold(
      backgroundColor: AppColors.fog,
      body: Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(
            child: NaverMapBootstrap.isInitialized
                ? NaverMap(
                    options: NaverMapViewOptions(
                      initialCameraPosition: NCameraPosition(
                        target: NLatLng(widget.anchorLat, widget.anchorLng),
                        zoom: 17.0,
                      ),
                      mapType: NMapType.basic,
                      indoorEnable: false,
                      compassEnable: false,
                      locationButtonEnable: false,
                      scaleBarEnable: false,
                    ),
                    onMapReady: _onMapReady,
                    onCameraIdle: _onCameraIdle,
                  )
                : GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onPanUpdate: _handleFallbackPanUpdate,
                    child: CustomPaint(
                      painter: _FallbackAdjustMapPainter(
                        anchorOffset: _fallbackAnchorOffsetPx,
                        circleRadiusPx: _fallbackCircleRadiusPx,
                      ),
                      child: const SizedBox.expand(),
                    ),
                  ),
          ),

          // 화면 정중앙 고정 핀 (시안 24번: 강조색 핀 하나만 남겨 옮길 대상이 바로 보이게 한다)
          IgnorePointer(
            child: Center(
              child: Transform.translate(
                offset: const Offset(0, -18),
                child: const _CenterPinMarker(),
              ),
            ),
          ),

          // 폴드 7 펼침 화면에서도 상·하단 카드만 480dp 가운데 정렬하고 지도는 전체 폭을 쓴다.
          Positioned.fill(
            child: FoldConstrainedLayout.overlay(
              child: Stack(
                children: [
                  Positioned(
                    top: 0,
                    left: AppSpacing.md,
                    right: AppSpacing.md,
                    child: SafeArea(
                      bottom: false,
                      child: Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: AppColors.panel,
                            borderRadius: BorderRadius.circular(AppRadius.card),
                            border: Border.all(color: AppColors.edge, width: 1),
                            boxShadow: AppShadows.floating,
                          ),
                          child: const Padding(
                            padding: EdgeInsets.fromLTRB(20, 18, 20, 18),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '위치를 정확히 잡지 못했어요',
                                  style: TextStyle(
                                    color: AppColors.paper,
                                    fontSize: 18,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: -0.3,
                                  ),
                                ),
                                SizedBox(height: 4),
                                Text(
                                  '핀을 끌어 실제 위치에 맞춰 주세요.',
                                  style: TextStyle(
                                    color: AppColors.muted,
                                    fontSize: 14,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    left: AppSpacing.md,
                    right: AppSpacing.md,
                    bottom: 14,
                    child: SafeArea(
                      top: false,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: AppColors.panel,
                          borderRadius: BorderRadius.circular(AppRadius.xl),
                          border: Border.all(color: AppColors.edge, width: 1),
                          boxShadow: AppShadows.floating,
                        ),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(18, 14, 18, 16),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                _hitBoundary
                                    ? '오차 범위 안에서만 옮길 수 있어요.'
                                    : '오차 범위 안에서만 옮길 수 있어요 · 반경 ${radiusLabel}m',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: _hitBoundary
                                      ? AppColors.amber
                                      : AppColors.muted,
                                  fontSize: 12,
                                  fontWeight: _hitBoundary
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                ),
                              ),
                              const SizedBox(height: 12),
                              Row(
                                children: [
                                  Expanded(
                                    flex: 100,
                                    child: OutlinedButton(
                                      onPressed: () =>
                                          Navigator.of(context).pop(null),
                                      style: OutlinedButton.styleFrom(
                                        backgroundColor: AppColors.raised,
                                        foregroundColor: AppColors.paper,
                                        side: BorderSide.none,
                                      ),
                                      child: const Text('취소'),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    flex: 226,
                                    child: FilledButton(
                                      onPressed: () => Navigator.of(context)
                                          .pop(
                                            PinAdjustResult(
                                              lat: _selectedLat,
                                              lng: _selectedLng,
                                            ),
                                          ),
                                      child: const Text('이 위치로 정하기'),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CenterPinMarker extends StatelessWidget {
  const _CenterPinMarker();

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: Alignment.center,
      children: [
        const Icon(Icons.location_on_rounded, size: 46, color: AppColors.lime),
        Positioned(
          top: 11,
          child: Container(
            width: 11,
            height: 11,
            decoration: const BoxDecoration(
              color: AppColors.paper,
              shape: BoxShape.circle,
            ),
          ),
        ),
      ],
    );
  }
}

class _FallbackAdjustMapPainter extends CustomPainter {
  const _FallbackAdjustMapPainter({
    required this.anchorOffset,
    required this.circleRadiusPx,
  });

  final Offset anchorOffset;
  final double circleRadiusPx;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = AppColors.fog);
    final Offset anchorCenter = size.center(Offset.zero) + anchorOffset;

    canvas.drawCircle(
      anchorCenter,
      circleRadiusPx,
      Paint()..color = AppColors.aqua.withValues(alpha: 0.14),
    );

    final Paint dashPaint = Paint()
      ..color = AppColors.aqua
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    const int segments = 36;
    const double sweep = (math.pi * 2) / segments;
    for (int i = 0; i < segments; i += 2) {
      canvas.drawArc(
        Rect.fromCircle(center: anchorCenter, radius: circleRadiusPx),
        i * sweep,
        sweep * 0.65,
        false,
        dashPaint,
      );
    }

    canvas.drawCircle(anchorCenter, 6, Paint()..color = AppColors.panel);
    canvas.drawCircle(
      anchorCenter,
      5,
      Paint()
        ..color = AppColors.muted
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(_FallbackAdjustMapPainter oldDelegate) =>
      oldDelegate.anchorOffset != anchorOffset ||
      oldDelegate.circleRadiusPx != circleRadiusPx;
}

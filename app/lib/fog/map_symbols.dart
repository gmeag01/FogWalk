import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_naver_map/flutter_naver_map.dart';

import '../theme/app_tokens.dart';

/// 추천 스팟 카운트 기반 단계 (1~2명 / 3~4명 / 5명+).
enum RecommendationTier {
  hidden(label: '나만 아는 히든스팟', color: AppColors.aqua),
  rising(label: '핫플 되기 전 스팟', color: AppColors.amber),
  hot(label: '이 동네 핫플', color: AppColors.red);

  const RecommendationTier({required this.label, required this.color});

  static const int defaultRisingMinCount = 3;
  static const int defaultHotMinCount = 5;

  final String label;
  final Color color;

  static RecommendationTier fromPinCount(
    int count, {
    int risingMin = defaultRisingMinCount,
    int hotMin = defaultHotMinCount,
  }) {
    if (count >= hotMin) return RecommendationTier.hot;
    if (count >= risingMin) return RecommendationTier.rising;
    return RecommendationTier.hidden;
  }
}

/// 지도 위 핀, 내 위치 점, 패시브 발견 마커, 추천 스팟 마커 심볼.
/// 네이버 지도 마커와 지도 없는 그림이 같은 모양을 쓴다.
abstract final class MapSymbols {
  static const Size pinSize = Size(26, 32);

  /// 핀 끝이 닿는 자리(이미지 안 비율).
  static const NPoint pinAnchor = NPoint(0.5, 29 / 32);
  static const Size locationSize = Size.square(92);

  static const Size discoverySize = Size.square(40);
  static const NPoint discoveryAnchor = NPoint.relativeCenter;

  static const Size recommendationSize = Size(30, 36);
  static const NPoint recommendationAnchor = NPoint(0.5, 33 / 36);

  static void paintPin(Canvas canvas, Offset tip) {
    final Path drop = _dropPath(tip, width: 11, height: 26);
    canvas.drawPath(
      drop,
      Paint()
        ..color = AppColors.onAccent
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = 4,
    );
    canvas.drawPath(drop, Paint()..color = AppColors.paper);
    canvas.drawCircle(
      tip.translate(0, -16),
      3.4,
      Paint()..color = AppColors.onAccent,
    );
  }

  /// [heading]이면 위쪽(북쪽)을 향한 부채꼴을 더한다. 방향은 마커를 돌려서 맞춘다.
  static void paintLocation(
    Canvas canvas,
    Offset center, {
    required bool heading,
  }) {
    final Paint soft = Paint()..color = AppColors.lime.withValues(alpha: 0.16);
    if (heading) {
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: 43),
        -math.pi / 2 - 0.38,
        0.76,
        true,
        soft,
      );
    }
    canvas.drawCircle(center, 20, soft);
    canvas.drawCircle(center, 9.5, Paint()..color = AppColors.onAccent);
    canvas.drawCircle(center, 6.5, Paint()..color = AppColors.lime);
  }

  /// 패시브 모드에서 미해금 안개 위에 표시하는 발견 마커(점선 원 + 발자국).
  static void paintDiscovery(Canvas canvas, Offset center) {
    canvas.drawCircle(
      center,
      14,
      Paint()..color = AppColors.onAccent.withValues(alpha: 0.92),
    );

    const int dashCount = 12;
    const double stepAngle = 2 * math.pi / dashCount;
    const double dashSweep = stepAngle * 0.56;
    final Rect ringRect = Rect.fromCircle(center: center, radius: 16);
    final Paint dashPaint = Paint()
      ..color = AppColors.muted
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round;
    for (int i = 0; i < dashCount; i++) {
      canvas.drawArc(ringRect, i * stepAngle, dashSweep, false, dashPaint);
    }

    final Paint footPaint = Paint()..color = AppColors.paper;
    _paintFootprint(
      canvas,
      center.translate(-3.8, 1.4),
      angleRad: -0.22,
      paint: footPaint,
    );
    _paintFootprint(
      canvas,
      center.translate(3.8, -1.6),
      angleRad: 0.22,
      paint: footPaint,
    );
  }

  /// 추천 스팟 3단계 마커(드롭형 핀 + 티어별 색상 및 내부 고유 심볼).
  static void paintRecommendation(
    Canvas canvas,
    Offset tip,
    RecommendationTier tier,
  ) {
    final Path drop = _dropPath(tip, width: 13, height: 30);
    canvas.drawPath(
      drop,
      Paint()
        ..color = AppColors.onAccent
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = 4,
    );
    canvas.drawPath(drop, Paint()..color = tier.color);

    final Offset glyphCenter = tip.translate(0, -18.5);
    switch (tier) {
      case RecommendationTier.hidden:
        _paintSparkle(canvas, glyphCenter, radius: 6.2);
      case RecommendationTier.rising:
        _paintUpChevron(canvas, glyphCenter, halfWidth: 5.5, height: 6.0);
      case RecommendationTier.hot:
        _paintStar(canvas, glyphCenter, outerRadius: 6.5, innerRadius: 3.0);
    }
  }

  static Path _dropPath(
    Offset tip, {
    required double width,
    required double height,
  }) {
    return Path()
      ..moveTo(tip.dx, tip.dy)
      ..cubicTo(
        tip.dx - width,
        tip.dy - height * 0.42,
        tip.dx - width,
        tip.dy - height * 0.96,
        tip.dx,
        tip.dy - height,
      )
      ..cubicTo(
        tip.dx + width,
        tip.dy - height * 0.96,
        tip.dx + width,
        tip.dy - height * 0.42,
        tip.dx,
        tip.dy,
      )
      ..close();
  }

  static void _paintFootprint(
    Canvas canvas,
    Offset center, {
    required double angleRad,
    required Paint paint,
  }) {
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(angleRad);
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(0, 1.5), width: 4.4, height: 6.2),
      paint,
    );
    canvas.drawCircle(const Offset(-1.5, -3.2), 1.0, paint);
    canvas.drawCircle(const Offset(0.2, -3.8), 1.05, paint);
    canvas.drawCircle(const Offset(1.8, -3.0), 0.9, paint);
    canvas.restore();
  }

  static void _paintSparkle(
    Canvas canvas,
    Offset center, {
    required double radius,
  }) {
    final double inner = radius * 0.34;
    final Path path = Path()
      ..moveTo(center.dx, center.dy - radius)
      ..quadraticBezierTo(
        center.dx + inner,
        center.dy - inner,
        center.dx + radius,
        center.dy,
      )
      ..quadraticBezierTo(
        center.dx + inner,
        center.dy + inner,
        center.dx,
        center.dy + radius,
      )
      ..quadraticBezierTo(
        center.dx - inner,
        center.dy + inner,
        center.dx - radius,
        center.dy,
      )
      ..quadraticBezierTo(
        center.dx - inner,
        center.dy - inner,
        center.dx,
        center.dy - radius,
      )
      ..close();
    canvas.drawPath(path, Paint()..color = AppColors.onAccent);
  }

  static void _paintUpChevron(
    Canvas canvas,
    Offset center, {
    required double halfWidth,
    required double height,
  }) {
    final Paint stroke = Paint()
      ..color = AppColors.onAccent
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final Path topChevron = Path()
      ..moveTo(center.dx - halfWidth, center.dy + 0.5)
      ..lineTo(center.dx, center.dy - height * 0.85)
      ..lineTo(center.dx + halfWidth, center.dy + 0.5);
    final Path bottomChevron = Path()
      ..moveTo(center.dx - halfWidth * 0.78, center.dy + height * 0.78)
      ..lineTo(center.dx, center.dy + 0.2)
      ..lineTo(center.dx + halfWidth * 0.78, center.dy + height * 0.78);
    canvas.drawPath(topChevron, stroke);
    canvas.drawPath(bottomChevron, stroke);
  }

  static void _paintStar(
    Canvas canvas,
    Offset center, {
    required double outerRadius,
    required double innerRadius,
  }) {
    final Path path = Path();
    const int points = 5;
    for (int i = 0; i < points * 2; i++) {
      final double r = i.isEven ? outerRadius : innerRadius;
      final double angle = -math.pi / 2 + i * math.pi / points;
      final Offset p = Offset(
        center.dx + math.cos(angle) * r,
        center.dy + math.sin(angle) * r,
      );
      if (i == 0) {
        path.moveTo(p.dx, p.dy);
      } else {
        path.lineTo(p.dx, p.dy);
      }
    }
    path.close();
    canvas.drawPath(path, Paint()..color = AppColors.onAccent);
  }

  static Future<NOverlayImage> pinImage() => _image(
    'fogwalk_pin',
    pinSize,
    (Canvas c) => paintPin(c, const Offset(13, 29)),
  );

  static Future<NOverlayImage> locationImage({required bool heading}) => _image(
    'fogwalk_location_$heading',
    locationSize,
    (Canvas c) =>
        paintLocation(c, locationSize.center(Offset.zero), heading: heading),
  );

  static Future<NOverlayImage> discoveryImage() => _image(
    'fogwalk_discovery',
    discoverySize,
    (Canvas c) => paintDiscovery(c, discoverySize.center(Offset.zero)),
  );

  static Future<NOverlayImage> recommendationImage(RecommendationTier tier) =>
      _image(
        'fogwalk_recommend_${tier.name}',
        recommendationSize,
        (Canvas c) => paintRecommendation(c, const Offset(15, 33), tier),
      );

  @visibleForTesting
  static Future<Uint8List> renderPngBytes(
    Size size,
    void Function(Canvas canvas) paint,
  ) async {
    const double scale = 4; // 가장 촘촘한 화면(xxxhdpi)에서도 흐려지지 않는 배율
    final ui.PictureRecorder recorder = ui.PictureRecorder();
    paint(Canvas(recorder)..scale(scale));
    final ui.Picture picture = recorder.endRecording();
    final ui.Image image = await picture.toImage(
      (size.width * scale).round(),
      (size.height * scale).round(),
    );
    picture.dispose();
    final ByteData? png = await image.toByteData(
      format: ui.ImageByteFormat.png,
    );
    image.dispose();
    return png!.buffer.asUint8List();
  }

  static Future<NOverlayImage> _image(
    String cacheKey,
    Size size,
    void Function(Canvas canvas) paint,
  ) async {
    final Uint8List bytes = await renderPngBytes(size, paint);
    return NOverlayImage.fromByteArray(bytes, cacheKey: cacheKey);
  }
}

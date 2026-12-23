import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter_naver_map/flutter_naver_map.dart';

import '../theme/app_tokens.dart';

/// 지도 위 핀과 내 위치 점. 네이버 지도 마커와 지도 없는 그림이 같은 모양을 쓴다.
abstract final class MapSymbols {
  static const Size pinSize = Size(26, 32);

  /// 핀 끝이 닿는 자리(이미지 안 비율).
  static const NPoint pinAnchor = NPoint(0.5, 29 / 32);
  static const Size locationSize = Size.square(92);

  static void paintPin(Canvas canvas, Offset tip) {
    final Path drop = Path()
      ..moveTo(tip.dx, tip.dy)
      ..cubicTo(
        tip.dx - 11,
        tip.dy - 11,
        tip.dx - 11,
        tip.dy - 25,
        tip.dx,
        tip.dy - 26,
      )
      ..cubicTo(
        tip.dx + 11,
        tip.dy - 25,
        tip.dx + 11,
        tip.dy - 11,
        tip.dx,
        tip.dy,
      )
      ..close();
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

  static Future<NOverlayImage> _image(
    String cacheKey,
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
    return NOverlayImage.fromByteArray(
      png!.buffer.asUint8List(),
      cacheKey: cacheKey,
    );
  }
}

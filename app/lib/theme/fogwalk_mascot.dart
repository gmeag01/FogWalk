import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'app_tokens.dart';

/// `FogWalk.html` (03 첫 실행) 시안의 헥사곤 클러스터 + 여우 탐험가 마스코트 일러스트.
class FogWalkHeroMascot extends StatelessWidget {
  const FogWalkHeroMascot({super.key, this.size = 210});

  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _FogWalkHexFoxPainter()),
    );
  }
}

class _FogWalkHexFoxPainter extends CustomPainter {
  // 여우 색은 테마를 따르지 않는다
  static const Color _line = Color(0xFF0C1C29);
  static const Color _white = Color(0xFFF6FAF8);

  @override
  void paint(Canvas canvas, Size size) {
    final double cx = size.width / 2;
    final double cy = size.height / 2;
    final double hexR = size.width * 0.175;
    final double dx = hexR * math.sqrt(3);
    final double dy = hexR * 1.5;

    final List<({Offset center, Color fill, Color stroke})> hexes = [
      (
        center: Offset(cx - dx, cy),
        fill: AppColors.raised,
        stroke: AppColors.edge,
      ),
      (
        center: Offset(cx + dx, cy),
        fill: AppColors.raised,
        stroke: AppColors.edge,
      ),
      (
        center: Offset(cx - dx / 2, cy - dy),
        fill: AppColors.raised,
        stroke: AppColors.edge,
      ),
      (
        center: Offset(cx + dx / 2, cy - dy),
        fill: AppColors.raised,
        stroke: AppColors.edge,
      ),
      (
        center: Offset(cx - dx / 2, cy + dy),
        fill: AppColors.raised,
        stroke: AppColors.edge,
      ),
      (
        center: Offset(cx + dx / 2, cy + dy),
        fill: AppColors.raised,
        stroke: AppColors.edge,
      ),
      (center: Offset(cx, cy), fill: AppColors.lime, stroke: AppColors.lime),
    ];

    for (final h in hexes) {
      final Path path = _buildHexPath(h.center, hexR * 0.96);
      canvas.drawPath(
        path,
        Paint()
          ..color = h.fill
          ..style = PaintingStyle.fill,
      );
      canvas.drawPath(
        path,
        Paint()
          ..color = h.stroke
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..strokeJoin = StrokeJoin.round,
      );
    }

    // 중앙 여우 탐험가 마스코트 (`FogWalk.html` SVG 비율 반영)
    canvas.save();
    canvas.translate(cx, cy + size.height * 0.035);
    final double s = size.width / 155.0;
    canvas.scale(s, s);

    // 꼬리
    final Path tail = Path()
      ..moveTo(-12, 12)
      ..quadraticBezierTo(-34, 12, -29, -12)
      ..quadraticBezierTo(-21, -5, -16, -6)
      ..lineTo(-6, 6)
      ..close();
    canvas.drawPath(tail, Paint()..color = const Color(0xFFF07B3D));

    final Path tailTip = Path()
      ..moveTo(-29, -12)
      ..lineTo(-20, -5)
      ..lineTo(-26, 0)
      ..close();
    canvas.drawPath(tailTip, Paint()..color = _white);

    // 다리
    final Paint darkPaint = Paint()..color = _line;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-11, 4, 9, 14),
        const Radius.circular(4),
      ),
      darkPaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(3, 4, 9, 14),
        const Radius.circular(4),
      ),
      darkPaint,
    );

    // 몸통
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-12, -8, 24, 20),
        const Radius.circular(8),
      ),
      Paint()..color = const Color(0xFFEE7037),
    );

    // 스카프
    final Path scarf = Path()
      ..moveTo(-14, -6)
      ..lineTo(13, -6)
      ..lineTo(10, 2)
      ..lineTo(3, 1)
      ..lineTo(9, 11)
      ..lineTo(1, 10)
      ..lineTo(-4, 1)
      ..lineTo(-12, 1)
      ..close();
    canvas.drawPath(scarf, Paint()..color = AppColors.lime);

    // 머리 & 귀
    final Path head = Path()
      ..moveTo(-19, -17)
      ..lineTo(-18, -40)
      ..lineTo(-6, -32)
      ..quadraticBezierTo(0, -34, 6, -32)
      ..lineTo(18, -40)
      ..lineTo(19, -17)
      ..quadraticBezierTo(17, -4, 0, -3)
      ..quadraticBezierTo(-17, -4, -19, -17)
      ..close();
    canvas.drawPath(head, Paint()..color = const Color(0xFFFF9851));
    canvas.drawPath(
      head,
      Paint()
        ..color = _line
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeJoin = StrokeJoin.round,
    );

    // 볼 하이라이트
    final Path cheeks = Path()
      ..moveTo(-16, -16)
      ..quadraticBezierTo(-10, -19, 0, -11)
      ..quadraticBezierTo(10, -19, 16, -16)
      ..quadraticBezierTo(13, -5, 0, -5)
      ..quadraticBezierTo(-13, -5, -16, -16)
      ..close();
    canvas.drawPath(cheeks, Paint()..color = const Color(0xFFFFF3DA));

    // 눈 & 코
    canvas.drawCircle(const Offset(-8, -20), 2.1, darkPaint);
    canvas.drawCircle(const Offset(8, -20), 2.1, darkPaint);
    canvas.drawCircle(const Offset(0, -12), 2.6, darkPaint);

    canvas.restore();
  }

  Path _buildHexPath(Offset center, double radius) {
    final Path path = Path();
    for (int i = 0; i < 6; i++) {
      final double angle = (math.pi / 3) * i - math.pi / 2;
      final double x = center.dx + radius * math.cos(angle);
      final double y = center.dy + radius * math.sin(angle);
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    path.close();
    return path;
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

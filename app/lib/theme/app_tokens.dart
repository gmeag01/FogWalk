import 'package:material_ui/material_ui.dart';

/// FogWalk / UI 01 공통 색상 토큰 (`FogWalk.html` 시안 기준).
///
/// 깊은 미드나잇 네이비(`ink #0C1C29`) 배경과 패널(`#152E40`),
/// 고대비 라임(`#C2FF75`) 포인트를 중심으로 구성한다.
abstract final class AppColors {
  // UI 01 공식 10색
  static const Color ink = Color(0xFF0C1C29);
  static const Color panel = Color(0xFF152E40);
  static const Color raised = Color(0xFF204055);
  static const Color edge = Color(0xFF38586A);
  static const Color muted = Color(0xFFB2C9D3);
  static const Color paper = Color(0xFFF6FAF8);
  static const Color lime = Color(0xFFC2FF75);
  static const Color aqua = Color(0xFF68DED4);
  static const Color amber = Color(0xFFFFCB78);
  static const Color red = Color(0xFFFF958A);

  // 시맨틱 별칭 (기존 코드 호환)
  static const Color background = ink;
  static const Color surface = panel;
  static const Color surfaceElevated = raised;
  static const Color surfaceMuted = edge;

  static const Color primary = lime;
  static const Color onPrimary = ink;
  static const Color secondary = amber;
  static const Color onSecondary = ink;

  static const Color textPrimary = paper;
  static const Color textSecondary = muted;
  static const Color textMuted = Color(0xFF83A1B0);

  static const Color border = edge;
  static const Color divider = Color(0xFF254255);

  static const Color success = lime;
  static const Color warning = amber;
  static const Color danger = red;
  static const Color info = aqua;

  // 안개 / 이동 상태 전용 색상
  static const Color fogDark = Color(0xFF112839);
  static const Color fogHexFill = Color(0xFF193548);
  static const Color fogHexStroke = Color(0xFF315062);
  static const Color fogPassed = Color(0xFF38586A);
  static const Color pendingBorder = amber;

  static const Color modeWalking = lime;
  static const Color modeVehicle = aqua;
  static const Color modeStill = muted;
  static const Color modeUnknown = amber;

  // 정복률 배지 단계 색상 (25 / 50 / 75 / 90 / 100%)
  static const Color tierNone = Color(0xFF7B98A8);
  static const Color tier25 = aqua;
  static const Color tier50 = lime;
  static const Color tier75 = Color(0xFF9DE8FF);
  static const Color tier90 = amber;
  static const Color tier100 = Color(0xFFFFCB78);
}

/// 공통 간격(Spacing) 토큰 (`UI 01`: 기본 간격 4 / 바깥 여백 20).
abstract final class AppSpacing {
  static const double xxs = 4.0;
  static const double xs = 8.0;
  static const double sm = 12.0;
  static const double md = 16.0;
  static const double lg = 20.0;
  static const double xl = 24.0;
  static const double xxl = 32.0;

  /// 화면 바깥 기본 좌우 여백 (20px).
  static const double page = 20.0;
}

/// 공통 모서리 반경(Radius) 토큰 (`FogWalk.html` 시안 기준).
abstract final class AppRadius {
  static const double sm = 10.0;
  static const double md = 16.0; // 입력 필드 (rx 16)
  static const double button = 17.0; // 주요/보조 버튼 (rx 17)
  static const double card = 18.0; // 목록 카드·메모 박스 (rx 18)
  static const double lg = 20.0; // 사진 프리뷰·공유 카드 (rx 20)
  static const double banner = 23.0; // 상단 정복률 배너 (rx 23)
  static const double xl = 25.0; // 하단 시트·도크 (rx 25)
  static const double pill = 999.0;
}

/// 공통 크기·레이아웃 토큰 (`UI 01`: 터치 영역 48+, 버튼 높이 56).
abstract final class AppLayout {
  static const double maxPhoneContentWidth = 480.0;
  static const double minTouchTarget = 48.0;
  static const double buttonHeight = 56.0;
}

/// 설계 5-5 지역별 정복률 7단계 안개 불투명도 상수 (0.93 -> 0.15).
abstract final class AppFogTokens {
  static const double opacityZero = 0.93;
  static const double opacityAboveZero = 0.80;
  static const double opacityFrom1Percent = 0.68;
  static const double opacityFrom5Percent = 0.55;
  static const double opacityFrom20Percent = 0.42;
  static const double opacityFrom50Percent = 0.28;
  static const double opacityFrom90Percent = 0.15;

  /// 정복률(%)을 7단계 안개 불투명도로 변환한다.
  static double opacityForRatePercent(double ratePercent) {
    if (ratePercent <= 0.0) {
      return opacityZero;
    }
    if (ratePercent < 1.0) {
      return opacityAboveZero;
    }
    if (ratePercent < 5.0) {
      return opacityFrom1Percent;
    }
    if (ratePercent < 20.0) {
      return opacityFrom5Percent;
    }
    if (ratePercent < 50.0) {
      return opacityFrom20Percent;
    }
    if (ratePercent < 90.0) {
      return opacityFrom50Percent;
    }
    return opacityFrom90Percent;
  }
}

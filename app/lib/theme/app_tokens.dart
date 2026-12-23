import 'package:material_ui/material_ui.dart';

/// 앱 공통 색상 토큰. 값과 쓰임은 `docs/specs/design/DESIGN.md` 2장의 라이트 테마를 따른다.
///
/// 이름은 예전 다크 시안 때 것을 그대로 쓴다(`ink`는 화면 바탕, `paper`는 글자).
abstract final class AppColors {
  static const Color ink = Color(0xFFF5F7F8); // bg
  static const Color panel = Color(0xFFFFFFFF); // surface, float
  static const Color raised = Color(0xFFEBEEF1);
  static const Color edge = Color(0xFFDCE1E6);
  static const Color fieldEdge = Color(0xFF8C96A0);
  static const Color muted = Color(0xFF5F6B76); // text-muted
  static const Color disabled = Color(0xFF9AA3AC); // text-disabled
  static const Color paper = Color(0xFF17202A); // text
  static const Color lime = Color(0xFF0A7A4A); // accent
  static const Color limePressed = Color(0xFF085F3A);
  static const Color aqua = Color(0xFF1E7FC8); // info
  static const Color amber = Color(0xFF9A5B00); // warning
  static const Color red = Color(0xFFD93A3A); // danger
  static const Color redPressed = Color(0xFFB92F2F);

  /// `lime`, `amber`, `red` 배경 위의 글자와 아이콘.
  static const Color onAccent = Color(0xFFFFFFFF);
  static const Color scrim = Color(0x660B1015);

  // 시맨틱 별칭 (기존 코드 호환)
  static const Color background = ink;
  static const Color surface = panel;
  static const Color surfaceElevated = raised;
  static const Color surfaceMuted = edge;

  static const Color primary = lime;
  static const Color onPrimary = onAccent;
  static const Color secondary = amber;
  static const Color onSecondary = onAccent;

  static const Color textPrimary = paper;
  static const Color textSecondary = muted;
  static const Color textMuted = muted;

  static const Color border = edge;
  static const Color divider = edge;

  static const Color success = lime;
  static const Color warning = amber;
  static const Color danger = red;
  static const Color info = aqua;

  // 안개 / 이동 상태 전용 색상
  static const Color fog = Color(0xFFE8EBEE);

  /// 네이버 지도 위에 덮는 안개. 지도가 거의 흰색이라 [fog]로는 열린 곳과 구분되지 않는다.
  static const Color mapFog = Color(0xFFB4C0CB);
  static const Color fogHexFill = Color(0xFFE3E7EB);
  static const Color fogHexStroke = Color(0xFFD2D8DE);
  static const Color pendingBorder = amber;

  static const Color modeWalking = lime;
  static const Color modeVehicle = aqua;
  static const Color modeStill = muted;
  static const Color modeUnknown = amber;
}

/// 지도 위 요소의 그림자(DESIGN.md 5장).
abstract final class AppShadows {
  static const List<BoxShadow> floating = <BoxShadow>[
    BoxShadow(color: Color(0x1A101828), offset: Offset(0, 4), blurRadius: 16),
  ];
  static const List<BoxShadow> sheet = <BoxShadow>[
    BoxShadow(color: Color(0x1A101828), offset: Offset(0, -6), blurRadius: 24),
  ];
}

/// 숫자 글꼴(DESIGN.md 3장). 한글은 글꼴에 없어 시스템 글꼴로 나온다.
TextStyle numberStyle(double size, {Color color = AppColors.paper}) =>
    TextStyle(
      fontFamily: 'BarlowCondensed',
      fontSize: size,
      height: 1,
      fontWeight: FontWeight.w700,
      color: color,
      fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
    );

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

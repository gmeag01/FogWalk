/// 실제 탐험 데이터(`REAL`)와 데모 모드 데이터(`DEMO`)를 분리하기 위한 소스 구분.
///
/// 설계 5-3 & 5-9: 데모 데이터는 `source=DEMO`로 저장하여 실제 데이터와 섞이지 않게 한다.
enum DataSourceMode {
  real('REAL'),
  demo('DEMO');

  const DataSourceMode(this.dbValue);

  final String dbValue;

  static DataSourceMode fromDbValue(String value) {
    return switch (value) {
      'DEMO' => DataSourceMode.demo,
      _ => DataSourceMode.real,
    };
  }
}

/// 보물 핀 위치 선택 방식 (설계 5-7).
enum PinPickMethod {
  longPress('LONG_PRESS', '지도 길게 누르기'),
  symbol('SYMBOL', '장소 아이콘'),
  myLocation('MY_LOCATION', '지금 내 위치');

  const PinPickMethod(this.dbValue, this.label);

  final String dbValue;
  final String label;

  static PinPickMethod fromDbValue(String value) {
    return switch (value) {
      'SYMBOL' => PinPickMethod.symbol,
      'MY_LOCATION' => PinPickMethod.myLocation,
      _ => PinPickMethod.longPress,
    };
  }
}

/// 화면 범위(bbox) 조회용 불변 사각형 경계 (설계 5-3, 5-5).
final class GeoBbox {
  const GeoBbox({
    required this.minLat,
    required this.maxLat,
    required this.minLng,
    required this.maxLng,
  });

  final double minLat;
  final double maxLat;
  final double minLng;
  final double maxLng;

  /// 설계 5-5: 화면의 1.5배 범위 bbox를 계산한다.
  GeoBbox expandedBy(double factor) {
    final double latSpan = maxLat - minLat;
    final double lngSpan = maxLng - minLng;
    final double latPad = latSpan * (factor - 1.0) / 2.0;
    final double lngPad = lngSpan * (factor - 1.0) / 2.0;
    return GeoBbox(
      minLat: minLat - latPad,
      maxLat: maxLat + latPad,
      minLng: minLng - lngPad,
      maxLng: maxLng + lngPad,
    );
  }
}

/// 수동 백업/복원 결과 요약 (설계 5-8).
final class RestoreMergeResult {
  const RestoreMergeResult({
    required this.mergedVisitedCells,
    required this.mergedPassedCells,
    required this.mergedPins,
    required this.mergedSessions,
  });

  final int mergedVisitedCells;
  final int mergedPassedCells;
  final int mergedPins;
  final int mergedSessions;
}

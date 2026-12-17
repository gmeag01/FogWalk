import 'dart:math' as math;

const double _earthRadiusM = 6371008.8;

double _toRad(double deg) => deg * math.pi / 180.0;

/// 두 위경도 좌표 사이의 거리(미터)를 하버사인 공식으로 계산한다.
double distanceM(double lat1, double lng1, double lat2, double lng2) {
  final dLat = _toRad(lat2 - lat1);
  final dLng = _toRad(lng2 - lng1);
  final rLat1 = _toRad(lat1);
  final rLat2 = _toRad(lat2);

  final sinHalfLat = math.sin(dLat / 2);
  final sinHalfLng = math.sin(dLng / 2);
  final a =
      sinHalfLat * sinHalfLat +
      math.cos(rLat1) * math.cos(rLat2) * sinHalfLng * sinHalfLng;
  final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
  return _earthRadiusM * c;
}

/// 출발점을 제외하고 도착점을 포함해 [stepM] 간격으로 선형 보간한 좌표 목록을 만든다.
List<({double lat, double lng})> interpolate(
  double lat1,
  double lng1,
  double lat2,
  double lng2,
  double stepM,
) {
  final dist = distanceM(lat1, lng1, lat2, lng2);
  if (dist <= 0 || stepM <= 0) {
    return [(lat: lat2, lng: lng2)];
  }
  final steps = math.max(1, (dist / stepM).round());
  return [
    for (var i = 1; i <= steps; i++)
      (
        lat: lat1 + (lat2 - lat1) * (i / steps),
        lng: lng1 + (lng2 - lng1) * (i / steps),
      ),
  ];
}

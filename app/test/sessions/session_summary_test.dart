import 'package:app/sessions/session_recorder.dart';
import 'package:app/sessions/session_summary.dart';
import 'package:app/unlock/geo.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  double dist(LatLng a, LatLng b) => distanceM(a.lat, a.lng, b.lat, b.lng);
  // 위도 0.001도는 약 111m
  LatLng north(double m) => (lat: 37.5 + m / 111195, lng: 127.0);

  test('점이 두 개뿐인 긴 경로도 양 끝에서 200m를 잘라 낸다', () {
    final List<LatLng> route = <LatLng>[north(0), north(1000)];
    final SharedShape shape = trimForSharing(route, <LatLng>[
      north(50),
      north(500),
      north(950),
    ]);

    expect(dist(shape.route.first, route.first), inInclusiveRange(200, 206));
    expect(dist(shape.route.last, route.last), inInclusiveRange(200, 206));
    expect(shape.newCells, <LatLng>[north(500)]);
  });

  test('집 앞으로 되돌아와 끝난 경로는 걸은 거리가 아니라 직선거리로 자른다', () {
    // 집에서 700m 나갔다가 집에서 150m 떨어진 곳에서 끝난다
    final List<LatLng> route = <LatLng>[north(0), north(700), north(150)];
    final SharedShape shape = trimForSharing(route, const <LatLng>[]);

    for (final LatLng end in <LatLng>[shape.route.first, shape.route.last]) {
      expect(dist(end, route.first), greaterThanOrEqualTo(200));
      expect(dist(end, route.last), greaterThanOrEqualTo(200));
    }
  });

  test('짧은 경로는 선을 모두 빼고 새 칸만 남긴다', () {
    final SharedShape shape = trimForSharing(
      <LatLng>[north(0), north(300)],
      <LatLng>[north(100)],
    );

    expect(shape.route, isEmpty);
    expect(shape.newCells, <LatLng>[north(100)]);
    expect(trimForSharing(const <LatLng>[], const <LatLng>[]).route, isEmpty);
  });

  test('지표 표기', () {
    expect(formatWalkTime(18 * 60), '18분');
    expect(formatWalkTime(3900), '1시간 5분');
    expect(formatCount(1682), '1,682');
    expect(formatCount(999), '999');
    expect(formatCount(1234567), '1,234,567');
  });
}

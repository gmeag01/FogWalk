import 'package:app/sessions/session_recorder.dart';
import 'package:app/sessions/session_summary.dart';
import 'package:app/sessions/widgets/session_sketch.dart';
import 'package:app/unlock/geo.dart';
import 'package:flutter/painting.dart';
// ignore: implementation_imports
import 'package:flutter_naver_map/src/util/math.dart';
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

  test('경로가 여백 안에 들어오고 축척이 네이버 지도와 같다', () {
    final List<LatLng> route = <LatLng>[north(0), north(1000)];
    final RouteViewport v = RouteViewport.fit(
      route: route,
      newCells: const <LatLng>[],
      size: const Size(360, 640),
      padding: const EdgeInsets.fromLTRB(28, 72, 28, 144),
    )!;

    final Offset start = v.project(route.first.lat, route.first.lng);
    final Offset end = v.project(route.last.lat, route.last.lng);
    expect(start.dx, closeTo(180, 0.01));
    expect(end.dy, closeTo(72, 0.01)); // 북쪽 끝이 위 여백에 닿는다
    expect(start.dy, closeTo(640 - 144, 0.01));
    // 지도 카메라가 볼 좌표는 화면 한가운데에 온다
    final Offset center = v.project(v.center.lat, v.center.lng);
    expect(center.dx, closeTo(180, 0.01));
    expect(center.dy, closeTo(320, 0.01));
    expect(
      dist(route.first, route.last) / (start.dy - end.dy),
      closeTo(MathUtil.calcMeterPerDp(37.5045, v.zoom), 0.01),
    );
  });

  test('지표 표기', () {
    expect(formatClock(1458), '24:18');
    expect(formatClock(5058), '1:24:18');
    expect(formatClock(5), '0:05');
    int at(int h, int m) => DateTime(2026, 12, 17, h, m).millisecondsSinceEpoch;
    expect(formatTime(at(0, 5)), '오전 12:05');
    expect(formatTime(at(12, 0)), '오후 12:00');
    expect(formatTime(at(15, 12)), '오후 3:12');
    expect(formatWeekday(DateTime(2026, 12, 17)), '목');
    expect(formatWalkTime(18 * 60), '18분');
    expect(formatWalkTime(3900), '1시간 5분');
    expect(formatCount(1682), '1,682');
    expect(formatCount(999), '999');
    expect(formatCount(1234567), '1,234,567');
  });
}

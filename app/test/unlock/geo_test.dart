import 'package:app/unlock/geo.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('서울시청-광화문 거리는 약 1048m', () {
    expect(distanceM(37.5665, 126.9780, 37.5759, 126.9769), closeTo(1048, 5));
  });

  test('100m를 20m 간격으로 보간하면 도착점 포함 5개', () {
    final p = interpolate(37.5, 127.0, 37.5 + 100 / 110540, 127.0, 20);
    expect(p.length, 5);
    expect(distanceM(37.5, 127.0, p.last.lat, p.last.lng), closeTo(100, 1.0));
  });
}

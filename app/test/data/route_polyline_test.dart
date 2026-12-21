import 'package:app/data/repositories/session_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Google Encoded Polyline 문서의 예시 값
  const String example = '_p~iF~ps|U_ulLnnqC_mqNvxq`@';
  const List<({double lat, double lng})> points = [
    (lat: 38.5, lng: -120.2),
    (lat: 40.7, lng: -120.95),
    (lat: 43.252, lng: -126.453),
  ];

  test('명세 예시 경로를 인코딩·디코딩한다', () {
    expect(SessionRepository.encodeRoutePoints(points), example);
    expect(SessionRepository.decodeRoutePoints(example), points);
  });

  test('빈 값과 깨진 문자열은 오류 없이 처리한다', () {
    expect(SessionRepository.decodeRoutePoints(null), isEmpty);
    expect(SessionRepository.decodeRoutePoints(''), isEmpty);
    expect(SessionRepository.decodeRoutePoints('_p~iF'), isEmpty);
    expect(
      SessionRepository.decodeRoutePoints('[{"lat":37.5,"lng":127.0}]'),
      isEmpty,
    );
  });
}

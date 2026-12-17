import 'package:app/data/models/polyline.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Google Encoded Polyline 문서의 예시 값.
  const String encoded = '_p~iF~ps|U_ulLnnqC_mqNvxq`@';
  const points = [
    (lat: 38.5, lng: -120.2),
    (lat: 40.7, lng: -120.95),
    (lat: 43.252, lng: -126.453),
  ];

  test('표준 예시와 같게 인코딩·디코딩한다', () {
    expect(encodePolyline(points), encoded);
    expect(decodePolyline(encoded), points);
  });

  test('잘린 문자열은 FormatException', () {
    expect(() => decodePolyline('_p~iF~ps|'), throwsFormatException);
  });
}

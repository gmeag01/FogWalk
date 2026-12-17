import 'package:app/unlock/model.dart';
import 'package:app/unlock/trace_io.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('세 종류 이벤트가 왕복 변환된다', () {
    final ev = [
      LocationSample(tMs: 1000, lat: 37.5446, lng: 127.0557, accuracyM: 8),
      StepSample(tMs: 1200, count: 2),
      ActivitySample(tMs: 1500, kind: ActivityKind.inVehicle),
    ];
    final text = ev.map(encodeTraceLine).join('\n');
    expect(decodeTrace(text), ev);
  });

  test('로드맵 형식 문자열을 읽는다', () {
    final e = decodeTraceLine(
      '{"type":"loc","t":5,"lat":1.0,"lng":2.0,"acc":8.0,"mock":true}',
    );
    expect(
      e,
      LocationSample(tMs: 5, lat: 1, lng: 2, accuracyM: 8, isMock: true),
    );
  });

  test('모르는 type은 FormatException', () {
    expect(() => decodeTraceLine('{"type":"x","t":1}'), throwsFormatException);
  });
}

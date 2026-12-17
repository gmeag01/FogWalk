import 'package:app/unlock/fix_filter.dart';
import 'package:app/unlock/model.dart';
import 'package:app/unlock/rules.dart';
import 'package:flutter_test/flutter_test.dart';

LocationSample at(int t, double eastM, {double acc = 8, bool mock = false}) =>
    LocationSample(
      tMs: t,
      lat: 37.5,
      lng: 127.0 + eastM / 88290,
      accuracyM: acc,
      isMock: mock,
    );

FixFilter warmed() {
  final f = FixFilter(const UnlockRules());
  f.accept(at(0, 0));
  f.accept(at(5000, 7));
  f.accept(at(10000, 14));
  f.accept(at(15000, 21));
  return f;
}

void main() {
  test('처음 2개는 버린다', () {
    final f = FixFilter(const UnlockRules());
    expect(f.accept(at(0, 0)), isNull);
    expect(f.accept(at(5000, 7)), isNull);
    expect(f.accept(at(10000, 14)), isNotNull);
  });

  test('mock과 정확도 30m 초과는 버린다', () {
    final f = warmed();
    expect(f.accept(at(20000, 20, mock: true)), isNull);
    expect(f.accept(at(25000, 25, acc: 31)), isNull);
    expect(f.accept(at(30000, 30, acc: 30)), isNotNull);
  });

  test('5초에 1km 튄 위치는 버린다', () {
    final f = warmed();
    expect(f.accept(at(20000, 1000)), isNull);
  });

  test('튄 자리에 3번 연속 찍히면 세 번째부터 받아들인다', () {
    final f = warmed();
    expect(f.accept(at(20000, 3000)), isNull);
    expect(f.accept(at(25000, 3010)), isNull);
    expect(f.accept(at(30000, 3020)), isNotNull);
  });

  test('직전과 시각이 같거나 이른 위치는 버린다', () {
    final f = warmed();
    expect(f.accept(at(15000, 1000)), isNull);
    expect(f.accept(at(14000, 1000)), isNull);
    expect(f.accept(at(20000, 28)), isNotNull);
  });
}

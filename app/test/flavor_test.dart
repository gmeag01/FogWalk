import 'package:app/flavor.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('기본 FLAVOR 미지정 시 isDemoBuild는 false이다', () {
    expect(isDemoBuild, isFalse);
  });
}

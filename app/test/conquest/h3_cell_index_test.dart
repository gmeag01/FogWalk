import 'dart:math' as math;

import 'package:app/conquest/h3_cell_index.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:h3_flutter/h3_flutter.dart';

class _StubH3 implements H3 {
  @override
  BigInt geoToCell(GeoCoord geoCoord, int res) {
    if (res == 10) return BigInt.parse('8a30e1d80007fff', radix: 16);
    if (res == 9) return BigInt.parse('8930e1d8003ffff', radix: 16);
    throw UnimplementedError();
  }

  @override
  BigInt cellToParent(BigInt h3Index, int resolution) {
    if (resolution == 9) return BigInt.parse('8930e1d8003ffff', radix: 16);
    return h3Index;
  }

  @override
  GeoCoord cellToGeo(BigInt h3Index) =>
      const GeoCoord(lat: 37.5665, lon: 126.9780);

  @override
  int getResolution(BigInt h3Index) => 10;

  @override
  double getHexagonEdgeLengthAvg(int res, H3MetricUnits unit) => 65.9;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('H3CellIndex가 H3 바인딩을 통해 res 10/9 칸 ID·중심·내접원을 계산한다', () {
    final h3 = H3CellIndex(_StubH3());
    final res10 = h3.cellAt(37.5665, 126.9780, 10);
    final res9 = h3.cellAt(37.5665, 126.9780, 9);

    expect(res10, BigInt.parse('8a30e1d80007fff', radix: 16).toInt());
    expect(h3.parent(res10, 9), res9);

    final center = h3.center(res10);
    expect(center.lat, closeTo(37.5665, 1e-6));
    expect(center.lng, closeTo(126.9780, 1e-6));

    expect(h3.inradiusM(res10), closeTo(65.9 * math.sqrt(3) / 2.0, 1e-6));
  });
}

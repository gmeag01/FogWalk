import 'dart:math' as math;

import 'package:h3_flutter/h3_flutter.dart';

import '../unlock/cell_index.dart';
import 'cell_hierarchy_resolver.dart';

/// `h3_flutter` 네이티브 바인딩 기반의 실제 H3 [CellHierarchyResolver] 및 [CellIndex] 구현.
final class H3CellIndex implements CellHierarchyResolver, CellIndex {
  H3CellIndex(this._h3);

  /// 플랫폼(Android/iOS/Desktop)의 H3 네이티브 라이브러리를 로드해 생성한다.
  static Future<H3CellIndex> create() async =>
      H3CellIndex(await const H3Factory().load());

  final H3 _h3;

  /// 안개 렌더러(`H3FogCellGeometry`)가 이미 로드된 H3 네이티브 인스턴스를 재사용할 수 있게 노출한다.
  H3 get h3 => _h3;

  @override
  int cellAt(double lat, double lng, int res) {
    return _h3.geoToCell(GeoCoord(lat: lat, lon: lng), res).toInt();
  }

  @override
  int parent(int cell, int res) {
    return _h3.cellToParent(BigInt.from(cell), res).toInt();
  }

  @override
  ({double lat, double lng}) center(int cell) {
    final coord = _h3.cellToGeo(BigInt.from(cell));
    return (lat: coord.lat, lng: coord.lon);
  }

  @override
  double inradiusM(int cell) {
    final res = _h3.getResolution(BigInt.from(cell));
    final edgeM = _h3.getHexagonEdgeLengthAvg(res, H3MetricUnits.m);
    return edgeM * math.sqrt(3) / 2.0;
  }
}

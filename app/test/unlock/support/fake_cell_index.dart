import 'dart:math' as math;

import 'package:app/unlock/cell_index.dart';

/// 테스트용 100m(res 10) / 300m(res 9) 정사각형 격자 구현.
class FakeCellIndex implements CellIndex {
  static const double _originLat = 37.5;
  static const double _originLng = 127.0;
  static const double _latPerM = 1.0 / 110540.0;
  static final double _lngPerM =
      1.0 / (111320.0 * math.cos(37.5 * math.pi / 180.0));
  static const int _coordOffset = 1 << 20;
  static const int _coordMask = (1 << 21) - 1;

  double _cellSizeM(int res) => switch (res) {
    10 => 100.0,
    9 => 300.0,
    _ => throw ArgumentError.value(res, 'res', '지원하지 않는 해상도'),
  };

  int _encode(int res, int gx, int gy) {
    return (res << 44) |
        (((gx + _coordOffset) & _coordMask) << 21) |
        ((gy + _coordOffset) & _coordMask);
  }

  ({int res, int gx, int gy}) _decode(int cell) {
    final res = cell >> 44;
    final gx = ((cell >> 21) & _coordMask) - _coordOffset;
    final gy = (cell & _coordMask) - _coordOffset;
    return (res: res, gx: gx, gy: gy);
  }

  @override
  int cellAt(double lat, double lng, int res) {
    final sizeM = _cellSizeM(res);
    final eastM = (lng - _originLng) / _lngPerM;
    final northM = (lat - _originLat) / _latPerM;
    final gx = (eastM / sizeM).floor();
    final gy = (northM / sizeM).floor();
    return _encode(res, gx, gy);
  }

  @override
  int parent(int cell, int res) {
    final decoded = _decode(cell);
    if (decoded.res == res) return cell;
    if (decoded.res == 10 && res == 9) {
      return _encode(9, (decoded.gx / 3).floor(), (decoded.gy / 3).floor());
    }
    throw ArgumentError('지원하지 않는 부모 해상도 변환: ${decoded.res} -> $res');
  }

  @override
  ({double lat, double lng}) center(int cell) {
    final decoded = _decode(cell);
    final sizeM = _cellSizeM(decoded.res);
    final eastM = (decoded.gx + 0.5) * sizeM;
    final northM = (decoded.gy + 0.5) * sizeM;
    return (
      lat: _originLat + northM * _latPerM,
      lng: _originLng + eastM * _lngPerM,
    );
  }

  @override
  double inradiusM(int cell) {
    final decoded = _decode(cell);
    return _cellSizeM(decoded.res) / 2.0;
  }
}

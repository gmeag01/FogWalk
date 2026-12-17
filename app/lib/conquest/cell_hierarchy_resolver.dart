import 'dart:math' as math;

/// H3 해상도 간 부모-자식 변환 및 좌표↔칸 매핑 추상 인터페이스.
///
/// S2 해금 엔진의 `CellIndex` 계약과 동일한 시그니처를 유지하여,
/// 추후 실제 H3 구현(`h3_flutter` 또는 Java h3-java 채널)을 그대로 주입할 수 있게 한다.
abstract interface class CellHierarchyResolver {
  int cellAt(double lat, double lng, int res);
  int parent(int cell, int res);
  ({double lat, double lng}) center(int cell);
}

/// 실제 H3 바인딩이 연결되기 전(로컬 검증·테스트·프리뷰)에 사용하는
/// 순수 Dart 계층형 격자 인덱스 (res 5 ~ res 10 지원).
///
/// 각 하위 해상도는 상위 해상도를 가로·세로 2배씩 세분화하므로
/// `parent(cell, targetRes)`가 결정적(deterministic)으로 동작한다.
final class GridCellHierarchyResolver implements CellHierarchyResolver {
  const GridCellHierarchyResolver({
    this.originLat = 37.5,
    this.originLng = 127.0,
    this.res10StepM = 100.0,
  });

  final double originLat;
  final double originLng;
  final double res10StepM;

  static const double _metersPerLatDeg = 110540.0;
  static const int _coordBias = 1 << 19; // 음수 좌표 인코딩용 오프셋 (20비트 범위)

  double get _metersPerLngDeg =>
      111320.0 * math.cos(originLat * math.pi / 180.0);

  int _scaleFactorForRes(int res) {
    final int diff = 10 - res;
    if (diff < 0 || diff > 10) {
      throw ArgumentError.value(res, 'res', '지원 해상도는 0~10입니다.');
    }
    return 1 << diff;
  }

  int _encode(int res, int gx, int gy) {
    final int ux = gx + _coordBias;
    final int uy = gy + _coordBias;
    if (ux < 0 || ux >= (1 << 20) || uy < 0 || uy >= (1 << 20)) {
      throw RangeError('격자 좌표 범위를 벗어났습니다: ($gx, $gy)');
    }
    return (res << 40) | (ux << 20) | uy;
  }

  ({int res, int gx, int gy}) _decode(int cell) {
    final int res = (cell >> 40) & 0xF;
    final int ux = (cell >> 20) & 0xFFFFF;
    final int uy = cell & 0xFFFFF;
    return (res: res, gx: ux - _coordBias, gy: uy - _coordBias);
  }

  @override
  int cellAt(double lat, double lng, int res) {
    final double stepM = res10StepM * _scaleFactorForRes(res);
    final double eastM = (lng - originLng) * _metersPerLngDeg;
    final double northM = (lat - originLat) * _metersPerLatDeg;
    final int gx = (eastM / stepM).floor();
    final int gy = (northM / stepM).floor();
    return _encode(res, gx, gy);
  }

  @override
  int parent(int cell, int res) {
    final decoded = _decode(cell);
    if (res > decoded.res) {
      throw ArgumentError('부모 해상도($res)는 현재 해상도(${decoded.res})보다 클 수 없습니다.');
    }
    if (res == decoded.res) {
      return cell;
    }
    final int shift = decoded.res - res;
    final int factor = 1 << shift;
    final int pgx = (decoded.gx / factor).floor();
    final int pgy = (decoded.gy / factor).floor();
    return _encode(res, pgx, pgy);
  }

  @override
  ({double lat, double lng}) center(int cell) {
    final decoded = _decode(cell);
    final double stepM = res10StepM * _scaleFactorForRes(decoded.res);
    final double eastM = (decoded.gx + 0.5) * stepM;
    final double northM = (decoded.gy + 0.5) * stepM;
    return (
      lat: originLat + northM / _metersPerLatDeg,
      lng: originLng + eastM / _metersPerLngDeg,
    );
  }
}

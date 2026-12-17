/// H3 등 공간 칸 인덱싱을 추상화하는 인터페이스.
abstract interface class CellIndex {
  /// 좌표가 속한 [res] 해상도의 칸 ID를 반환한다.
  int cellAt(double lat, double lng, int res);

  /// [cell]의 상위 [res] 해상도 부모 칸 ID를 반환한다.
  int parent(int cell, int res);

  /// [cell]의 중심 위경도를 반환한다.
  ({double lat, double lng}) center(int cell);

  /// [cell]의 내접원 반지름(미터)을 반환한다.
  double inradiusM(int cell);
}

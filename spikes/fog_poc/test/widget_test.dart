import 'package:flutter_test/flutter_test.dart';
import 'package:fog_poc/fog/fog_merger.dart';
import 'package:fog_poc/fog/hex_grid.dart';

void main() {
  test('기본 시연 칸 세트가 비어 있지 않고 병합된다', () {
    final cells = HexGrid.generateDefaultCells();
    final result = FogMerger.mergeCellRings(cells.map(HexGrid.cellRingCcw));
    expect(cells, isNotEmpty);
    expect(result.outerHoles.length, 1);
  });
}

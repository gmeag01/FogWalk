import 'package:app/conquest/cell_hierarchy_resolver.dart';
import 'package:app/conquest/conquest_asset_db.dart';
import 'package:app/conquest/conquest_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  DongConquestProgress dong(int unlocked, int total) => DongConquestProgress(
    dongCode: '',
    dongName: '',
    sigunguCode: '',
    sidoCode: '',
    unlockedReachableCells: unlocked,
    totalReachableCells: total,
  );

  test('다음 단계와 거기까지 남은 칸 수', () {
    expect(dong(0, 10).nextMilestone, (percent: 25, remainingCells: 3));
    expect(dong(29, 79).nextMilestone, (percent: 50, remainingCells: 11));
    // 단계에 딱 닿으면 그다음 단계를 보여 준다
    expect(dong(5, 10).nextMilestone, (percent: 75, remainingCells: 3));
    expect(dong(99, 100).nextMilestone, (percent: 100, remainingCells: 1));
    expect(dong(10, 10).nextMilestone, isNull);
    expect(dong(0, 0).nextMilestone, isNull);
  });

  test('구 이름에는 시를 붙이고 시·군은 그대로 쓴다', () {
    final ConquestAssetDb db = ConquestAssetDb.openFromFile(
      filePath: 'assets/conquest/conquest.db',
      cellResolver: const GridCellHierarchyResolver(),
    );
    addTearDown(db.close);
    String label(String sigungu) =>
        db.regionLabel(sigunguCode: sigungu, sidoCode: sigungu.substring(0, 2));
    expect(label('11110'), '서울 종로구');
    expect(label('51110'), '춘천시');
  });
}

import 'package:app/conquest/cell_hierarchy_resolver.dart';
import 'package:app/conquest/conquest_asset_db.dart';
import 'package:app/fog/fog_discovery_outlines.dart';
import 'package:app/fog/fog_spot_overlays.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late ConquestAssetDb assetDb;

  setUp(() {
    assetDb = ConquestAssetDb.createSampleInMemory(
      cellResolver: GridCellHierarchyResolver(),
    );
  });

  tearDown(() {
    assetDb.close();
  });

  const FogDiscoverySpot seongsuSpot1 = FogDiscoverySpot(
    id: 'spot_seongsu_1',
    lat: 37.5450,
    lng: 127.0550,
    dongName: '성수2가3동',
  );
  const FogDiscoverySpot seongsuSpot2 = FogDiscoverySpot(
    id: 'spot_seongsu_2',
    lat: 37.5470,
    lng: 127.0580,
    dongName: '성수2가3동',
  );
  const FogDiscoverySpot yeoksamSpot = FogDiscoverySpot(
    id: 'spot_yeoksam_1',
    lat: 37.5000,
    lng: 127.0340,
    dongName: '역삼1동',
  );

  group('FogDiscoveryOutlineBuilder', () {
    test('미해금 동네의 발견 스팟은 닫힌 외곽선 스펙을 생성한다', () {
      final List<FogDiscoveryOutlineSpec> specs =
          FogDiscoveryOutlineBuilder.build(
            spots: const <FogDiscoverySpot>[seongsuSpot1],
            assetDb: assetDb,
            unlockedCountByDong: const <String, int>{},
          );

      expect(specs, hasLength(1));
      expect(specs.first.dongCode, '1120069000');
      expect(specs.first.selected, isFalse);
      expect(specs.first.points.length, greaterThanOrEqualTo(4));
      expect(specs.first.points.first, specs.first.points.last);
    });

    test('같은 동네에 발견 스팟이 여러 개여도 동네당 외곽선 1벌로 중복 제거한다', () {
      final List<FogDiscoveryOutlineSpec> specs =
          FogDiscoveryOutlineBuilder.build(
            spots: const <FogDiscoverySpot>[
              seongsuSpot1,
              seongsuSpot2,
              yeoksamSpot,
            ],
            assetDb: assetDb,
            unlockedCountByDong: const <String, int>{},
          );

      expect(specs, hasLength(2));
      expect(
        specs.map((s) => s.dongCode).toSet(),
        equals(<String>{'1120069000', '1168064000'}),
      );
    });

    test('해금 칸이 1개 이상 생긴 동네는 미선택 상태에서 자동 제거한다', () {
      final List<FogDiscoveryOutlineSpec> specs =
          FogDiscoveryOutlineBuilder.build(
            spots: const <FogDiscoverySpot>[seongsuSpot1, yeoksamSpot],
            assetDb: assetDb,
            unlockedCountByDong: const <String, int>{'1120069000': 1},
          );

      expect(specs, hasLength(1));
      expect(specs.first.dongCode, '1168064000');
    });

    test('selectedSpotId로 지정된 동네는 해금 여부와 무관하게 강조 표시한다', () {
      final List<FogDiscoveryOutlineSpec> specs =
          FogDiscoveryOutlineBuilder.build(
            spots: const <FogDiscoverySpot>[
              seongsuSpot1,
              seongsuSpot2,
              yeoksamSpot,
            ],
            assetDb: assetDb,
            unlockedCountByDong: const <String, int>{'1120069000': 3},
            selectedSpotId: seongsuSpot2.id,
          );

      expect(specs, hasLength(2));
      final FogDiscoveryOutlineSpec seongsu = specs.firstWhere(
        (s) => s.dongCode == '1120069000',
      );
      final FogDiscoveryOutlineSpec yeoksam = specs.firstWhere(
        (s) => s.dongCode == '1168064000',
      );
      expect(seongsu.selected, isTrue);
      expect(yeoksam.selected, isFalse);
    });

    test('선택 전환 시 diff가 삭제·재추가 없이 toUpdate로 인플레이스 갱신을 반환한다', () {
      final List<FogDiscoveryOutlineSpec> unselected =
          FogDiscoveryOutlineBuilder.build(
            spots: const <FogDiscoverySpot>[seongsuSpot1],
            assetDb: assetDb,
            unlockedCountByDong: const <String, int>{},
          );
      final List<FogDiscoveryOutlineSpec> selected =
          FogDiscoveryOutlineBuilder.build(
            spots: const <FogDiscoverySpot>[seongsuSpot1],
            assetDb: assetDb,
            unlockedCountByDong: const <String, int>{},
            selectedSpotId: seongsuSpot1.id,
          );

      final Map<String, FogDiscoveryOutlineSpec> active =
          <String, FogDiscoveryOutlineSpec>{
            for (final FogDiscoveryOutlineSpec spec in unselected)
              spec.id: spec,
          };
      final FogSpotMarkerDiff<FogDiscoveryOutlineSpec> diff =
          FogSpotOverlayPlanner.diff<FogDiscoveryOutlineSpec>(
            activeByMarkerId: active,
            nextItems: selected,
            markerIdOf: (FogDiscoveryOutlineSpec s) => s.id,
          );

      expect(diff.toAdd, isEmpty);
      expect(diff.staleIds, isEmpty);
      expect(diff.toUpdate, hasLength(1));
      expect(diff.toUpdate.first.selected, isTrue);
    });
  });
}

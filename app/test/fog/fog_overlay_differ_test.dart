import 'package:app/fog/fog.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const HexFogCellGeometry geometry = HexFogCellGeometry();

  group('FogOverlayDiffer (무플리커링 인플레이스 차분)', () {
    test('동일한 시그니처면 빈 diff를 반환해 네이티브 브리지 호출을 건너뛴다', () {
      final FogPolygonSpec spec = FogPolygonSpec(
        id: 'fog_main',
        coords: geometry.koreaOuterRectCw(),
        holes: <List<FogGeoPoint>>[
          geometry.hexRingCcw(const FogHexCoord(0, 0), resolution: 10),
        ],
        color: const Color(0x73152E40),
        zIndex: 5,
      );

      final FogOverlayDiff diff = FogOverlayDiffer.diff(
        activeSpecs: <String, FogPolygonSpec>{spec.id: spec},
        nextSpecs: <FogPolygonSpec>[spec],
      );

      expect(diff.isEmpty, isTrue);
      expect(diff.updates, isEmpty);
      expect(diff.toAdd, isEmpty);
      expect(diff.staleIds, isEmpty);
    });

    test('구멍이나 색상만 바뀌면 삭제/재등록 없이 해당 속성 플래그만 true인 update를 생성한다', () {
      final FogPolygonSpec prev = FogPolygonSpec(
        id: 'fog_main',
        coords: geometry.koreaOuterRectCw(),
        holes: <List<FogGeoPoint>>[
          geometry.hexRingCcw(const FogHexCoord(0, 0), resolution: 10),
        ],
        color: const Color(0x73152E40),
        zIndex: 5,
      );

      final FogPolygonSpec nextHolesOnly = FogPolygonSpec(
        id: 'fog_main',
        coords: geometry.koreaOuterRectCw(),
        holes: <List<FogGeoPoint>>[
          geometry.hexRingCcw(const FogHexCoord(0, 0), resolution: 10),
          geometry.hexRingCcw(const FogHexCoord(1, 0), resolution: 10),
        ],
        color: const Color(0x73152E40),
        zIndex: 5,
      );

      final FogOverlayDiff holesDiff = FogOverlayDiffer.diff(
        activeSpecs: <String, FogPolygonSpec>{prev.id: prev},
        nextSpecs: <FogPolygonSpec>[nextHolesOnly],
      );

      expect(holesDiff.toAdd, isEmpty);
      expect(holesDiff.staleIds, isEmpty);
      expect(holesDiff.updates.length, 1);
      final FogPolygonUpdate update = holesDiff.updates.first;
      expect(update.coordsChanged, isFalse);
      expect(update.holesChanged, isTrue);
      expect(update.colorChanged, isFalse);
      expect(update.zIndexChanged, isFalse);

      final FogOverlayDiff colorDiff = FogOverlayDiffer.diff(
        activeSpecs: <String, FogPolygonSpec>{prev.id: prev},
        nextSpecs: <FogPolygonSpec>[
          prev.copyWithColor(const Color(0xAA152E40)),
        ],
      );
      expect(colorDiff.updates.single.colorChanged, isTrue);
      expect(colorDiff.updates.single.holesChanged, isFalse);
    });

    test('신규 ID는 toAdd, 사라진 ID는 staleIds로 분리한다', () {
      final FogPolygonSpec oldVoid = FogPolygonSpec(
        id: 'fog_void_0',
        coords: geometry.hexRingCcw(const FogHexCoord(0, 0), resolution: 10),
        color: const Color(0x73152E40),
        zIndex: 5,
      );
      final FogPolygonSpec newPassed = FogPolygonSpec(
        id: 'fog_passed_0',
        coords: geometry.hexRingCcw(const FogHexCoord(2, 0), resolution: 10),
        color: const Color(0x40152E40),
        zIndex: 5,
      );

      final FogOverlayDiff diff = FogOverlayDiffer.diff(
        activeSpecs: <String, FogPolygonSpec>{oldVoid.id: oldVoid},
        nextSpecs: <FogPolygonSpec>[newPassed],
      );

      expect(diff.updates, isEmpty);
      expect(diff.toAdd.map((s) => s.id), <String>['fog_passed_0']);
      expect(diff.staleIds, <String>['fog_void_0']);
    });

    test('부모 칸 부분 해금 비율에 따라 4단계 버킷과 단조 감소 불투명도를 계산한다', () {
      const FogRenderConfig config = FogRenderConfig(mainFogOpacity: 0.45);
      expect(FogRenderConfig.densityBucketForRatio(0.10), 0);
      expect(FogRenderConfig.densityBucketForRatio(0.25), 1);
      expect(FogRenderConfig.densityBucketForRatio(0.50), 2);
      expect(FogRenderConfig.densityBucketForRatio(0.80), 3);

      final double b0 = config.partialFogOpacityForBucket(0);
      final double b1 = config.partialFogOpacityForBucket(1);
      final double b2 = config.partialFogOpacityForBucket(2);
      final double b3 = config.partialFogOpacityForBucket(3);

      expect(b0, greaterThan(b1));
      expect(b1, greaterThan(b2));
      expect(b2, greaterThan(b3));
      expect(b3, 0.0);
    });

    test('기본 FogRenderConfig의 지나친 칸 안개 불투명도는 70%이며 기본 안개보다 옅다', () {
      const FogRenderConfig config = FogRenderConfig();
      expect(config.passedFogOpacity, 0.70);
      expect(config.passedFogOpacity, lessThan(config.mainFogOpacity));
    });
  });
}

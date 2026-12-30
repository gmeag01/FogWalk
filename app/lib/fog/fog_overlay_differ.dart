import 'dart:math' as math;

import 'package:flutter/painting.dart';

import '../conquest/conquest_models.dart';
import '../theme/app_tokens.dart';
import 'fog_models.dart';

/// 안개 렌더러 시각·타이밍 설정 (S1 PoC S25 Edge 실측 기본값).
///
/// 색과 불투명도는 라이트 테마 값이다(DESIGN.md 2-2).
final class FogRenderConfig {
  const FogRenderConfig({
    this.fogBaseColor = AppColors.mapFog,
    this.regionalFogBaseColor = AppColors.mapFog,
    this.mainFogOpacity = 0.88,
    this.passedFogOpacity = 0.70,
    this.fogEdgeInsets = const <double>[-0.2, -0.1, 0, 0.1, 0.2],
    this.passedOutlineColor = const Color(0x991E7FC8),
    this.pendingFillColor = const Color(0x1F9A5B00),
    this.pendingOutlineColor = AppColors.amber,
    this.pendingOutlineWidth = 2.4,
    this.regionOutlineColor = const Color(0x888C96A0),
    this.regionOutlineWidth = 0.7,
    this.cellOutlineColor = const Color(0x4D0A7A4A),
    this.parentOutlineColor = const Color(0x4D0A7A4A),
    this.cellOutlineWidth = 1.0,
    this.fogGlobalZIndex = 5,
    this.cellOutlineGlobalZIndex = 7,
    this.discoveryOutlineGlobalZIndex = 9,
    this.pendingGlobalZIndex = 10,
    this.routeGlobalZIndex = 20,
    this.discoveryGlobalZIndex = 40,
    this.recommendationGlobalZIndex = 45,
    this.pinGlobalZIndex = 50,
    this.userLocationGlobalZIndex = 60,
    this.minRecommendationZoom = 13.0,
    this.maxRenderedCellOutlines = 250,
    this.sigunguMaxFogOpacity = 0.72,
    this.sigunguMinFogOpacity = 0.10,
    this.sidoMaxFogOpacity = 0.84,
    this.sidoMinFogOpacity = 0.12,
    this.viewportExpandScale = 1.5,
    this.cameraIdleDebounceMs = 300,
    this.unlockBatchDebounceMs = 120,
  });

  final Color fogBaseColor;
  final Color regionalFogBaseColor;
  final double mainFogOpacity;
  final double passedFogOpacity;

  /// 안개를 겹쳐 그릴 때 겹마다 경계를 열린 쪽으로 옮기는 정도. 칸 한 변에 대한 비율이다.
  ///
  /// 0을 중심으로 대칭이어야 농도가 다른 칸이 맞닿은 곳에 밝은 틈이 생기지 않는다.
  final List<double> fogEdgeInsets;
  final Color passedOutlineColor;
  final Color pendingFillColor;
  final Color pendingOutlineColor;
  final double pendingOutlineWidth;
  final Color regionOutlineColor;
  final double regionOutlineWidth;
  final Color cellOutlineColor;
  final Color parentOutlineColor;
  final double cellOutlineWidth;

  final int fogGlobalZIndex;
  final int cellOutlineGlobalZIndex;
  final int discoveryOutlineGlobalZIndex;
  final int pendingGlobalZIndex;
  final int routeGlobalZIndex;
  final int discoveryGlobalZIndex;
  final int recommendationGlobalZIndex;
  final int pinGlobalZIndex;
  final int userLocationGlobalZIndex;
  final double minRecommendationZoom;
  final int maxRenderedCellOutlines;
  final double sigunguMaxFogOpacity;
  final double sigunguMinFogOpacity;
  final double sidoMaxFogOpacity;
  final double sidoMinFogOpacity;

  final double viewportExpandScale;
  final int cameraIdleDebounceMs;
  final int unlockBatchDebounceMs;

  /// 겹쳐 그리는 한 겹의 색. 모두 겹치면 [mainFogOpacity]가 된다.
  Color get mainFogColor => layerColor(mainFogOpacity);

  Color layerColor(double opacity) => fogBaseColor.withValues(
    alpha: 1 - math.pow(1 - opacity, 1 / fogEdgeInsets.length).toDouble(),
  );

  /// 설계 5-5의 7단계 불투명도(0.93 -> 0.15)를 광역 단계별 목표 가독성 범위로 매핑한다.
  double effectiveRegionalOpacity(double specOpacity, RegionLevel level) {
    final double minTarget = level == RegionLevel.sigungu
        ? sigunguMinFogOpacity
        : sidoMinFogOpacity;
    final double maxTarget = level == RegionLevel.sigungu
        ? sigunguMaxFogOpacity
        : sidoMaxFogOpacity;
    const double srcMin = AppFogTokens.opacityFrom90Percent;
    const double srcMax = AppFogTokens.opacityZero;
    final double t = ((specOpacity - srcMin) / (srcMax - srcMin)).clamp(
      0.0,
      1.0,
    );
    return minTarget + t * (maxTarget - minTarget);
  }

  /// 부모 칸 내부 `res 10` 해금 비율(0.0~1.0)을 4단계 농도 버킷(0~3, 3=완전 해금)으로 나눈다.
  static int densityBucketForRatio(double ratio) {
    if (ratio >= 0.80) return 3;
    if (ratio >= 0.50) return 2;
    if (ratio >= 0.25) return 1;
    return 0;
  }

  /// 부분 해금 버킷(0~2)에 대응하는 안개 불투명도 (비율이 높을수록 옅어짐).
  double partialFogOpacityForBucket(int bucketIndex) {
    return switch (bucketIndex) {
      0 => mainFogOpacity * 0.78,
      1 => mainFogOpacity * 0.54,
      2 => mainFogOpacity * 0.28,
      _ => 0.0,
    };
  }
}

/// 지도에 올릴 폴리곤 오버레이의 불변 명세.
final class FogPolygonSpec {
  FogPolygonSpec({
    required this.id,
    required List<FogGeoPoint> coords,
    List<List<FogGeoPoint>> holes = const <List<FogGeoPoint>>[],
    required this.color,
    this.outlineColor = const Color(0xFF000000),
    this.outlineWidth = 0.0,
    required this.zIndex,
  }) : coords = List<FogGeoPoint>.unmodifiable(coords),
       holes = List<List<FogGeoPoint>>.unmodifiable(
         holes.map(List<FogGeoPoint>.unmodifiable),
       ),
       signature = _buildSignature(
         id: id,
         coords: coords,
         holes: holes,
         color: color,
         outlineColor: outlineColor,
         outlineWidth: outlineWidth,
         zIndex: zIndex,
       );

  final String id;
  final List<FogGeoPoint> coords;
  final List<List<FogGeoPoint>> holes;
  final Color color;
  final Color outlineColor;
  final double outlineWidth;
  final int zIndex;
  final String signature;

  FogPolygonSpec copyWithColor(Color nextColor) {
    return FogPolygonSpec(
      id: id,
      coords: coords,
      holes: holes,
      color: nextColor,
      outlineColor: outlineColor,
      outlineWidth: outlineWidth,
      zIndex: zIndex,
    );
  }

  static String _buildSignature({
    required String id,
    required List<FogGeoPoint> coords,
    required List<List<FogGeoPoint>> holes,
    required Color color,
    required Color outlineColor,
    required double outlineWidth,
    required int zIndex,
  }) {
    final StringBuffer buf = StringBuffer()
      ..write(id)
      ..write('|c=')
      ..write(color.toARGB32())
      ..write('|oc=')
      ..write(outlineColor.toARGB32())
      ..write('|ow=')
      ..write(outlineWidth)
      ..write('|z=')
      ..write(zIndex)
      ..write('|p=');
    _appendRing(buf, coords);
    buf
      ..write('|h=')
      ..write(holes.length);
    for (final List<FogGeoPoint> hole in holes) {
      buf.write(':');
      _appendRing(buf, hole);
    }
    return buf.toString();
  }

  static void _appendRing(StringBuffer buf, List<FogGeoPoint> ring) {
    buf.write(ring.length);
    for (final FogGeoPoint pt in ring) {
      buf
        ..write(',')
        ..write(pt.latMicro)
        ..write('/')
        ..write(pt.lngMicro);
    }
  }
}

/// 기존 오버레이 인스턴스를 detach 없이 인플레이스 갱신할 속성 집합.
final class FogPolygonUpdate {
  const FogPolygonUpdate({
    required this.spec,
    required this.coordsChanged,
    required this.holesChanged,
    required this.colorChanged,
    required this.outlineColorChanged,
    required this.outlineWidthChanged,
    required this.zIndexChanged,
  });

  final FogPolygonSpec spec;
  final bool coordsChanged;
  final bool holesChanged;
  final bool colorChanged;
  final bool outlineColorChanged;
  final bool outlineWidthChanged;
  final bool zIndexChanged;

  bool get hasAnyChange =>
      coordsChanged ||
      holesChanged ||
      colorChanged ||
      outlineColorChanged ||
      outlineWidthChanged ||
      zIndexChanged;
}

/// 기존 오버레이 상태와 다음 상태 사이의 최소 변경 계획.
final class FogOverlayDiff {
  const FogOverlayDiff({
    required this.updates,
    required this.toAdd,
    required this.staleIds,
  });

  final List<FogPolygonUpdate> updates;
  final List<FogPolygonSpec> toAdd;
  final List<String> staleIds;

  bool get isEmpty => updates.isEmpty && toAdd.isEmpty && staleIds.isEmpty;
}

/// 플리커링 방지를 위해 기존 `NPolygonOverlay`의 인플레이스 갱신·추가·사후 삭제를 계산한다.
abstract final class FogOverlayDiffer {
  static String buildCombinedSignature(List<FogPolygonSpec> specs) {
    return specs.map((s) => s.signature).join(';;');
  }

  static FogOverlayDiff diff({
    required Map<String, FogPolygonSpec> activeSpecs,
    required List<FogPolygonSpec> nextSpecs,
  }) {
    final Set<String> desiredIds = <String>{};
    final List<FogPolygonUpdate> updates = <FogPolygonUpdate>[];
    final List<FogPolygonSpec> toAdd = <FogPolygonSpec>[];

    for (final FogPolygonSpec spec in nextSpecs) {
      desiredIds.add(spec.id);
      final FogPolygonSpec? prev = activeSpecs[spec.id];
      if (prev == null) {
        toAdd.add(spec);
        continue;
      }
      if (prev.signature == spec.signature) {
        continue;
      }

      final FogPolygonUpdate update = FogPolygonUpdate(
        spec: spec,
        coordsChanged: !samePoints(prev.coords, spec.coords),
        holesChanged: !sameHoles(prev.holes, spec.holes),
        colorChanged: prev.color != spec.color,
        outlineColorChanged: prev.outlineColor != spec.outlineColor,
        outlineWidthChanged: prev.outlineWidth != spec.outlineWidth,
        zIndexChanged: prev.zIndex != spec.zIndex,
      );
      if (update.hasAnyChange) {
        updates.add(update);
      }
    }

    final List<String> staleIds = activeSpecs.keys
        .where((id) => !desiredIds.contains(id))
        .toList(growable: false);

    return FogOverlayDiff(updates: updates, toAdd: toAdd, staleIds: staleIds);
  }

  static bool samePoints(List<FogGeoPoint> a, List<FogGeoPoint> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  static bool sameHoles(List<List<FogGeoPoint>> a, List<List<FogGeoPoint>> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (!samePoints(a[i], b[i])) return false;
    }
    return true;
  }
}

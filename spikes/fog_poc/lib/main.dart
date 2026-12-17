import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_naver_map/flutter_naver_map.dart';
import 'package:material_ui/material_ui.dart';

import 'fog/fog_merger.dart';
import 'fog/hex_grid.dart';

const _configChannel = MethodChannel('fog_poc/config');
const _envClientId = String.fromEnvironment('NAVER_MAP_CLIENT_ID');

final ValueNotifier<String?> sdkAuthError = ValueNotifier<String?>(null);
bool hasClientIdConfigured = false;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  var clientId = _envClientId.trim();
  if (clientId.isEmpty) {
    try {
      clientId =
          (await _configChannel.invokeMethod<String>('getNaverMapClientId'))
              ?.trim() ??
          '';
    } on PlatformException {
      clientId = '';
    } on MissingPluginException {
      clientId = '';
    }
  }

  hasClientIdConfigured = clientId.isNotEmpty;

  await FlutterNaverMap().init(
    clientId: clientId.isEmpty ? null : clientId,
    onAuthFailed: (ex) {
      sdkAuthError.value = '${ex.code}: ${ex.message}';
    },
  );

  runApp(const FogPocApp());
}

enum FogRenderMode {
  mergedReverse('③ 병합 역안개'),
  simpleReverse('③-간이 낱개구멍'),
  brightHex('① 밝은 육각');

  final String label;
  const FogRenderMode(this.label);
}

enum PocScenario {
  defaultCluster('기본'),
  thousandCells('1,000칸 (#1)'),
  donutIsland('도넛+섬 (#10)');

  final String label;
  const PocScenario(this.label);
}

class _PolygonSpec {
  final String id;
  final List<NLatLng> coords;
  final List<List<NLatLng>> holes;
  final Color color;
  final Color outlineColor;
  final double outlineWidth;
  final int zIndex;
  final String signature;

  _PolygonSpec({
    required this.id,
    required this.coords,
    this.holes = const [],
    required this.color,
    this.outlineColor = Colors.black,
    this.outlineWidth = 0,
    required this.zIndex,
  }) : signature = _buildSignature(
         id: id,
         coords: coords,
         holes: holes,
         color: color,
         outlineColor: outlineColor,
         outlineWidth: outlineWidth,
         zIndex: zIndex,
       );

  static String _buildSignature({
    required String id,
    required List<NLatLng> coords,
    required List<List<NLatLng>> holes,
    required Color color,
    required Color outlineColor,
    required double outlineWidth,
    required int zIndex,
  }) {
    final buf = StringBuffer()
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
    for (final hole in holes) {
      buf.write(':');
      _appendRing(buf, hole);
    }
    return buf.toString();
  }

  static void _appendRing(StringBuffer buf, List<NLatLng> ring) {
    buf.write(ring.length);
    for (final pt in ring) {
      buf
        ..write(',')
        ..write(pt.latitude.toStringAsFixed(6))
        ..write('/')
        ..write(pt.longitude.toStringAsFixed(6));
    }
  }
}

class _MergeTaskInput {
  final List<List<GeoPoint>> rings;
  final GeoBounds? bounds;

  const _MergeTaskInput(this.rings, this.bounds);
}

FogMergeResult _runMergeInIsolate(_MergeTaskInput input) {
  return FogMerger.mergeCellRings(input.rings, viewportBounds: input.bounds);
}

class FogPocApp extends StatelessWidget {
  const FogPocApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'FogWalk A파트 PoC',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(useMaterial3: true),
      home: const FogPocHomePage(),
    );
  }
}

class FogPocHomePage extends StatefulWidget {
  const FogPocHomePage({super.key});

  @override
  State<FogPocHomePage> createState() => _FogPocHomePageState();
}

class _FogPocHomePageState extends State<FogPocHomePage> {
  static const _hudColor = Color(0xEB0C1C29);
  static const _hudBorder = Color(0xFF38586A);
  static const _limeAccent = Color(0xFFC2FF75);

  NaverMapController? _controller;
  StreamSubscription<OnCameraChangedParams>? _cameraSub;
  Timer? _debounceTimer;

  PocScenario _scenario = PocScenario.defaultCluster;
  FogRenderMode _renderMode = FogRenderMode.mergedReverse;
  bool _useInkBase = false;
  int _fogZIndex = 5;
  bool _invertHoleWinding = false;
  bool _useViewportCulling = true;
  bool _showPassedCells = true;
  bool _panelExpanded = true;
  NMapType _mapType = NMapType.basic;
  bool _nightMode = false;
  String? _customStyleId;

  late Set<HexCell> _unlockedCells;
  late Set<HexCell> _passedCells;
  final List<NMarker> _pinMarkers = [];
  final Map<String, NPolygonOverlay> _activeFogPolygons = {};
  final Map<String, _PolygonSpec> _activeFogSpecs = {};
  final List<String> _activeSpecOrder = [];
  String? _lastRenderSignature;

  // 카메라·통계·탭·농도 상태는 ValueNotifier로 분리해 NaverMap 위젯 리빌드를 차단한다.
  final ValueNotifier<double> _zoomNotifier = ValueNotifier<double>(15.2);
  final ValueNotifier<({double mergeMs, int cellCount, int overlayCount})>
  _statsNotifier = ValueNotifier((mergeMs: 0.0, cellCount: 0, overlayCount: 0));
  final ValueNotifier<int> _unlockedCountNotifier = ValueNotifier<int>(0);
  final ValueNotifier<String> _tapLogNotifier = ValueNotifier<String>(
    '지도 롱탭 또는 심볼 탭 테스트(#9)',
  );
  final ValueNotifier<double> _fogOpacityNotifier = ValueNotifier<double>(0.45);
  final ValueNotifier<double> _passedOpacityNotifier = ValueNotifier<double>(
    0.25,
  );

  Color get _baseFogRgb =>
      _useInkBase ? const Color(0xFF0C1C29) : const Color(0xFF152E40);
  Color get _currentMainFogColor =>
      _baseFogRgb.withValues(alpha: _fogOpacityNotifier.value);
  Color get _currentPassedFogColor =>
      _baseFogRgb.withValues(alpha: _passedOpacityNotifier.value);

  NLatLng _currentTarget = const NLatLng(HexGrid.anchorLat, HexGrid.anchorLng);
  String _customStyleStatus = '미적용';
  int _walkStep = 0;
  bool _isRendering = false;
  bool _pendingRefresh = false;

  @override
  void initState() {
    super.initState();
    _unlockedCells = HexGrid.generateDefaultCells();
    _passedCells = HexGrid.generatePassedCells();
    _unlockedCountNotifier.value = _unlockedCells.length;
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _cameraSub?.cancel();
    _zoomNotifier.dispose();
    _statsNotifier.dispose();
    _unlockedCountNotifier.dispose();
    _tapLogNotifier.dispose();
    _fogOpacityNotifier.dispose();
    _passedOpacityNotifier.dispose();
    super.dispose();
  }

  void _onMapReady(NaverMapController controller) {
    _controller = controller;
    _cameraSub = controller.nowCameraPositionStream.listen((event) {
      _zoomNotifier.value = event.position.zoom;
      _currentTarget = event.position.target;
      if (event.isIdle) {
        _scheduleFogRefresh(delayMs: 300);
      }
    });
    _addDefaultMarkers();
    _refreshFogOverlays();
  }

  Future<void> _addDefaultMarkers() async {
    final controller = _controller;
    if (controller == null) return;
    final sampleCenter = HexGrid.cellCenter(const HexCell(0, 0));
    final marker = NMarker(
      id: 'pin_default_0',
      position: NLatLng(sampleCenter.lat, sampleCenter.lng),
      caption: const NOverlayCaption(text: '서울숲 기준핀 (안개 위)'),
    )..setGlobalZIndex(50);

    _pinMarkers.add(marker);
    await controller.addOverlay(marker);
  }

  void _scheduleFogRefresh({int delayMs = 300}) {
    _debounceTimer?.cancel();
    _debounceTimer = Timer(
      Duration(milliseconds: delayMs),
      _refreshFogOverlays,
    );
  }

  Future<void> _refreshFogOverlays() async {
    final controller = _controller;
    if (controller == null) return;
    if (_isRendering) {
      // 빠른 연속 해금이나 카메라 정지 이벤트가 겹칠 때 최신 상태를 1회 더 반영한다.
      _pendingRefresh = true;
      return;
    }
    _isRendering = true;

    try {
      do {
        _pendingRefresh = false;

        GeoBounds? cullingBounds;
        if (_useViewportCulling) {
          final raw = await controller.getContentBounds();
          cullingBounds = GeoBounds(
            south: raw.southWest.latitude,
            west: raw.southWest.longitude,
            north: raw.northEast.latitude,
            east: raw.northEast.longitude,
          ).expanded(1.5);
        }

        final effectivePassedCells =
            (_showPassedCells && _renderMode != FogRenderMode.brightHex)
            ? _passedCells.where((c) => !_unlockedCells.contains(c)).toList()
            : const <HexCell>[];

        // 설계 5-5: 지나친 칸도 검은 안개에서 구멍을 뚫은 뒤 옅은 반투명 안개를 덮어야 구분된다.
        final holeCells = effectivePassedCells.isEmpty
            ? _unlockedCells
            : <HexCell>{..._unlockedCells, ...effectivePassedCells};
        final cellRings = holeCells.map(HexGrid.cellRingCcw).toList();
        final specs = <_PolygonSpec>[];
        var mergeMs = 0.0;
        var mergedCount = cellRings.length;

        if (_renderMode == FogRenderMode.mergedReverse) {
          final result = await compute(
            _runMergeInIsolate,
            _MergeTaskInput(cellRings, cullingBounds),
          );
          mergeMs = result.elapsedMillis;
          mergedCount = result.mergedCellCount;

          final holes = result.outerHoles
              .map((ring) => _toNLatLngs(ring, invert: _invertHoleWinding))
              .toList();

          specs.add(
            _PolygonSpec(
              id: 'fog_main',
              coords: _toNLatLngs(HexGrid.koreaOuterRectCw()),
              holes: holes,
              color: _currentMainFogColor,
              outlineWidth: 0,
              zIndex: _fogZIndex,
            ),
          );

          for (var i = 0; i < result.voidPolygons.length; i++) {
            final voidPoly = result.voidPolygons[i];
            final islandHoles = voidPoly.islandHoles
                .map((ring) => _toNLatLngs(ring, invert: _invertHoleWinding))
                .toList();
            specs.add(
              _PolygonSpec(
                id: 'fog_void_$i',
                coords: _toNLatLngs(voidPoly.coords),
                holes: islandHoles,
                color: _currentMainFogColor,
                outlineWidth: 0,
                zIndex: _fogZIndex,
              ),
            );
          }
        } else if (_renderMode == FogRenderMode.simpleReverse) {
          final sw = Stopwatch()..start();
          final filtered = cullingBounds == null
              ? cellRings
              : cellRings
                    .where(
                      (ring) => ring.any(
                        (p) => cullingBounds!.contains(p.lat, p.lng),
                      ),
                    )
                    .toList();
          mergedCount = filtered.length;
          final holes = filtered
              .map((ring) => _toNLatLngs(ring, invert: _invertHoleWinding))
              .toList();
          specs.add(
            _PolygonSpec(
              id: 'fog_simple',
              coords: _toNLatLngs(HexGrid.koreaOuterRectCw()),
              holes: holes,
              color: _currentMainFogColor,
              outlineWidth: 0,
              zIndex: _fogZIndex,
            ),
          );
          sw.stop();
          mergeMs = sw.elapsedMicroseconds / 1000.0;
        } else {
          // ① 후퇴안: 다크 지도 위 밝은 육각형 그리기
          final sw = Stopwatch()..start();
          var idx = 0;
          for (final ring in _unlockedCells.map(HexGrid.cellRingCcw)) {
            if (cullingBounds != null &&
                !ring.any((p) => cullingBounds!.contains(p.lat, p.lng))) {
              continue;
            }
            specs.add(
              _PolygonSpec(
                id: 'bright_hex_${idx++}',
                coords: _toNLatLngs(ring),
                color: const Color(0x5534D399),
                outlineColor: const Color(0xAA38BDF8),
                outlineWidth: 1,
                zIndex: _fogZIndex,
              ),
            );
          }
          mergedCount = idx;
          sw.stop();
          mergeMs = sw.elapsedMicroseconds / 1000.0;
        }

        if (effectivePassedCells.isNotEmpty) {
          final passedResult = await compute(
            _runMergeInIsolate,
            _MergeTaskInput(
              effectivePassedCells.map(HexGrid.cellRingCcw).toList(),
              cullingBounds,
            ),
          );
          for (var i = 0; i < passedResult.outerHoles.length; i++) {
            final ring = passedResult.outerHoles[i];
            specs.add(
              _PolygonSpec(
                id: 'fog_passed_$i',
                coords: _toNLatLngs(ring, invert: !_invertHoleWinding),
                color: _currentPassedFogColor,
                outlineColor: const Color(0x9968DED4),
                outlineWidth: 1.2,
                zIndex: _fogZIndex,
              ),
            );
          }
        }

        final nextRenderSignature = specs.map((s) => s.signature).join(';;');
        if (nextRenderSignature != _lastRenderSignature ||
            _activeFogPolygons.length != specs.length) {
          final desiredIds = <String>{};
          final toAdd = <NAddableOverlay>{};

          // 1) 기존 오버레이는 detach 없이 속성만 인플레이스 갱신해 공백 프레임을 막는다.
          for (final spec in specs) {
            desiredIds.add(spec.id);
            final existing = _activeFogPolygons[spec.id];
            final prevSpec = _activeFogSpecs[spec.id];
            if (existing != null && prevSpec != null) {
              if (!_samePoints(prevSpec.coords, spec.coords)) {
                existing.setCoords(spec.coords);
              }
              if (!_sameHoles(prevSpec.holes, spec.holes)) {
                existing.setHoles(spec.holes);
              }
              if (prevSpec.color != spec.color) {
                existing.setColor(spec.color);
              }
              if (prevSpec.outlineColor != spec.outlineColor) {
                existing.setOutlineColor(spec.outlineColor);
              }
              if (prevSpec.outlineWidth != spec.outlineWidth) {
                existing.setOutlineWidth(spec.outlineWidth);
              }
              if (prevSpec.zIndex != spec.zIndex) {
                existing.setGlobalZIndex(spec.zIndex);
              }
              _activeFogSpecs[spec.id] = spec;
            } else {
              final overlay = NPolygonOverlay(
                id: spec.id,
                coords: spec.coords,
                holes: spec.holes,
                color: spec.color,
                outlineColor: spec.outlineColor,
                outlineWidth: spec.outlineWidth,
              )..setGlobalZIndex(spec.zIndex);
              toAdd.add(overlay);
              _activeFogPolygons[spec.id] = overlay;
              _activeFogSpecs[spec.id] = spec;
            }
          }

          // 2) 새 오버레이를 먼저 올린 뒤 남은 구버전 ID를 사후 정리한다.
          if (toAdd.isNotEmpty) {
            await controller.addOverlayAll(toAdd);
          }

          final staleIds = _activeFogPolygons.keys
              .where((id) => !desiredIds.contains(id))
              .toList();
          for (final staleId in staleIds) {
            final stale = _activeFogPolygons.remove(staleId);
            _activeFogSpecs.remove(staleId);
            if (stale != null) {
              await controller.deleteOverlay(stale.info);
            }
          }

          _activeSpecOrder
            ..clear()
            ..addAll(specs.map((s) => s.id));
          _lastRenderSignature = nextRenderSignature;
        }

        _statsNotifier.value = (
          mergeMs: mergeMs,
          cellCount: mergedCount,
          overlayCount: specs.length,
        );
      } while (_pendingRefresh && mounted);
    } finally {
      _isRendering = false;
    }
  }

  /// 슬라이더 조작 시 재병합 없이 기존 폴리곤의 색상만 즉시 교체한다.
  void _applyLiveFogColors() {
    final mainColor = _currentMainFogColor;
    final passedColor = _currentPassedFogColor;

    for (final entry in _activeFogPolygons.entries) {
      final id = entry.key;
      final overlay = entry.value;
      final prevSpec = _activeFogSpecs[id];
      if (prevSpec == null) continue;

      final Color? nextColor;
      if (id == 'fog_main' ||
          id == 'fog_simple' ||
          id.startsWith('fog_void_')) {
        nextColor = mainColor;
      } else if (id.startsWith('fog_passed_')) {
        nextColor = passedColor;
      } else {
        nextColor = null;
      }
      if (nextColor == null || prevSpec.color == nextColor) continue;

      overlay.setColor(nextColor);
      _activeFogSpecs[id] = _PolygonSpec(
        id: prevSpec.id,
        coords: prevSpec.coords,
        holes: prevSpec.holes,
        color: nextColor,
        outlineColor: prevSpec.outlineColor,
        outlineWidth: prevSpec.outlineWidth,
        zIndex: prevSpec.zIndex,
      );
    }

    if (_activeSpecOrder.isNotEmpty) {
      _lastRenderSignature = _activeSpecOrder
          .map((id) => _activeFogSpecs[id]?.signature)
          .whereType<String>()
          .join(';;');
    }
  }

  static bool _samePoints(List<NLatLng> a, List<NLatLng> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  static bool _sameHoles(List<List<NLatLng>> a, List<List<NLatLng>> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!_samePoints(a[i], b[i])) return false;
    }
    return true;
  }

  List<NLatLng> _toNLatLngs(List<GeoPoint> points, {bool invert = false}) {
    final ordered = invert ? points.reversed : points;
    return ordered.map((p) => NLatLng(p.lat, p.lng)).toList();
  }

  Future<void> _selectScenario(PocScenario scenario) async {
    setState(() {
      _scenario = scenario;
      switch (scenario) {
        case PocScenario.defaultCluster:
          _unlockedCells = HexGrid.generateDefaultCells();
        case PocScenario.thousandCells:
          _unlockedCells = HexGrid.generate1000Cells();
        case PocScenario.donutIsland:
          _unlockedCells = HexGrid.generateDonutWithIsland();
      }
    });
    _unlockedCountNotifier.value = _unlockedCells.length;

    final zoom = scenario == PocScenario.thousandCells ? 13.8 : 15.2;
    await _controller?.updateCamera(
      NCameraUpdate.withParams(
        target: const NLatLng(HexGrid.anchorLat, HexGrid.anchorLng),
        zoom: zoom,
      ),
    );
    await _refreshFogOverlays();
  }

  Future<void> _walkOneMoreCell() async {
    _walkStep++;
    final nextCell = HexCell(2 + (_walkStep % 6), -(_walkStep ~/ 6));
    _unlockedCells.add(nextCell);
    _unlockedCountNotifier.value = _unlockedCells.length;
    // 연타 시 네이티브 폴리곤 갱신을 120ms 단위로 묶어 깜빡임을 방지한다.
    _scheduleFogRefresh(delayMs: 120);
  }

  Future<void> _addPinAt(NLatLng pos, String label) async {
    final controller = _controller;
    if (controller == null) return;
    final marker = NMarker(
      id: 'pin_${DateTime.now().microsecondsSinceEpoch}',
      position: pos,
      caption: NOverlayCaption(text: label),
    )..setGlobalZIndex(50);
    _pinMarkers.add(marker);
    await controller.addOverlay(marker);
  }

  Future<void> _zoomBy(double delta) async {
    final controller = _controller;
    if (controller == null) return;
    final nextZoom = (_zoomNotifier.value + delta).clamp(8.0, 18.0);
    await controller.updateCamera(NCameraUpdate.withParams(zoom: nextZoom));
  }

  Future<void> _openCustomStyleDialog() async {
    final textController = TextEditingController(text: _customStyleId ?? '');
    final applied = await showDialog<String?>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('PoC #3: 네이버 커스텀 스타일 테스트'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '네이버 클라우드 Style Editor에서 발급한 Style ID를 넣거나, '
              'Navi 야간 모드(무료 기본 대안)를 테스트할 수 있습니다.',
              style: TextStyle(fontSize: 12),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: textController,
              decoration: const InputDecoration(
                labelText: 'customStyleId (비우면 해제)',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              setState(() {
                _mapType = _mapType == NMapType.navi
                    ? NMapType.basic
                    : NMapType.navi;
                _nightMode = _mapType == NMapType.navi;
                _customStyleId = null;
                _customStyleStatus = _nightMode ? 'Navi 야간모드' : 'Basic 기본';
              });
              Navigator.pop(ctx);
            },
            child: const Text('Navi 야간 토글'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('취소'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, textController.text.trim()),
            child: const Text('Style ID 적용'),
          ),
        ],
      ),
    );

    if (applied != null && mounted) {
      setState(() {
        _customStyleId = applied.isEmpty ? null : applied;
        _customStyleStatus = applied.isEmpty ? '해제됨' : '요청 중 ($applied)';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SizedBox.expand(
        child: Stack(
          fit: StackFit.expand,
          children: [
            // 1. 네이버 지도 + 역안개 오버레이
            Positioned.fill(
              child: NaverMap(
                options: NaverMapViewOptions(
                  initialCameraPosition: const NCameraPosition(
                    target: NLatLng(HexGrid.anchorLat, HexGrid.anchorLng),
                    zoom: 15.2,
                  ),
                  mapType: _mapType,
                  nightModeEnable: _nightMode,
                  customStyleId: _customStyleId,
                  indoorEnable: false,
                  consumeSymbolTapEvents: true,
                  rotationGesturesEnable: true,
                ),
                onMapReady: _onMapReady,
                onMapLongTapped: (point, latLng) {
                  _tapLogNotifier.value =
                      '롱탭(#9): ${latLng.latitude.toStringAsFixed(5)}, '
                      '${latLng.longitude.toStringAsFixed(5)}';
                  _addPinAt(latLng, '롱탭 핀');
                },
                onSymbolTapped: (symbol) {
                  _tapLogNotifier.value = '심볼탭(#9): ${symbol.caption}';
                },
                onCustomStyleLoaded: () {
                  if (mounted) {
                    setState(() => _customStyleStatus = '커스텀 스타일 로드 성공 (#3)');
                  }
                },
                onCustomStyleLoadFailed: (ex) {
                  if (mounted) {
                    setState(() => _customStyleStatus = '실패(#3): $ex');
                  }
                },
              ),
            ),

            // 2. 상단 HUD + 접이식 PoC 컨트롤 패널
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _buildTopHud(),
                      const SizedBox(height: 6),
                      if (_panelExpanded) _buildPocControlPanel(),
                      ValueListenableBuilder<String?>(
                        valueListenable: sdkAuthError,
                        builder: (context, authErr, _) {
                          if (hasClientIdConfigured && authErr == null) {
                            return const SizedBox.shrink();
                          }
                          return _buildAuthWarningBanner(authErr);
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),

            // 3. 좌하단 탭 이벤트 로그 (#9 검증용)
            Positioned(
              left: 12,
              bottom: 92,
              right: 84,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: _hudColor,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: _hudBorder),
                ),
                child: ValueListenableBuilder<String>(
                  valueListenable: _tapLogNotifier,
                  builder: (context, tapLog, _) => Text(
                    tapLog,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, color: Colors.white),
                  ),
                ),
              ),
            ),

            // 4. 우측 하단 엄지 영역: 핀+ / + / −
            Positioned(
              right: 12,
              bottom: 92,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  FloatingActionButton.small(
                    heroTag: 'pin_add',
                    onPressed: () async {
                      await _addPinAt(_currentTarget, '현재화면 핀');
                      if (mounted) {
                        _tapLogNotifier.value = '핀 추가됨 (zIndex 50, 안개 위 표시 확인)';
                      }
                    },
                    child: const Icon(Icons.add_location_alt),
                  ),
                  const SizedBox(height: 8),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: _hudColor,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: _hudBorder),
                    ),
                    child: Column(
                      children: [
                        IconButton(
                          onPressed: () => _zoomBy(1.0),
                          icon: const Icon(Icons.add, size: 20),
                          tooltip: '확대',
                        ),
                        const Divider(height: 1, color: _hudBorder),
                        IconButton(
                          onPressed: () => _zoomBy(-1.0),
                          icon: const Icon(Icons.remove, size: 20),
                          tooltip: '축소',
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // 5. 하단 중앙: 걸음 시뮬레이션 버튼
            Positioned(
              left: 16,
              right: 16,
              bottom: 20,
              child: SafeArea(
                top: false,
                child: Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: _walkOneMoreCell,
                        icon: const Icon(Icons.directions_walk),
                        label: ValueListenableBuilder<int>(
                          valueListenable: _unlockedCountNotifier,
                          builder: (context, count, _) =>
                              Text('걸어서 1칸 해금 (총 $count칸)'),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTopHud() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: _hudColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _hudBorder),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ValueListenableBuilder<double>(
                  valueListenable: _zoomNotifier,
                  builder: (context, zoom, _) =>
                      ValueListenableBuilder<
                        ({double mergeMs, int cellCount, int overlayCount})
                      >(
                        valueListenable: _statsNotifier,
                        builder: (context, stats, _) => Text(
                          'Z${zoom.toStringAsFixed(1)} · '
                          '병합 ${stats.mergeMs.toStringAsFixed(1)}ms · '
                          '${stats.cellCount}칸 → 오버레이 ${stats.overlayCount}개',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: _limeAccent,
                          ),
                        ),
                      ),
                ),
                const SizedBox(height: 2),
                ValueListenableBuilder<double>(
                  valueListenable: _fogOpacityNotifier,
                  builder: (context, fogAlpha, _) =>
                      ValueListenableBuilder<double>(
                        valueListenable: _passedOpacityNotifier,
                        builder: (context, passedAlpha, _) => Text(
                          '모드: ${_renderMode.label} | '
                          '안개 ${(fogAlpha * 100).round()}% · '
                          '지나친 ${(passedAlpha * 100).round()}% | '
                          'z=$_fogZIndex | $_customStyleStatus',
                          style: const TextStyle(
                            fontSize: 11,
                            color: Colors.white70,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                ),
              ],
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            onPressed: () => setState(() => _panelExpanded = !_panelExpanded),
            icon: Icon(
              _panelExpanded ? Icons.expand_less : Icons.expand_more,
              color: Colors.white,
            ),
            tooltip: 'PoC 패널 접기/펼치기',
          ),
        ],
      ),
    );
  }

  Widget _buildPocControlPanel() {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: _hudColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _hudBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final s in PocScenario.values)
                ChoiceChip(
                  label: Text(s.label, style: const TextStyle(fontSize: 11)),
                  selected: _scenario == s,
                  onSelected: (_) => _selectScenario(s),
                  visualDensity: VisualDensity.compact,
                ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final m in FogRenderMode.values)
                ChoiceChip(
                  label: Text(m.label, style: const TextStyle(fontSize: 11)),
                  selected: _renderMode == m,
                  onSelected: (_) {
                    setState(() => _renderMode = m);
                    _refreshFogOverlays();
                  },
                  visualDensity: VisualDensity.compact,
                ),
            ],
          ),
          const SizedBox(height: 6),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                const Text('z(#8): ', style: TextStyle(fontSize: 11)),
                for (final z in [0, 1, 5, 10, 20])
                  Padding(
                    padding: const EdgeInsets.only(right: 4),
                    child: ChoiceChip(
                      label: Text('$z', style: const TextStyle(fontSize: 11)),
                      selected: _fogZIndex == z,
                      onSelected: (_) {
                        setState(() => _fogZIndex = z);
                        _refreshFogOverlays();
                      },
                      visualDensity: VisualDensity.compact,
                    ),
                  ),
                FilterChip(
                  label: const Text('구멍반전(#2)', style: TextStyle(fontSize: 11)),
                  selected: _invertHoleWinding,
                  onSelected: (v) {
                    setState(() => _invertHoleWinding = v);
                    _refreshFogOverlays();
                  },
                  visualDensity: VisualDensity.compact,
                ),
                const SizedBox(width: 4),
                FilterChip(
                  label: const Text('BBox컬링', style: TextStyle(fontSize: 11)),
                  selected: _useViewportCulling,
                  onSelected: (v) {
                    setState(() => _useViewportCulling = v);
                    _refreshFogOverlays();
                  },
                  visualDensity: VisualDensity.compact,
                ),
                const SizedBox(width: 4),
                FilterChip(
                  label: const Text('지나친칸', style: TextStyle(fontSize: 11)),
                  selected: _showPassedCells,
                  onSelected: (v) {
                    setState(() => _showPassedCells = v);
                    _refreshFogOverlays();
                  },
                  visualDensity: VisualDensity.compact,
                ),
                const SizedBox(width: 4),
                FilterChip(
                  label: const Text('ink톤', style: TextStyle(fontSize: 11)),
                  selected: _useInkBase,
                  onSelected: (v) {
                    setState(() => _useInkBase = v);
                    _applyLiveFogColors();
                  },
                  visualDensity: VisualDensity.compact,
                ),
                const SizedBox(width: 4),
                OutlinedButton(
                  onPressed: _openCustomStyleDialog,
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  child: const Text('스타일(#3)', style: TextStyle(fontSize: 11)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 3,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 13),
              activeTrackColor: _limeAccent,
              thumbColor: _limeAccent,
              inactiveTrackColor: _hudBorder,
            ),
            child: Column(
              children: [
                _buildOpacitySliderRow(
                  label: '안개',
                  notifier: _fogOpacityNotifier,
                  min: 0.30,
                  max: 0.98,
                  divisions: 68,
                ),
                _buildOpacitySliderRow(
                  label: '지나친',
                  notifier: _passedOpacityNotifier,
                  min: 0.10,
                  max: 0.70,
                  divisions: 60,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOpacitySliderRow({
    required String label,
    required ValueNotifier<double> notifier,
    required double min,
    required double max,
    required int divisions,
  }) {
    return ValueListenableBuilder<double>(
      valueListenable: notifier,
      builder: (context, value, _) {
        final pct = (value * 100).round();
        return SizedBox(
          height: 28,
          child: Row(
            children: [
              SizedBox(
                width: 68,
                child: Text(
                  '$label $pct%',
                  style: const TextStyle(fontSize: 11, color: Colors.white),
                ),
              ),
              Expanded(
                child: Slider(
                  value: value,
                  min: min,
                  max: max,
                  divisions: divisions,
                  onChanged: (next) {
                    notifier.value = next;
                    _applyLiveFogColors();
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildAuthWarningBanner(String? authErr) {
    final msg = !hasClientIdConfigured
        ? 'NAVER_MAP_CLIENT_ID가 비어 있습니다. app/android/local.properties에 키를 넣으면 실지도가 뜹니다.'
        : '네이버 지도 인증 실패: $authErr (패키지명 kr.fogexplorer.app.demo 확인)';
    return Container(
      margin: const EdgeInsets.only(top: 6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xE67C2D12),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.orangeAccent),
      ),
      child: Text(
        msg,
        style: const TextStyle(fontSize: 11, color: Colors.white),
      ),
    );
  }
}

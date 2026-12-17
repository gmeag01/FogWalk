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
  NaverMapController? _controller;
  StreamSubscription<OnCameraChangedParams>? _cameraSub;
  Timer? _debounceTimer;

  PocScenario _scenario = PocScenario.defaultCluster;
  FogRenderMode _renderMode = FogRenderMode.mergedReverse;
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
  final Set<NOverlayInfo> _fogOverlayInfos = {};

  double _currentZoom = 15.0;
  NLatLng _currentTarget = const NLatLng(HexGrid.anchorLat, HexGrid.anchorLng);
  double _lastMergeMs = 0.0;
  int _lastMergedCellCount = 0;
  int _lastOverlayCount = 0;
  String _lastTapLog = '지도 롱탭 또는 심볼 탭 테스트(#9)';
  String _customStyleStatus = '미적용';
  int _walkStep = 0;
  bool _isRendering = false;

  @override
  void initState() {
    super.initState();
    _unlockedCells = HexGrid.generateDefaultCells();
    _passedCells = HexGrid.generatePassedCells();
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _cameraSub?.cancel();
    super.dispose();
  }

  void _onMapReady(NaverMapController controller) {
    _controller = controller;
    _cameraSub = controller.nowCameraPositionStream.listen((event) {
      if (mounted) {
        setState(() {
          _currentZoom = event.position.zoom;
          _currentTarget = event.position.target;
        });
      }
      if (event.isIdle) {
        _scheduleFogRefresh();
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

  void _scheduleFogRefresh() {
    _debounceTimer?.cancel();
    _debounceTimer = Timer(
      const Duration(milliseconds: 300),
      _refreshFogOverlays,
    );
  }

  Future<void> _refreshFogOverlays() async {
    final controller = _controller;
    if (controller == null || _isRendering) return;
    _isRendering = true;

    try {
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

      final cellRings = _unlockedCells.map(HexGrid.cellRingCcw).toList();
      final nextOverlays = <NAddableOverlay>{};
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

        final mainFog = NPolygonOverlay(
          id: 'fog_main',
          coords: _toNLatLngs(HexGrid.koreaOuterRectCw()),
          holes: holes,
          color: const Color(0xDF0F172A),
          outlineWidth: 0,
        )..setGlobalZIndex(_fogZIndex);
        nextOverlays.add(mainFog);

        for (var i = 0; i < result.voidPolygons.length; i++) {
          final voidPoly = result.voidPolygons[i];
          final islandHoles = voidPoly.islandHoles
              .map((ring) => _toNLatLngs(ring, invert: _invertHoleWinding))
              .toList();
          final overlay = NPolygonOverlay(
            id: 'fog_void_$i',
            coords: _toNLatLngs(voidPoly.coords),
            holes: islandHoles,
            color: const Color(0xDF0F172A),
            outlineWidth: 0,
          )..setGlobalZIndex(_fogZIndex);
          nextOverlays.add(overlay);
        }
      } else if (_renderMode == FogRenderMode.simpleReverse) {
        final sw = Stopwatch()..start();
        final filtered = cullingBounds == null
            ? cellRings
            : cellRings
                  .where(
                    (ring) =>
                        ring.any((p) => cullingBounds!.contains(p.lat, p.lng)),
                  )
                  .toList();
        mergedCount = filtered.length;
        final holes = filtered
            .map((ring) => _toNLatLngs(ring, invert: _invertHoleWinding))
            .toList();
        final mainFog = NPolygonOverlay(
          id: 'fog_simple',
          coords: _toNLatLngs(HexGrid.koreaOuterRectCw()),
          holes: holes,
          color: const Color(0xDF0F172A),
          outlineWidth: 0,
        )..setGlobalZIndex(_fogZIndex);
        nextOverlays.add(mainFog);
        sw.stop();
        mergeMs = sw.elapsedMicroseconds / 1000.0;
      } else {
        // ① 후퇴안: 다크 지도 위 밝은 육각형 그리기
        final sw = Stopwatch()..start();
        var idx = 0;
        for (final ring in cellRings) {
          if (cullingBounds != null &&
              !ring.any((p) => cullingBounds!.contains(p.lat, p.lng))) {
            continue;
          }
          final hexOverlay = NPolygonOverlay(
            id: 'bright_hex_${idx++}',
            coords: _toNLatLngs(ring),
            color: const Color(0x5534D399),
            outlineColor: const Color(0xAA38BDF8),
            outlineWidth: 1,
          )..setGlobalZIndex(_fogZIndex);
          nextOverlays.add(hexOverlay);
        }
        mergedCount = idx;
        sw.stop();
        mergeMs = sw.elapsedMicroseconds / 1000.0;
      }

      if (_showPassedCells && _renderMode != FogRenderMode.brightHex) {
        final filteredPassed = _passedCells.where(
          (c) => !_unlockedCells.contains(c),
        );
        final passedResult = await compute(
          _runMergeInIsolate,
          _MergeTaskInput(
            filteredPassed.map(HexGrid.cellRingCcw).toList(),
            cullingBounds,
          ),
        );
        for (var i = 0; i < passedResult.outerHoles.length; i++) {
          final ring = passedResult.outerHoles[i];
          final passedOverlay = NPolygonOverlay(
            id: 'fog_passed_$i',
            coords: _toNLatLngs(ring),
            color: const Color(0x881E293B),
            outlineWidth: 0,
          )..setGlobalZIndex((_fogZIndex - 1).clamp(0, 100));
          nextOverlays.add(passedOverlay);
        }
      }

      for (final oldInfo in _fogOverlayInfos) {
        await controller.deleteOverlay(oldInfo);
      }
      _fogOverlayInfos.clear();

      if (nextOverlays.isNotEmpty) {
        await controller.addOverlayAll(nextOverlays);
        for (final overlay in nextOverlays) {
          _fogOverlayInfos.add(overlay.info);
        }
      }

      if (mounted) {
        setState(() {
          _lastMergeMs = mergeMs;
          _lastMergedCellCount = mergedCount;
          _lastOverlayCount = nextOverlays.length;
        });
      }
    } finally {
      _isRendering = false;
    }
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
    setState(() {
      _unlockedCells.add(nextCell);
    });
    await _refreshFogOverlays();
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
    final nextZoom = (_currentZoom + delta).clamp(8.0, 18.0);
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
                  setState(() {
                    _lastTapLog =
                        '롱탭(#9): ${latLng.latitude.toStringAsFixed(5)}, '
                        '${latLng.longitude.toStringAsFixed(5)}';
                  });
                  _addPinAt(latLng, '롱탭 핀');
                },
                onSymbolTapped: (symbol) {
                  setState(() {
                    _lastTapLog = '심볼탭(#9): ${symbol.caption}';
                  });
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
                  color: const Color(0xD90F172A),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.white24),
                ),
                child: Text(
                  _lastTapLog,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, color: Colors.white),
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
                        setState(() {
                          _lastTapLog = '핀 추가됨 (zIndex 50, 안개 위 표시 확인)';
                        });
                      }
                    },
                    child: const Icon(Icons.add_location_alt),
                  ),
                  const SizedBox(height: 8),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: const Color(0xE60F172A),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: Colors.white24),
                    ),
                    child: Column(
                      children: [
                        IconButton(
                          onPressed: () => _zoomBy(1.0),
                          icon: const Icon(Icons.add, size: 20),
                          tooltip: '확대',
                        ),
                        const Divider(height: 1, color: Colors.white24),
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
                        label: Text('걸어서 1칸 해금 (총 ${_unlockedCells.length}칸)'),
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
        color: const Color(0xE60F172A),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white24),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Z${_currentZoom.toStringAsFixed(1)} · '
                  '병합 ${_lastMergeMs.toStringAsFixed(1)}ms · '
                  '$_lastMergedCellCount칸 → 오버레이 $_lastOverlayCount개',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF38BDF8),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '모드: ${_renderMode.label} | zIndex=$_fogZIndex | 스타일: $_customStyleStatus',
                  style: const TextStyle(fontSize: 11, color: Colors.white70),
                  overflow: TextOverflow.ellipsis,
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
        color: const Color(0xE00F172A),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white24),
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
        ],
      ),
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

import 'dart:async';

import '../app_dependencies.dart';
import '../conquest/cell_hierarchy_resolver.dart';
import '../data/database/app_database.dart';
import '../data/models/data_source_mode.dart';
import '../unlock/cell_index.dart';
import '../unlock/model.dart';
import '../unlock/unlock_engine.dart';
import 'demo_location_source.dart';

/// [CellHierarchyResolver]를 해금 엔진의 [CellIndex] 계약에 연결하는 어댑터.
///
/// 추후 `CellHierarchyResolver`가 실제 `H3CellIndex`(`CellIndex` 직접 구현)로 교체되면
/// 별도 래핑 없이 그대로 사용한다.
final class CellHierarchyIndexAdapter implements CellIndex {
  const CellHierarchyIndexAdapter(this._resolver);

  final CellHierarchyResolver _resolver;

  @override
  int cellAt(double lat, double lng, int res) =>
      _resolver.cellAt(lat, lng, res);

  @override
  int parent(int cell, int res) => _resolver.parent(cell, res);

  @override
  ({double lat, double lng}) center(int cell) => _resolver.center(cell);

  @override
  double inradiusM(int cell) {
    final CellHierarchyResolver resolver = _resolver;
    if (resolver is CellIndex) {
      return (resolver as CellIndex).inradiusM(cell);
    }
    // GridCellHierarchyResolver의 상위 비트(40~43)에 인코딩된 해상도를 기준으로 근사 내접원을 계산한다.
    final int encodedRes = (cell >> 40) & 0xF;
    final int res = (encodedRes >= 5 && encodedRes <= 10) ? encodedRes : 10;
    return 50.0 * (1 << (10 - res));
  }
}

/// S10 데모 모드 실행기: 배속 재생([DemoLocationSource]) → [UnlockEngine] →
/// [ConquestService]/[CellRepository]/[SessionRecorder] 전체 흐름을 `DEMO` 격리 상태로 구동한다.
final class DemoExplorationRunner {
  DemoExplorationRunner({
    required this.dependencies,
    this.demoSourceOverride,
    this.initialSpeedMultiplier = 20.0,
    this.onStateChanged,
    this.onLocationUpdated,
    this.onSessionCompleted,
  });

  final AppDependencies dependencies;
  final DemoLocationSource? demoSourceOverride;
  final double initialSpeedMultiplier;
  final void Function()? onStateChanged;
  final void Function(double lat, double lng)? onLocationUpdated;
  final void Function(String? sessionId)? onSessionCompleted;

  late final CellIndex _cellIndex = _resolveCellIndex();
  DemoLocationSource? _source;
  UnlockEngine? _engine;
  StreamSubscription<TraceEvent>? _eventSub;

  Future<void> _writeQueue = Future<void>.value();
  bool _running = false;
  bool _finishing = false;
  bool _disposed = false;

  MotionMode _motionMode = MotionMode.unknown;
  ({double lat, double lng})? _currentLocation;
  final Map<int, ({double lat, double lng})> _pendingByCell =
      <int, ({double lat, double lng})>{};
  int _sessionUnlockedCount = 0;
  int _sessionPassedCount = 0;
  double _walkMeters = 0.0;
  int _walkSteps = 0;
  int _walkDurationMs = 0;
  int _lastTraceMs = 0;

  bool get isRunning => _running;
  bool get isPaused => _source?.isPaused ?? false;
  double get speedMultiplier =>
      _source?.speedMultiplier ?? initialSpeedMultiplier;
  double get progress => _source?.progress ?? 0.0;
  MotionMode get motionMode => _motionMode;
  ({double lat, double lng})? get currentLocation => _currentLocation;
  Set<({double lat, double lng})> get pendingPoints =>
      Set<({double lat, double lng})>.unmodifiable(_pendingByCell.values);
  int get sessionUnlockedCount => _sessionUnlockedCount;
  int get sessionPassedCount => _sessionPassedCount;
  double get walkMeters => _walkMeters;
  int get walkSteps => _walkSteps;
  int get walkDurationMs => _walkDurationMs;

  CellIndex _resolveCellIndex() {
    final CellHierarchyResolver resolver = dependencies.cellResolver;
    if (resolver is CellIndex) {
      return resolver as CellIndex;
    }
    return CellHierarchyIndexAdapter(resolver);
  }

  /// 데모를 시작한다. 실제 GPS 위치 서비스는 자동으로 중지한다(설계 5-9).
  Future<void> start() async {
    if (_disposed || _running) return;
    _running = true;
    _finishing = false;
    _motionMode = MotionMode.unknown;
    _currentLocation = null;
    _pendingByCell.clear();
    _sessionUnlockedCount = 0;
    _sessionPassedCount = 0;
    _walkMeters = 0.0;
    _walkSteps = 0;
    _walkDurationMs = 0;
    _lastTraceMs = 0;

    // 실제 위치 서비스 중지 (테스트 환경 등 채널 미연결 상태는 무시)
    try {
      await dependencies.locationChannel.stopTracking();
    } catch (_) {
      // 데모 모드는 네이티브 위치 채널 없이도 동작해야 한다.
    }

    final Set<int> alreadyUnlocked = await dependencies.cellRepository
        .getAllUnlockedCellIds(DataSourceMode.demo);
    final List<PassedCell> existingPassed = await dependencies.cellRepository
        .getAllPassedCells(DataSourceMode.demo);
    final Set<int> alreadyPassed = existingPassed.map((p) => p.cellId).toSet();

    _engine = UnlockEngine(
      cells: _cellIndex,
      alreadyUnlocked: alreadyUnlocked,
      alreadyPassed: alreadyPassed,
    );

    dependencies.sessionRecorder.start(
      source: DataSourceMode.demo,
      startedAtMs: DateTime.now().millisecondsSinceEpoch,
    );

    final DemoLocationSource source =
        demoSourceOverride ??
        await DemoLocationSource.fromAsset(
          speedMultiplier: initialSpeedMultiplier,
        );
    if (_disposed || !_running) {
      if (demoSourceOverride == null) {
        await source.dispose();
      }
      return;
    }

    _source = source;
    _eventSub = source.events.listen(
      _handleTraceEvent,
      onDone: () {
        if (_running && !_finishing) {
          unawaited(_completeNaturally());
        }
      },
    );
    await source.start();

    // override 소스가 이미 자체 onCompleted를 갖거나 동기 완료된 경우를 대비해 확인
    if (!source.isRunning && _running && !_finishing) {
      unawaited(_completeNaturally());
      return;
    }

    _watchCompletion(source);
    onStateChanged?.call();
  }

  void _watchCompletion(DemoLocationSource source) {
    void listener() {
      if (!source.isRunning &&
          source.progress >= 1.0 &&
          _running &&
          !_finishing) {
        source.progressListenable.removeListener(listener);
        unawaited(_completeNaturally());
      }
    }

    source.progressListenable.addListener(listener);
  }

  Future<void> _completeNaturally() async {
    final String? sessionId = await stopAndFinish(saveSession: true);
    onSessionCompleted?.call(sessionId);
  }

  void _handleTraceEvent(TraceEvent event) {
    final UnlockEngine? engine = _engine;
    if (_disposed || !_running || engine == null) return;

    if (event.tMs > _lastTraceMs) {
      _lastTraceMs = event.tMs;
    }
    final List<UnlockEvent> emitted = engine.add(event);
    _applyUnlockEvents(emitted);

    if (event is LocationSample) {
      _currentLocation = (lat: event.lat, lng: event.lng);
      dependencies.sessionRecorder.onLocation(event);
      onLocationUpdated?.call(event.lat, event.lng);
    }

    onStateChanged?.call();
  }

  void _applyUnlockEvents(List<UnlockEvent> events) {
    for (final UnlockEvent u in events) {
      switch (u) {
        case ModeChanged(:final mode):
          _motionMode = mode;
          dependencies.sessionRecorder.onUnlockEvent(u);
        case WalkProgress(:final meters, :final durationMs, :final steps):
          _walkMeters = meters;
          _walkDurationMs = durationMs;
          _walkSteps = steps;
          dependencies.sessionRecorder.onUnlockEvent(u);
        case CellPending(:final cellRes10):
          final ({double lat, double lng}) center = _cellIndex.center(
            cellRes10,
          );
          _pendingByCell[cellRes10] = center;
        case PendingCleared(:final cellRes10):
          _pendingByCell.remove(cellRes10);
        case CellUnlocked(:final cellRes10):
          _pendingByCell.remove(cellRes10);
          _sessionUnlockedCount++;
          final ({double lat, double lng}) center = _cellIndex.center(
            cellRes10,
          );
          final int nowMs = DateTime.now().millisecondsSinceEpoch;
          _enqueueWrite(
            () => dependencies.conquestService.recordUnlockedCell(
              cellRes10: cellRes10,
              firstAtMs: nowMs,
              source: DataSourceMode.demo,
              centerLat: center.lat,
              centerLng: center.lng,
            ),
          );
        case CellPassed(:final cellRes9):
          _sessionPassedCount++;
          final int nowMs = DateTime.now().millisecondsSinceEpoch;
          _enqueueWrite(
            () => dependencies.cellRepository.recordPassedCell(
              cellId: cellRes9,
              firstAtMs: nowMs,
              source: DataSourceMode.demo,
            ),
          );
      }
    }
  }

  void _enqueueWrite(Future<Object?> Function() task) {
    _writeQueue = _writeQueue.then((_) async {
      try {
        await task();
      } catch (_) {
        // 고속 배속 중 단일 행 기록 오류가 전체 재생을 중단하지 않도록 방어한다.
      }
    });
  }

  void pause() {
    _source?.pause();
    onStateChanged?.call();
  }

  void resume() {
    _source?.resume();
    onStateChanged?.call();
  }

  void setSpeed(double multiplier) {
    _source?.setSpeed(multiplier);
    onStateChanged?.call();
  }

  /// 재생을 멈추고 남은 도보 보류 칸을 확정한 뒤 DB 기록을 마치고 탐험 기록을 저장한다.
  Future<String?> stopAndFinish({bool saveSession = true}) async {
    if (_finishing) return null;
    if (!_running && _engine == null) return null;
    _finishing = true;
    _running = false;

    await _eventSub?.cancel();
    _eventSub = null;
    await _source?.stop();

    final UnlockEngine? engine = _engine;
    if (engine != null && saveSession) {
      final List<UnlockEvent> flushed = engine.finish(_lastTraceMs);
      _applyUnlockEvents(flushed);
    }

    await _writeQueue;
    _pendingByCell.clear();
    _engine = null;

    String? sessionId;
    if (saveSession) {
      sessionId = await dependencies.sessionRecorder.finish(
        endedAtMs: DateTime.now().millisecondsSinceEpoch,
      );
    } else if (dependencies.sessionRecorder.isRecording) {
      await dependencies.sessionRecorder.finish(
        endedAtMs: DateTime.now().millisecondsSinceEpoch,
      );
    }

    _finishing = false;
    onStateChanged?.call();
    return sessionId;
  }

  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    await _eventSub?.cancel();
    _eventSub = null;
    await _source?.stop();
    if (demoSourceOverride == null) {
      await _source?.dispose();
    }
    _source = null;
    _engine = null;
    _pendingByCell.clear();
  }
}

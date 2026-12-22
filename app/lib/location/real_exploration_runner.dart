import 'dart:async';

import '../app_dependencies.dart';
import '../conquest/cell_hierarchy_resolver.dart';
import '../data/database/app_database.dart';
import '../data/models/data_source_mode.dart';
import '../unlock/cell_index.dart';
import '../unlock/model.dart';
import '../unlock/trace_io.dart';
import '../unlock/unlock_engine.dart';
import 'demo_exploration_runner.dart';
import 'location_source.dart';
import 'trace_recorder.dart';

/// S10 실제 탐험 실행기: 네이티브 위치 플러그인([NativeLocationSource]) →
/// [UnlockEngine] → [ConquestService]/[CellRepository]/[TrackPointRepository]/[SessionRecorder]
/// 전체 흐름을 `REAL` 모드로 연결한다.
final class RealExplorationRunner {
  RealExplorationRunner({
    required this.dependencies,
    this.locationSourceOverride,
    this.traceRecorder,
    this.onStateChanged,
    this.onLocationUpdated,
    this.onCellsChanged,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final AppDependencies dependencies;
  final LocationSource? locationSourceOverride;
  final TraceRecorder? traceRecorder;
  final void Function()? onStateChanged;
  final void Function(LocationSample sample)? onLocationUpdated;
  final void Function()? onCellsChanged;
  final DateTime Function() _clock;

  late final CellIndex _cellIndex = _resolveCellIndex();
  LocationSource? _source;
  UnlockEngine? _engine;
  StreamSubscription<TraceEvent>? _eventSub;

  Future<void> _writeQueue = Future<void>.value();
  int _pendingWriteCount = 0;
  bool _running = false;
  bool _finishing = false;
  bool _disposed = false;

  MotionMode _motionMode = MotionMode.unknown;
  LocationSample? _latestLocation;
  final Map<int, ({double lat, double lng})> _pendingByCell =
      <int, ({double lat, double lng})>{};
  int _sessionUnlockedCount = 0;
  int _sessionPassedCount = 0;
  double _walkMeters = 0.0;
  int _walkSteps = 0;
  int _walkDurationMs = 0;
  int _lastTraceMs = 0;

  bool get isRunning => _running;
  MotionMode get motionMode => _motionMode;
  LocationSample? get latestLocation => _latestLocation;
  ({double lat, double lng})? get currentLocation {
    final LocationSample? sample = _latestLocation;
    if (sample == null) return null;
    return (lat: sample.lat, lng: sample.lng);
  }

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

  /// 실제 위치·걸음·활동 추적을 시작하고 해금 엔진과 탐험 기록을 연결한다.
  Future<void> start() async {
    if (_disposed || _running) return;
    _running = true;
    _finishing = false;
    _motionMode = MotionMode.unknown;
    _latestLocation = null;
    _pendingByCell.clear();
    _sessionUnlockedCount = 0;
    _sessionPassedCount = 0;
    _walkMeters = 0.0;
    _walkSteps = 0;
    _walkDurationMs = 0;
    _lastTraceMs = 0;

    final int nowMs = _clock().millisecondsSinceEpoch;
    dependencies.sessionRecorder.start(
      source: DataSourceMode.real,
      startedAtMs: nowMs,
    );

    try {
      await dependencies.trackPointRepository.pruneExpired(nowMs: nowMs);
    } catch (_) {
      // 오래된 원시 위치 정리 실패가 탐험 시작을 막지 않도록 방어한다.
    }

    final Set<int> alreadyUnlocked = await dependencies.cellRepository
        .getAllUnlockedCellIds(DataSourceMode.real);
    final List<PassedCell> existingPassed = await dependencies.cellRepository
        .getAllPassedCells(DataSourceMode.real);
    final Set<int> alreadyPassed = existingPassed.map((p) => p.cellId).toSet();

    if (_disposed || !_running) return;

    _engine = UnlockEngine(
      cells: _cellIndex,
      alreadyUnlocked: alreadyUnlocked,
      alreadyPassed: alreadyPassed,
    );

    final LocationSource source =
        locationSourceOverride ??
        NativeLocationSource(dependencies.locationChannel);
    _source = source;
    _eventSub = source.events.listen(_handleTraceEvent);

    try {
      await source.start();
    } catch (_) {
      _running = false;
      await _eventSub?.cancel();
      _eventSub = null;
      _engine = null;
      if (locationSourceOverride == null) {
        await source.dispose();
      }
      _source = null;
      if (dependencies.sessionRecorder.isRecording) {
        await dependencies.sessionRecorder.finish(
          endedAtMs: _clock().millisecondsSinceEpoch,
        );
      }
      rethrow;
    }

    if (_disposed || !_running) {
      await _eventSub?.cancel();
      _eventSub = null;
      await source.stop();
      if (locationSourceOverride == null) {
        await source.dispose();
      }
      _source = null;
      _engine = null;
      return;
    }

    onStateChanged?.call();
  }

  void _handleTraceEvent(TraceEvent event) {
    final UnlockEngine? engine = _engine;
    if (_disposed || !_running || engine == null) return;

    if (traceRecorder?.isRecording == true) {
      traceRecorder!.recordLine(encodeTraceLine(event));
    }

    if (event.tMs > _lastTraceMs) {
      _lastTraceMs = event.tMs;
    }

    final List<UnlockEvent> emitted = engine.add(event);
    _applyUnlockEvents(emitted);

    if (event is LocationSample) {
      _latestLocation = event;
      dependencies.sessionRecorder.onLocation(event);
      if (!event.isMock) {
        final int recordedAtMs = _clock().millisecondsSinceEpoch;
        _enqueueWrite(
          () => dependencies.trackPointRepository.insertTrackPoint(
            source: DataSourceMode.real,
            recordedAtMs: recordedAtMs,
            lat: event.lat,
            lng: event.lng,
            accuracyM: event.accuracyM,
          ),
        );
      }
      onLocationUpdated?.call(event);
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
          _pendingByCell[cellRes10] = _cellIndex.center(cellRes10);
        case PendingCleared(:final cellRes10):
          _pendingByCell.remove(cellRes10);
        case CellUnlocked(:final cellRes10):
          _pendingByCell.remove(cellRes10);
          _sessionUnlockedCount++;
          final ({double lat, double lng}) center = _cellIndex.center(
            cellRes10,
          );
          final int nowMs = _clock().millisecondsSinceEpoch;
          _enqueueWrite(() async {
            await dependencies.conquestService.recordUnlockedCell(
              cellRes10: cellRes10,
              firstAtMs: nowMs,
              source: DataSourceMode.real,
              centerLat: center.lat,
              centerLng: center.lng,
            );
            onCellsChanged?.call();
          });
        case CellPassed(:final cellRes9):
          _sessionPassedCount++;
          final int nowMs = _clock().millisecondsSinceEpoch;
          _enqueueWrite(() async {
            await dependencies.cellRepository.recordPassedCell(
              cellId: cellRes9,
              firstAtMs: nowMs,
              source: DataSourceMode.real,
            );
            onCellsChanged?.call();
          });
      }
    }
  }

  void _enqueueWrite(Future<void> Function() task) {
    _pendingWriteCount++;
    _writeQueue = _writeQueue.then((_) async {
      try {
        await task();
      } catch (_) {
        // 단일 DB 기록 오류가 실시간 위치 추적 루프를 끊지 않도록 방어한다.
      } finally {
        _pendingWriteCount--;
      }
    });
  }

  /// 위치 추적을 멈추고 남은 도보 보류 칸을 확정한 뒤 DB 기록을 마치고 탐험 기록을 저장한다.
  Future<String?> stopAndFinish({bool saveSession = true}) async {
    if (_finishing) return null;
    if (!_running && _engine == null) return null;
    _finishing = true;
    _running = false;

    try {
      final StreamSubscription<TraceEvent>? sub = _eventSub;
      _eventSub = null;
      if (sub != null) {
        unawaited(sub.cancel());
      }
      final LocationSource? src = _source;
      if (src != null && src.isRunning) {
        unawaited(src.stop().catchError((Object _) {}));
      }

      final UnlockEngine? engine = _engine;
      if (engine != null && saveSession) {
        final List<UnlockEvent> flushed = engine.finish(_lastTraceMs);
        _applyUnlockEvents(flushed);
      }

      if (_pendingWriteCount > 0) {
        await _writeQueue;
      }
      _pendingByCell.clear();
      _engine = null;

      String? sessionId;
      if (saveSession) {
        sessionId = await dependencies.sessionRecorder.finish(
          endedAtMs: _clock().millisecondsSinceEpoch,
        );
      } else if (dependencies.sessionRecorder.isRecording) {
        await dependencies.sessionRecorder.finish(
          endedAtMs: _clock().millisecondsSinceEpoch,
        );
      }

      onStateChanged?.call();
      return sessionId;
    } finally {
      _finishing = false;
    }
  }

  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _running = false;
    await _eventSub?.cancel();
    _eventSub = null;
    try {
      await _source?.stop();
    } catch (_) {
      // 종료 시 채널 오류 무시
    }
    if (locationSourceOverride == null) {
      await _source?.dispose();
    }
    _source = null;
    _engine = null;
    _pendingByCell.clear();
  }
}

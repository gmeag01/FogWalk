import 'dart:async';
import 'dart:math' as math;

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
    this.onAutoStopped,
    this.onVehicleStopPrompt,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  static const Duration stillAutoPauseDuration = Duration(minutes: 30);
  static const Duration pausedAutoStopDuration = Duration(hours: 1);
  static const Duration vehicleStopPromptDuration = Duration(minutes: 25);

  final AppDependencies dependencies;
  final LocationSource? locationSourceOverride;
  final TraceRecorder? traceRecorder;
  final void Function()? onStateChanged;
  final void Function(LocationSample sample)? onLocationUpdated;
  final void Function()? onCellsChanged;
  final void Function(String? sessionId)? onAutoStopped;
  final void Function()? onVehicleStopPrompt;
  final DateTime Function() _clock;

  late final CellIndex _cellIndex = _resolveCellIndex();
  LocationSource? _source;
  UnlockEngine? _engine;
  StreamSubscription<TraceEvent>? _eventSub;

  Future<void> _writeQueue = Future<void>.value();
  int _pendingWriteCount = 0;
  bool _running = false;
  bool _paused = false;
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

  /// 마지막으로 멈추기 전까지의 도보 누적값. 다시 시작하면 엔진이 0부터 센다.
  ({double meters, int durationMs, int steps}) _walkBase = _noWalk;
  static const ({double meters, int durationMs, int steps}) _noWalk = (
    meters: 0,
    durationMs: 0,
    steps: 0,
  );

  /// 엔진이 위치를 받아 마지막으로 확정한 누적값과, 그 뒤 도보를 어림하기 시작한 시각.
  ({double meters, int durationMs, int steps}) _confirmedWalk = _noWalk;
  int _walkSinceMs = 0;

  /// 위치가 끊기면 어림을 멈출 시간. 위치 간격(5초)의 두 배다.
  static const int _maxEstimateMs = 10000;
  int _lastTraceMs = 0;

  Timer? _safeguardTimer;
  DateTime? _stillSince;
  bool _autoPaused = false;
  DateTime? _autoPausedAt;
  DateTime? _vehicleSince;
  bool _vehiclePromptSent = false;

  Timer? _uiTimer;
  int _elapsedActiveMs = 0;
  DateTime? _activeSegmentStart;
  int _rawSteps = 0;

  bool get isRunning => _running;
  bool get isPaused => _running && _paused;
  bool get isAutoPaused => isPaused && _autoPaused;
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

  /// 일시정지 구간을 제외한 실제 경과 시간(ms).
  int get activeElapsedMs {
    final DateTime? segStart = _activeSegmentStart;
    final int runningDelta = (!_paused && _running && segStart != null)
        ? _clock().difference(segStart).inMilliseconds.clamp(0, 1 << 30)
        : 0;
    return _elapsedActiveMs + runningDelta;
  }

  /// 화면 표시용 도보 시간(ms): 엔진 확정값과 실시간 경과 시간 중 큰 값.
  int get displayDurationMs => math.max(_walkDurationMs, activeElapsedMs);

  /// 화면 표시용 걸음 수: 엔진 확정값과 차량 제외 실시간 센서 걸음 수 중 큰 값.
  int get displaySteps => math.max(_walkSteps, _rawSteps);

  /// 화면·알림 표시용 실시간 진행값 (DB 저장용 확정값 `sessionRecorder.progress`와 분리).
  WalkProgress get displayProgress =>
      WalkProgress(_walkMeters, displayDurationMs, displaySteps, _lastTraceMs);

  void _startUiTimer() {
    _stopUiTimer();
    _uiTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!_disposed && _running && !_paused) {
        onStateChanged?.call();
      }
    });
  }

  void _stopUiTimer() {
    _uiTimer?.cancel();
    _uiTimer = null;
  }

  void _freezeElapsed() {
    final DateTime? segStart = _activeSegmentStart;
    if (segStart != null) {
      _elapsedActiveMs += _clock()
          .difference(segStart)
          .inMilliseconds
          .clamp(0, 1 << 30);
      _activeSegmentStart = null;
    }
  }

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
    _paused = false;
    _finishing = false;
    _motionMode = MotionMode.unknown;
    _latestLocation = null;
    _pendingByCell.clear();
    _sessionUnlockedCount = 0;
    _sessionPassedCount = 0;
    _walkMeters = 0.0;
    _walkSteps = 0;
    _walkDurationMs = 0;
    _walkBase = _noWalk;
    _confirmedWalk = _noWalk;
    _lastTraceMs = 0;
    _stillSince = null;
    _autoPaused = false;
    _autoPausedAt = null;
    _vehicleSince = null;
    _vehiclePromptSent = false;
    _stopSafeguardTimer();
    _elapsedActiveMs = 0;
    _activeSegmentStart = null;
    _rawSteps = 0;
    _stopUiTimer();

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

    final UnlockEngine engine = await _createEngine();
    if (_disposed || !_running) return;
    _engine = engine;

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

    _startSafeguardTimer();
    _activeSegmentStart = _clock();
    _startUiTimer();
    onStateChanged?.call();
  }

  void _startSafeguardTimer() {
    _stopSafeguardTimer();
    _safeguardTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      unawaited(checkSafeguards());
    });
  }

  void _stopSafeguardTimer() {
    _safeguardTimer?.cancel();
    _safeguardTimer = null;
  }

  /// `탐험 OFF` 미실행 안전장치를 점검한다.
  ///
  /// - `still` 30분 지속 -> 자동 `pause()`
  /// - 자동 `pause()` 후 1시간 추가 무응답 -> 자동 저장·종료(`stopAndFinish`)
  /// - `vehicle` 25분 지속 -> 탐험 끝내기 유도 알림 콜백(`onVehicleStopPrompt`)
  Future<void> checkSafeguards() async {
    if (_disposed || !_running || _finishing) return;
    final DateTime now = _clock();

    if (_paused) {
      final DateTime? pausedAt = _autoPausedAt;
      if (_autoPaused &&
          pausedAt != null &&
          now.difference(pausedAt) >= pausedAutoStopDuration) {
        final String? sessionId = await stopAndFinish(saveSession: true);
        onAutoStopped?.call(sessionId);
      }
      return;
    }

    final DateTime? stillSince = _stillSince;
    if (_motionMode == MotionMode.still &&
        stillSince != null &&
        now.difference(stillSince) >= stillAutoPauseDuration) {
      _pauseInternal(auto: true);
      return;
    }

    final DateTime? vehicleSince = _vehicleSince;
    if (_motionMode == MotionMode.vehicle &&
        !_vehiclePromptSent &&
        vehicleSince != null &&
        now.difference(vehicleSince) >= vehicleStopPromptDuration) {
      _vehiclePromptSent = true;
      onVehicleStopPrompt?.call();
    }
  }

  Future<UnlockEngine> _createEngine() async {
    final Set<int> alreadyUnlocked = await dependencies.cellRepository
        .getAllUnlockedCellIds(DataSourceMode.real);
    final List<PassedCell> existingPassed = await dependencies.cellRepository
        .getAllPassedCells(DataSourceMode.real);
    return UnlockEngine(
      cells: _cellIndex,
      alreadyUnlocked: alreadyUnlocked,
      alreadyPassed: existingPassed.map((p) => p.cellId).toSet(),
    );
  }

  /// 기록을 잠시 멈춘다. 여기까지 걸은 칸은 탐험을 끝낼 때처럼 확정한다.
  void pause() => _pauseInternal(auto: false);

  void _pauseInternal({required bool auto}) {
    final UnlockEngine? engine = _engine;
    if (!_running || _paused || engine == null) return;
    _paused = true;
    _autoPaused = auto;
    _autoPausedAt = auto ? _clock() : null;
    _stillSince = null;
    _vehicleSince = null;
    _freezeElapsed();
    _stopUiTimer();
    _engine = null;
    _applyUnlockEvents(<UnlockEvent>[
      ...engine.finish(_lastTraceMs),
      ModeChanged(MotionMode.unknown, _lastTraceMs),
    ]);
    _rebaseWalk();
    onStateChanged?.call();
  }

  /// 멈춘 기록을 잇는다. 엔진을 새로 만들어 멈춘 동안의 이동이 도보로 이어지지 않게 한다.
  Future<void> resume() async {
    if (!isPaused) return;
    await _writeQueue;
    final UnlockEngine engine = await _createEngine();
    if (_disposed || !isPaused) return;
    _paused = false;
    _autoPaused = false;
    _autoPausedAt = null;
    _stillSince = null;
    _vehicleSince = null;
    _vehiclePromptSent = false;
    _engine = engine;
    _activeSegmentStart = _clock();
    _startUiTimer();
    onStateChanged?.call();
  }

  /// 엔진이 0부터 다시 세도 지금까지 걸은 값 위에 이어지게 한다.
  void _rebaseWalk() {
    _walkBase = _confirmedWalk = (
      meters: _walkMeters,
      durationMs: _walkDurationMs,
      steps: _walkSteps,
    );
  }

  /// 위치는 5초에 한 번쯤 온다. 그 사이의 시간과 거리는 걸음이 올 때마다 평균 속도로 어림한다.
  void _estimateWalk(StepSample step) {
    final ({double meters, int durationMs, int steps}) confirmed =
        _confirmedWalk;
    final int elapsedMs = (step.tMs - _walkSinceMs).clamp(0, _maxEstimateMs);
    final double metersPerMs = confirmed.durationMs == 0
        ? 0
        : confirmed.meters / confirmed.durationMs;
    _showWalk(
      confirmed.meters + metersPerMs * elapsedMs,
      confirmed.durationMs + elapsedMs,
      _walkSteps + step.count,
      step.tMs,
    );
  }

  /// 어림값이 조금 앞섰더라도 화면의 숫자가 뒤로 가지 않게 한다.
  void _showWalk(double meters, int durationMs, int steps, int tMs) {
    _walkMeters = math.max(_walkMeters, meters);
    _walkDurationMs = math.max(_walkDurationMs, durationMs);
    _walkSteps = math.max(_walkSteps, steps);
    dependencies.sessionRecorder.onUnlockEvent(
      WalkProgress(_walkMeters, _walkDurationMs, _walkSteps, tMs),
    );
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

    if (event is StepSample && _motionMode != MotionMode.vehicle) {
      _rawSteps += event.count;
    }
    if (event is StepSample && _motionMode == MotionMode.walking) {
      _estimateWalk(event);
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
          _walkSinceMs = u.tMs;
          if (mode == MotionMode.still) {
            _stillSince ??= _clock();
          } else {
            _stillSince = null;
          }
          if (mode == MotionMode.vehicle) {
            _vehicleSince ??= _clock();
          } else {
            _vehicleSince = null;
            _vehiclePromptSent = false;
          }
          dependencies.sessionRecorder.onUnlockEvent(u);
        case WalkProgress(:final meters, :final durationMs, :final steps):
          // 시각이 거꾸로 가면 엔진이 스스로 초기화돼 누적값이 줄어든다
          if (_walkBase.durationMs + durationMs < _confirmedWalk.durationMs) {
            _rebaseWalk();
          }
          _confirmedWalk = (
            meters: _walkBase.meters + meters,
            durationMs: _walkBase.durationMs + durationMs,
            steps: _walkBase.steps + steps,
          );
          _walkSinceMs = u.tMs;
          _showWalk(
            _confirmedWalk.meters,
            _confirmedWalk.durationMs,
            _confirmedWalk.steps,
            u.tMs,
          );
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
    _autoPaused = false;
    _autoPausedAt = null;
    _stillSince = null;
    _vehicleSince = null;
    _stopSafeguardTimer();
    _freezeElapsed();
    _stopUiTimer();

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
    _stopSafeguardTimer();
    _freezeElapsed();
    _stopUiTimer();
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

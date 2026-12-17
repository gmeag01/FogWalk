/// 해금 엔진으로 들어오는 입력 이벤트의 공통 기반 타입이다.
sealed class TraceEvent {
  const TraceEvent();

  /// `elapsedRealtimeNanos` 기반 밀리초 타임스탬프.
  int get tMs;
}

/// 위치 샘플 이벤트.
final class LocationSample extends TraceEvent {
  const LocationSample({
    required this.tMs,
    required this.lat,
    required this.lng,
    required this.accuracyM,
    this.isMock = false,
  });

  @override
  final int tMs;
  final double lat;
  final double lng;
  final double accuracyM;
  final bool isMock;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is LocationSample &&
          runtimeType == other.runtimeType &&
          tMs == other.tMs &&
          lat == other.lat &&
          lng == other.lng &&
          accuracyM == other.accuracyM &&
          isMock == other.isMock;

  @override
  int get hashCode => Object.hash(tMs, lat, lng, accuracyM, isMock);

  @override
  String toString() =>
      'LocationSample(tMs: $tMs, lat: $lat, lng: $lng, accuracyM: $accuracyM, isMock: $isMock)';
}

/// 걸음 수 샘플 이벤트.
final class StepSample extends TraceEvent {
  const StepSample({required this.tMs, required this.count});

  @override
  final int tMs;
  final int count;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is StepSample &&
          runtimeType == other.runtimeType &&
          tMs == other.tMs &&
          count == other.count;

  @override
  int get hashCode => Object.hash(tMs, count);

  @override
  String toString() => 'StepSample(tMs: $tMs, count: $count)';
}

/// 기기 활동 인식 결과 종류.
enum ActivityKind { walking, onFoot, running, inVehicle, onBicycle, still }

/// 활동 인식 이벤트.
final class ActivitySample extends TraceEvent {
  const ActivitySample({required this.tMs, required this.kind});

  @override
  final int tMs;
  final ActivityKind kind;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ActivitySample &&
          runtimeType == other.runtimeType &&
          tMs == other.tMs &&
          kind == other.kind;

  @override
  int get hashCode => Object.hash(tMs, kind);

  @override
  String toString() => 'ActivitySample(tMs: $tMs, kind: $kind)';
}

/// 엔진이 판정하는 이동 상태.
enum MotionMode { unknown, walking, vehicle, still }

/// 해금 엔진이 내보내는 출력 이벤트의 공통 기반 타입이다.
sealed class UnlockEvent {
  const UnlockEvent();

  /// 이벤트 발생 시각(밀리초).
  int get tMs;
}

/// 도보로 해금이 확정된 H3 res 10 칸.
final class CellUnlocked extends UnlockEvent {
  const CellUnlocked(this.cellRes10, this.tMs);

  final int cellRes10;

  @override
  final int tMs;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CellUnlocked &&
          runtimeType == other.runtimeType &&
          cellRes10 == other.cellRes10 &&
          tMs == other.tMs;

  @override
  int get hashCode => Object.hash(cellRes10, tMs);

  @override
  String toString() => 'CellUnlocked($cellRes10, $tMs)';
}

/// 차량 등으로 지나친 H3 res 9 칸.
final class CellPassed extends UnlockEvent {
  const CellPassed(this.cellRes9, this.tMs);

  final int cellRes9;

  @override
  final int tMs;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CellPassed &&
          runtimeType == other.runtimeType &&
          cellRes9 == other.cellRes9 &&
          tMs == other.tMs;

  @override
  int get hashCode => Object.hash(cellRes9, tMs);

  @override
  String toString() => 'CellPassed($cellRes9, $tMs)';
}

/// 해금 확정을 기다리기 시작한 칸("확인 중" 표시용).
final class CellPending extends UnlockEvent {
  const CellPending(this.cellRes10, this.tMs);

  final int cellRes10;

  @override
  final int tMs;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CellPending &&
          runtimeType == other.runtimeType &&
          cellRes10 == other.cellRes10 &&
          tMs == other.tMs;

  @override
  int get hashCode => Object.hash(cellRes10, tMs);

  @override
  String toString() => 'CellPending($cellRes10, $tMs)';
}

/// 보류 상태가 해금 없이 종료된 칸("확인 중" 제거용).
final class PendingCleared extends UnlockEvent {
  const PendingCleared(this.cellRes10, this.tMs);

  final int cellRes10;

  @override
  final int tMs;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PendingCleared &&
          runtimeType == other.runtimeType &&
          cellRes10 == other.cellRes10 &&
          tMs == other.tMs;

  @override
  int get hashCode => Object.hash(cellRes10, tMs);

  @override
  String toString() => 'PendingCleared($cellRes10, $tMs)';
}

/// 이동 상태가 변경되었음을 알리는 이벤트.
final class ModeChanged extends UnlockEvent {
  const ModeChanged(this.mode, this.tMs);

  final MotionMode mode;

  @override
  final int tMs;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ModeChanged &&
          runtimeType == other.runtimeType &&
          mode == other.mode &&
          tMs == other.tMs;

  @override
  int get hashCode => Object.hash(mode, tMs);

  @override
  String toString() => 'ModeChanged($mode, $tMs)';
}

/// 도보로 인정된 구간의 누적 진행량.
final class WalkProgress extends UnlockEvent {
  const WalkProgress(this.meters, this.durationMs, this.steps, this.tMs);

  final double meters;
  final int durationMs;
  final int steps;

  @override
  final int tMs;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is WalkProgress &&
          runtimeType == other.runtimeType &&
          meters == other.meters &&
          durationMs == other.durationMs &&
          steps == other.steps &&
          tMs == other.tMs;

  @override
  int get hashCode => Object.hash(meters, durationMs, steps, tMs);

  @override
  String toString() =>
      'WalkProgress(meters: $meters, durationMs: $durationMs, steps: $steps, tMs: $tMs)';
}

import 'dart:math' as math;

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../conquest/conquest_asset_db.dart';
import '../data/database/app_database.dart';
import '../data/models/data_source_mode.dart';
import '../data/repositories/cell_repository.dart';
import '../data/repositories/session_repository.dart';
import '../unlock/geo.dart';
import '../unlock/model.dart';

typedef LatLng = ({double lat, double lng});

/// SES-1·2: 탐험 ON부터 OFF까지 엔진 출력과 도보 위치를 모아 탐험 기록 한 건으로 저장한다.
///
/// 새 칸·핀 수와 행정동별 정복률 증가폭은 탐험 시간 안에 처음 저장된 행으로 센다.
/// 그래서 칸과 핀을 저장하는 쪽(ConquestService, PinService)과 따로 연결하지 않아도 된다.
class SessionRecorder {
  SessionRecorder({
    required AppDatabase database,
    required SessionRepository sessionRepository,
    required ConquestAssetDb conquestAssetDb,
  }) : _db = database,
       _sessions = sessionRepository,
       _assetDb = conquestAssetDb;

  /// 경로 단순화 허용 오차(SES-2).
  static const double routeToleranceM = 5.0;

  /// 실시간 도보 중 이 거리를 넘게 점프하면 새 경로 구간으로 끊는다.
  static const double routeSegmentBreakM = 150.0;

  /// 저장 시 단일 도보 구간 내 꼭짓점 간 최대 간격(m).
  /// 실제 긴 직선 도보는 이 간격 안에 들어오도록 보강해 차량 점프와 구분한다.
  static const double savedRouteMaxSpacingM = 120.0;

  /// 저장된 경로 복원 시 인접 두 점 사이가 이 거리를 넘으면 선을 끊어 그린다.
  static const double savedRouteBreakM = 200.0;

  final AppDatabase _db;
  final SessionRepository _sessions;
  final ConquestAssetDb _assetDb;

  String? _id;
  DataSourceMode _source = DataSourceMode.real;
  int _startedAtMs = 0;
  bool _walking = false;
  bool _startNewSegment = true;
  WalkProgress? _progress;
  final List<List<LatLng>> _routeSegments = <List<LatLng>>[];

  bool get isRecording => _id != null;

  /// 지금 탐험의 도보 누적값과 경로. 지도 화면이 그대로 보여 준다.
  WalkProgress? get progress => _progress;
  List<List<LatLng>> get routeSegments => List<List<LatLng>>.unmodifiable(
    _routeSegments.map(List<LatLng>.unmodifiable),
  );
  List<LatLng> get route => List<LatLng>.unmodifiable(
    _routeSegments.expand((List<LatLng> segment) => segment),
  );

  /// 탐험 ON. [startedAtMs]는 벽시계 epoch 밀리초다.
  void start({required DataSourceMode source, required int startedAtMs}) {
    _id = const Uuid().v4();
    _source = source;
    _startedAtMs = startedAtMs;
    _walking = false;
    _startNewSegment = true;
    _progress = null;
    _routeSegments.clear();
  }

  /// 해금 엔진 출력. 도보 상태와 누적 진행량만 쓴다.
  void onUnlockEvent(UnlockEvent event) {
    switch (event) {
      case ModeChanged(:final mode):
        _walking = mode == MotionMode.walking;
        if (!_walking) {
          _startNewSegment = true;
        }
      // shortcut: 엔진을 탐험마다 새로 만든다고 보고 마지막 누적값을 그대로 쓴다. 엔진을 재사용하면 시작값을 빼야 한다
      case WalkProgress():
        _progress = event;
      default:
    }
  }

  /// 위치 입력. 도보 상태일 때만 경로에 넣으며, 구간 전환이나 큰 점프 시 새 세그먼트로 나눈다.
  void onLocation(LocationSample sample) {
    if (!isRecording || !_walking || sample.isMock) return;
    final LatLng point = (lat: sample.lat, lng: sample.lng);
    if (_startNewSegment || _routeSegments.isEmpty) {
      _routeSegments.add(<LatLng>[point]);
      _startNewSegment = false;
      return;
    }
    final List<LatLng> current = _routeSegments.last;
    final LatLng prev = current.last;
    if (distanceM(prev.lat, prev.lng, point.lat, point.lng) >
        routeSegmentBreakM) {
      _routeSegments.add(<LatLng>[point]);
      return;
    }
    current.add(point);
  }

  /// 탐험 OFF. 기록을 저장하고 id를 돌려준다. 기록 중이 아니면 null.
  Future<String?> finish({required int endedAtMs}) async {
    final String? id = _id;
    if (id == null) return null;
    _id = null;

    try {
      final String source = _source.dbValue;
      final List<VisitedCell> newCells = await _sessions
          .getCellsFirstVisitedBetween(
            source: source,
            fromMs: _startedAtMs,
            toMs: endedAtMs,
          );
      final int pinCount = await _db.pins
          .count(
            where: (t) =>
                t.source.equals(source) &
                t.deleted.equals(false) &
                t.createdAt.isBetweenValues(_startedAtMs, endedAtMs),
          )
          .getSingle();

      final Map<String, int> unlockedByDong = await CellRepository(_db)
          .countReachableUnlockedByDong(_source);

      final WalkProgress? p = _progress;
      await _db.transaction(() async {
        await _sessions.upsertSession(
          id: id,
          source: _source,
          startedAtMs: _startedAtMs,
          endedAtMs: endedAtMs,
          walkDistanceM: p?.meters ?? 0,
          walkDurationS: ((p?.durationMs ?? 0) / 1000).round(),
          steps: p?.steps ?? 0,
          newCells: newCells.length,
          dongGains: _dongGains(newCells, unlockedByDong),
          pinCount: pinCount,
        );
        await _sessions.saveSessionRoute(
          sessionId: id,
          points: simplifyRouteSegments(_routeSegments, routeToleranceM),
        );
      });
    } catch (_) {
      _id = id; // 탐험 OFF를 다시 누르면 같은 기록으로 저장한다
      rethrow;
    }
    _routeSegments.clear();
    _startNewSegment = true;
    return id;
  }

  /// 행정동 코드 → 이번 탐험에서 늘어난 정복률(퍼센트포인트, 소수 첫째 자리).
  ///
  /// 정복률 화면처럼 100%에서 막아야 증가폭이 화면의 앞뒤 차이와 맞는다.
  Map<String, double> _dongGains(
    List<VisitedCell> cells,
    Map<String, int> unlockedByDong,
  ) {
    final Map<String, int> counts = <String, int>{};
    for (final VisitedCell c in cells) {
      final String? dong = c.dongCode;
      if (c.reachable && dong != null) counts[dong] = (counts[dong] ?? 0) + 1;
    }
    final Map<String, double> gains = <String, double>{};
    for (final MapEntry(:key, :value) in counts.entries) {
      final int total = _assetDb.getDong(key)?.reachableCells ?? 0;
      if (total <= 0) continue;
      final int after = unlockedByDong[key] ?? value;
      final int gained =
          math.min(after, total) - math.min(after - value, total);
      gains[key] = (gained * 1000 / total).round() / 10;
    }
    return gains;
  }
}

/// Douglas-Peucker로 경로를 [toleranceM] 안에서 단순화한다. 양 끝점은 남긴다.
List<LatLng> simplifyRoute(List<LatLng> points, double toleranceM) {
  if (points.length < 3) return List<LatLng>.of(points);
  // 탐험 하나는 수 km 안이라 평면 근사로 충분하다
  final double mPerLat = 110540;
  final double mPerLng = 111320 * math.cos(points.first.lat * math.pi / 180);
  final List<bool> keep = List<bool>.filled(points.length, false)
    ..first = true
    ..last = true;
  final List<(int, int)> stack = <(int, int)>[(0, points.length - 1)];
  while (stack.isNotEmpty) {
    final (int a, int b) = stack.removeLast();
    final double ax = points[a].lng * mPerLng, ay = points[a].lat * mPerLat;
    final double dx = points[b].lng * mPerLng - ax;
    final double dy = points[b].lat * mPerLat - ay;
    final double len2 = dx * dx + dy * dy;
    double maxD = -1;
    int maxI = -1;
    for (int i = a + 1; i < b; i++) {
      final double px = points[i].lng * mPerLng - ax;
      final double py = points[i].lat * mPerLat - ay;
      final double t = len2 == 0
          ? 0
          : ((px * dx + py * dy) / len2).clamp(0.0, 1.0);
      final double d = math.sqrt(
        math.pow(px - t * dx, 2) + math.pow(py - t * dy, 2),
      );
      if (d > maxD) {
        maxD = d;
        maxI = i;
      }
    }
    if (maxD > toleranceM) {
      keep[maxI] = true;
      stack
        ..add((a, maxI))
        ..add((maxI, b));
    }
  }
  return <LatLng>[
    for (int i = 0; i < points.length; i++)
      if (keep[i]) points[i],
  ];
}

/// 인접한 두 점 사이가 [maxGapM]를 넘는 지점에서 경로를 여러 구간으로 분리한다.
List<List<LatLng>> splitRouteSegments(
  List<LatLng> route, {
  double maxGapM = SessionRecorder.savedRouteBreakM,
}) {
  if (route.isEmpty) return const <List<LatLng>>[];
  final List<List<LatLng>> segments = <List<LatLng>>[
    <LatLng>[route.first],
  ];
  for (int i = 1; i < route.length; i++) {
    final LatLng prev = route[i - 1];
    final LatLng next = route[i];
    if (distanceM(prev.lat, prev.lng, next.lat, next.lng) > maxGapM) {
      segments.add(<LatLng>[next]);
    } else {
      segments.last.add(next);
    }
  }
  return segments;
}

/// 구간별로 경로를 단순화하고, 같은 도보 구간 안의 긴 직선은 [maxSpacingM] 간격으로 보강한다.
List<LatLng> simplifyRouteSegments(
  List<List<LatLng>> segments,
  double toleranceM, {
  double maxSpacingM = SessionRecorder.savedRouteMaxSpacingM,
}) {
  final List<LatLng> flattened = <LatLng>[];
  for (final List<LatLng> segment in segments) {
    final List<LatLng> simplified = simplifyRoute(segment, toleranceM);
    if (simplified.isEmpty) continue;
    flattened.add(simplified.first);
    for (int i = 1; i < simplified.length; i++) {
      final LatLng prev = simplified[i - 1];
      final LatLng next = simplified[i];
      if (distanceM(prev.lat, prev.lng, next.lat, next.lng) > maxSpacingM) {
        flattened.addAll(
          interpolate(prev.lat, prev.lng, next.lat, next.lng, maxSpacingM),
        );
      } else {
        flattened.add(next);
      }
    }
  }
  return flattened;
}

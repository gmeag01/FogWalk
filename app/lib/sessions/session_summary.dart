import 'dart:math' as math;

import '../conquest/conquest_asset_db.dart';
import '../conquest/conquest_models.dart';
import '../data/database/app_database.dart';
import '../data/repositories/session_repository.dart';
import '../unlock/geo.dart';
import 'session_recorder.dart';

/// 요약 화면과 공유 카드가 함께 쓰는 탐험 기록 한 건(SES-3·4·7).
final class SessionSummary {
  const SessionSummary({
    required this.session,
    required this.route,
    required this.newCells,
    this.dongCode,
    this.dongName,
    this.dongGain,
    this.cellsInOtherDongs = false,
  });

  final ExplorationSession session;
  final List<LatLng> route;

  /// 이번 탐험에서 새로 연 칸의 중심 좌표.
  final List<LatLng> newCells;

  final String? dongCode;

  /// 대표 행정동 이름과 그 동의 정복률 증가폭(퍼센트포인트).
  final String? dongName;
  final double? dongGain;

  /// 대표 행정동 밖에서도 새 칸을 열었는지.
  final bool cellsInOtherDongs;

  /// "교동에서", 여러 동이면 "교동 등에서". 새 칸 수는 전체 합계라 한 동의 것으로 쓰지 않는다.
  String? get place =>
      dongName == null ? null : '$dongName${cellsInOtherDongs ? ' 등' : ''}에서';

  static Future<SessionSummary?> load(
    String sessionId, {
    required SessionRepository sessions,
    required ConquestAssetDb assetDb,
  }) async {
    final ExplorationSessionWithRoute? data = await sessions
        .getSessionWithRoute(sessionId);
    if (data == null) return null;
    final ExplorationSession s = data.session;
    final List<LatLng> route = data.routePoints;
    final List<VisitedCell> cells = await sessions.getCellsFirstVisitedBetween(
      source: s.source,
      fromMs: s.startedAt,
      toMs: s.endedAt ?? s.startedAt,
    );
    final MapEntry<String, double>? top = topDongGain(s);
    // 새로 연 칸이 없는 탐험은 경로 가운데 지점의 동을 대표로 쓴다
    final LatLng? middle = route.isEmpty ? null : route[route.length ~/ 2];
    final DongInfo? dong = top != null
        ? assetDb.getDong(top.key)
        : middle == null
        ? null
        : assetDb.findDongForPoint(lat: middle.lat, lng: middle.lng);
    return SessionSummary(
      session: s,
      route: route,
      newCells: <LatLng>[
        for (final VisitedCell c in cells) (lat: c.centerLat, lng: c.centerLng),
      ],
      dongCode: dong?.dongCode,
      dongName: dong?.name,
      dongGain: top?.value,
      cellsInOtherDongs: cells.any(
        (VisitedCell c) => c.dongCode != dong?.dongCode,
      ),
    );
  }
}

/// 탐험을 마쳤을 때 대표 행정동의 정복률(%). 지난 기록을 다시 열어도 그때 값을 보여 준다.
Future<double?> dongRateAtEnd(
  SessionSummary summary, {
  required SessionRepository sessions,
  required ConquestAssetDb assetDb,
}) async {
  final String? code = summary.dongCode;
  final int total = code == null
      ? 0
      : assetDb.getDong(code)?.reachableCells ?? 0;
  if (total <= 0) return null;
  final ExplorationSession s = summary.session;
  final List<VisitedCell> cells = await sessions.getCellsFirstVisitedBetween(
    source: s.source,
    fromMs: 0,
    toMs: s.endedAt ?? s.startedAt,
  );
  final int unlocked = cells
      .where((VisitedCell c) => c.reachable && c.dongCode == code)
      .length;
  return math.min(unlocked, total) * 100 / total;
}

/// 정복률이 가장 많이 오른 행정동. 새로 연 칸이 없으면 null.
MapEntry<String, double>? topDongGain(ExplorationSession session) {
  MapEntry<String, double>? top;
  for (final MapEntry<String, double> e in SessionRepository.decodeDongGains(
    session.dongGains,
  ).entries) {
    if (top == null || e.value > top.value) top = e;
  }
  return top;
}

/// 공유 카드에 그릴 경로와 새 칸.
typedef SharedShape = ({List<LatLng> route, List<LatLng> newCells});

/// SES-5: 시작점이나 끝점에서 [radiusM] 안에 있는 앞뒤 경로를 잘라 낸다.
///
/// 되돌아오는 길은 200m를 걸어도 집 앞일 수 있어서, 걸은 거리가 아니라 직선거리로 자른다.
/// 경로가 남으면 그 양 끝을 잇는 새 칸도 집 위치를 드러내므로 같이 뺀다.
SharedShape trimForSharing(
  List<LatLng> route,
  List<LatLng> newCells, {
  double radiusM = 200,
}) {
  if (route.length < 2) return (route: const <LatLng>[], newCells: newCells);
  bool isFar(LatLng p) =>
      distanceM(p.lat, p.lng, route.first.lat, route.first.lng) >= radiusM &&
      distanceM(p.lat, p.lng, route.last.lat, route.last.lng) >= radiusM;

  // 단순화한 경로는 점 사이가 수백 m일 수 있어 촘촘히 나눈 뒤 자른다
  final List<LatLng> dense = <LatLng>[
    route.first,
    for (int i = 1; i < route.length; i++)
      ...interpolate(
        route[i - 1].lat,
        route[i - 1].lng,
        route[i].lat,
        route[i].lng,
        5,
      ),
  ];
  final int from = dense.indexWhere(isFar);
  final int to = dense.lastIndexWhere(isFar);
  if (from == to) return (route: const <LatLng>[], newCells: newCells);
  return (
    route: dense.sublist(from, to + 1),
    newCells: newCells.where(isFar).toList(),
  );
}

String formatKm(double meters) => '${(meters / 1000).toStringAsFixed(2)} km';

String formatWalkTime(int seconds) {
  final int minutes = (seconds / 60).round();
  if (minutes < 60) return '$minutes분';
  return '${minutes ~/ 60}시간 ${minutes % 60}분';
}

/// 1458 → 24:18, 한 시간을 넘으면 1:24:18
String formatClock(int seconds) {
  String two(int n) => n.toString().padLeft(2, '0');
  final int h = seconds ~/ 3600;
  final int m = seconds ~/ 60 % 60;
  return h == 0
      ? '$m:${two(seconds % 60)}'
      : '$h:${two(m)}:${two(seconds % 60)}';
}

/// 1682 → 1,682
String formatCount(int n) =>
    n.toString().replaceAll(RegExp(r'\B(?=(\d{3})+$)'), ',');

String formatDate(int epochMs) {
  final DateTime d = DateTime.fromMillisecondsSinceEpoch(epochMs);
  return '${d.month}월 ${d.day}일';
}

const String _weekdays = '월화수목금토일';

/// 목요일이면 '목'.
String formatWeekday(DateTime d) => _weekdays[d.weekday - 1];

/// 오후 3:12
String formatTime(int epochMs) {
  final DateTime d = DateTime.fromMillisecondsSinceEpoch(epochMs);
  final int hour = d.hour % 12 == 0 ? 12 : d.hour % 12;
  return '${d.hour < 12 ? '오전' : '오후'} $hour:${d.minute.toString().padLeft(2, '0')}';
}

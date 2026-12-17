import 'dart:convert';

import 'model.dart';

String _activityToWire(ActivityKind kind) => switch (kind) {
  ActivityKind.walking => 'WALKING',
  ActivityKind.onFoot => 'ON_FOOT',
  ActivityKind.running => 'RUNNING',
  ActivityKind.inVehicle => 'IN_VEHICLE',
  ActivityKind.onBicycle => 'ON_BICYCLE',
  ActivityKind.still => 'STILL',
};

ActivityKind _activityFromWire(String raw) => switch (raw) {
  'WALKING' => ActivityKind.walking,
  'ON_FOOT' => ActivityKind.onFoot,
  'RUNNING' => ActivityKind.running,
  'IN_VEHICLE' => ActivityKind.inVehicle,
  'ON_BICYCLE' => ActivityKind.onBicycle,
  'STILL' => ActivityKind.still,
  _ => throw FormatException('알 수 없는 활동 종류: $raw'),
};

/// [TraceEvent]를 JSONL 한 줄 문자열로 직렬화한다.
String encodeTraceLine(TraceEvent e) {
  final map = switch (e) {
    LocationSample() => <String, Object?>{
      'type': 'loc',
      't': e.tMs,
      'lat': e.lat,
      'lng': e.lng,
      'acc': e.accuracyM,
      'mock': e.isMock,
    },
    StepSample() => <String, Object?>{'type': 'step', 't': e.tMs, 'n': e.count},
    ActivitySample() => <String, Object?>{
      'type': 'act',
      't': e.tMs,
      'kind': _activityToWire(e.kind),
    },
  };
  return jsonEncode(map);
}

int _requireInt(Map<String, dynamic> map, String key) {
  final v = map[key];
  if (v is int) return v;
  throw FormatException('정수 필드 누락 또는 형식 오류: $key');
}

double _requireDouble(Map<String, dynamic> map, String key) {
  final v = map[key];
  if (v is num) return v.toDouble();
  throw FormatException('실수 필드 누락 또는 형식 오류: $key');
}

/// JSONL 한 줄을 파싱해 [TraceEvent]를 반환한다.
TraceEvent decodeTraceLine(String line) {
  final decoded = jsonDecode(line);
  if (decoded is! Map<String, dynamic>) {
    throw const FormatException('JSON 객체가 아닙니다');
  }
  final type = decoded['type'];
  final tMs = _requireInt(decoded, 't');
  return switch (type) {
    'loc' => LocationSample(
      tMs: tMs,
      lat: _requireDouble(decoded, 'lat'),
      lng: _requireDouble(decoded, 'lng'),
      accuracyM: _requireDouble(decoded, 'acc'),
      isMock: decoded['mock'] is bool ? decoded['mock'] as bool : false,
    ),
    'step' => StepSample(tMs: tMs, count: _requireInt(decoded, 'n')),
    'act' => () {
      final kind = decoded['kind'];
      if (kind is! String) {
        throw const FormatException('활동 kind 필드가 문자열이 아닙니다');
      }
      return ActivitySample(tMs: tMs, kind: _activityFromWire(kind));
    }(),
    _ => throw FormatException('알 수 없는 이벤트 type: $type'),
  };
}

/// 여러 줄의 JSONL 문자열을 파싱해 [TraceEvent] 목록을 반환한다. 빈 줄은 무시한다.
List<TraceEvent> decodeTrace(String jsonl) {
  final result = <TraceEvent>[];
  for (final rawLine in const LineSplitter().convert(jsonl)) {
    final line = rawLine.trim();
    if (line.isEmpty) continue;
    result.add(decodeTraceLine(line));
  }
  return result;
}

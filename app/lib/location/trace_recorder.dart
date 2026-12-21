import 'dart:async';
import 'dart:io';

/// 필드 테스트 중 `fog/trace` JSONL 이벤트를 파일로 저장하는 선택적 기록기.
class TraceRecorder {
  IOSink? _sink;
  File? _outputFile;
  int _recordedLines = 0;

  /// 현재 JSONL 파일 기록이 활성화되어 있는지 여부.
  bool get isRecording => _sink != null;

  /// 현재 또는 마지막으로 기록한 출력 파일.
  File? get outputFile => _outputFile;

  /// 현재 세션에서 기록한 JSONL 줄 수.
  int get recordedLines => _recordedLines;

  /// [file]에 JSONL 기록을 시작한다.
  Future<void> start(File file) async {
    await stop();
    await file.parent.create(recursive: true);
    _outputFile = file;
    _recordedLines = 0;
    _sink = file.openWrite(mode: FileMode.writeOnlyAppend);
  }

  /// 기록이 켜져 있을 때만 JSONL 한 줄을 파일에 추가한다.
  void recordLine(String jsonLine) {
    final sink = _sink;
    if (sink == null) return;
    final trimmed = jsonLine.trim();
    if (trimmed.isEmpty) return;
    sink.writeln(trimmed);
    _recordedLines++;
  }

  /// 기록을 종료하고 파일을 플러시·닫는다.
  Future<void> stop() async {
    final sink = _sink;
    _sink = null;
    if (sink != null) {
      await sink.flush();
      await sink.close();
    }
  }
}

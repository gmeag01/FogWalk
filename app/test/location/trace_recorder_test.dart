import 'dart:io';

import 'package:app/location/trace_recorder.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('기록이 꺼져 있을 때는 줄을 저장하지 않는다', () {
    final recorder = TraceRecorder();
    recorder.recordLine(
      '{"type":"loc","t":1000,"lat":37.5,"lng":127.0,"acc":8}',
    );
    expect(recorder.isRecording, isFalse);
    expect(recorder.recordedLines, 0);
  });

  test('start 후 recordLine으로 JSONL 파일에 저장되고 stop으로 닫힌다', () async {
    final tempDir = await Directory.systemTemp.createTemp(
      'fogwalk_trace_test_',
    );
    addTearDown(() => tempDir.delete(recursive: true));

    final file = File('${tempDir.path}/field.jsonl');
    final recorder = TraceRecorder();
    await recorder.start(file);
    expect(recorder.isRecording, isTrue);

    recorder.recordLine(
      '{"type":"loc","t":1000,"lat":37.5,"lng":127.0,"acc":8}',
    );
    recorder.recordLine('   ');
    recorder.recordLine('{"type":"step","t":2000,"n":2}');
    await recorder.stop();

    expect(recorder.isRecording, isFalse);
    expect(recorder.recordedLines, 2);
    final lines = await file.readAsLines();
    expect(lines, [
      '{"type":"loc","t":1000,"lat":37.5,"lng":127.0,"acc":8}',
      '{"type":"step","t":2000,"n":2}',
    ]);
  });
}

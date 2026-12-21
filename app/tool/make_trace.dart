import 'dart:io';

import 'package:app/unlock/trace_io.dart';

import '../test/unlock/support/trace_builder.dart';

void main(List<String> args) {
  final name = args.isNotEmpty ? args.first : 'walk_bus_walk';
  final events = switch (name) {
    'walk_bus_walk' =>
      TraceBuilder()
          .walk(500)
          .ride(2000)
          .stay(120000, jitterM: 3)
          .walk(500)
          .build(),
    _ => throw ArgumentError('알 수 없는 시나리오: $name'),
  };

  final dir = Directory('test/unlock/traces');
  if (!dir.existsSync()) {
    dir.createSync(recursive: true);
  }
  final outFile = File('${dir.path}/$name.jsonl');
  outFile.writeAsStringSync('${events.map(encodeTraceLine).join('\n')}\n');
  stdout.writeln('Generated ${outFile.path} (${events.length} events)');
}

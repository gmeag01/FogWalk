import 'package:app/location/exploration_notification.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

ExplorationNotice _notice(String text, {bool paused = false}) =>
    (title: '탐험 중', text: text, paused: paused);

void main() {
  testWidgets('요약은 1초에 한 번만 보내되 마지막 값과 일시정지는 빠뜨리지 않는다', (
    WidgetTester tester,
  ) async {
    const MethodChannel channel = MethodChannel('fog/notification');
    final List<String> calls = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      MethodCall call,
    ) async {
      calls.add(call.method == 'update' ? call.arguments['text'] : call.method);
      return null;
    });
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        null,
      ),
    );
    final ExplorationNotification notification = ExplorationNotification(
      onPause: () {},
      onResume: () {},
      onStop: () {},
    );

    notification
      ..update(_notice('1'), demo: false)
      ..update(_notice('2'), demo: false)
      ..update(_notice('3'), demo: false);
    expect(calls, <String>['1']);
    await tester.pump(const Duration(seconds: 1));
    expect(calls, <String>['1', '3']);

    notification.update(_notice('4', paused: true), demo: false);
    expect(calls, <String>['1', '3', '4']);

    // 끝낸 뒤에는 밀린 요약이 알림을 되살리지 않는다
    notification
      ..update(_notice('5', paused: true), demo: false)
      ..clear();
    await tester.pump(const Duration(seconds: 2));
    expect(calls, <String>['1', '3', '4', 'clear']);
    notification.dispose();
  });
}

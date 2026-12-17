import 'package:flutter_test/flutter_test.dart';

import 'package:app/main.dart';

void main() {
  testWidgets('FogWalk 앱 기본 화면이 렌더링된다', (WidgetTester tester) async {
    await tester.pumpWidget(const FogWalkApp());

    expect(find.text('FogWalk'), findsAtLeastNWidgets(1));
  });
}

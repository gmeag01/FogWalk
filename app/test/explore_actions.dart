import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';

/// 화면 테스트가 함께 쓰는 지도 화면 조작.
extension ExploreActions on WidgetTester {
  /// 탐험 끝내기 버튼을 [hold]만큼 누른다. 1초를 채워야 탐험이 끝난다.
  Future<void> holdToEnd([
    Duration hold = const Duration(milliseconds: 1100),
  ]) async {
    final TestGesture gesture = await startGesture(
      getCenter(find.text('길게 눌러 끝내기')) - const Offset(0, 60),
    );
    await pump(kPressTimeout); // 누른 것으로 인정될 때까지
    await pump(); // 애니메이션 시작
    await pump(hold);
    await gesture.up();
    await pump();
  }

  /// 같은 버튼을 짧게 누른다. 일시정지하거나 다시 시작한다.
  Future<void> tapPauseButton() async {
    await tapAt(getCenter(find.text('길게 눌러 끝내기')) - const Offset(0, 60));
    await runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 400)),
    );
    await pumpAndSettle();
  }

  Future<void> openDevTools() async {
    await tap(find.byTooltip('개발용 도구'));
    await pump();
  }
}

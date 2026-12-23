import 'package:app/app_dependencies.dart';
import 'package:app/main.dart';
import 'package:app/theme/app_tokens.dart';
import 'package:app/theme/fold_constrained_layout.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'explore_actions.dart';

void main() {
  testWidgets('와이어프레임 04(#ready) HUD 렌더링, 도보 칸 해금 정복률 상승 및 다이어리 3탭 이동', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final AppDependencies deps = AppDependencies.inMemory();

    await tester.pumpWidget(FogExplorerApp(dependencies: deps));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('성수2가3동'), findsOneWidget);
    expect(find.text('0.0%'), findsOneWidget);
    expect(find.text('탐험을 시작할까요?'), findsOneWidget);
    expect(find.text('탐험 시작'), findsOneWidget);

    await tester.openDevTools();
    // 도보 칸 1개 해금 테스트 버튼 탭 -> 1/10 (10.0%)
    await tester.tap(find.text('성수2가3동 도보 칸 1개 해금 테스트'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('10.0%'), findsOneWidget);

    // 하단 독 '다이어리' 탭 -> 3탭(기록 / 핀 / 정복률) 확인
    await tester.tap(find.text('다이어리'));
    await tester.pumpAndSettle();
    expect(find.text('기록'), findsOneWidget);
    expect(find.text('핀'), findsOneWidget);
    expect(find.text('아직 탐험 기록이 없어요.'), findsOneWidget);
    await tester.tap(find.text('정복률'));
    await tester.pumpAndSettle();
    expect(find.text('시·군·구 1곳'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();

    // 설정 목록에서 사용자 정보와 권한 화면으로 들어간다
    await tester.tap(find.text('설정'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('사용자 정보'));
    await tester.pumpAndSettle();
    expect(find.text('아직 준비 중이에요.'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('권한'));
    await tester.pumpAndSettle();
    expect(find.text('권한별 현재 상태'), findsOneWidget);

    // 위젯 트리 언마운트 후 Drift 스트림 타이머와 DB를 정리한다.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
    await deps.dispose();
  });

  testWidgets('FoldConstrainedLayout은 넓은 화면(Fold 7 펼침)에서 480dp로 폭을 제한한다', (
    WidgetTester tester,
  ) async {
    final Key childKey = GlobalKey();
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(size: Size(840, 900)),
          child: SizedBox(
            width: 840,
            height: 900,
            child: FoldConstrainedLayout(child: Container(key: childKey)),
          ),
        ),
      ),
    );

    final Size renderedSize = tester.getSize(find.byKey(childKey));
    expect(renderedSize.width, AppLayout.maxPhoneContentWidth);
  });

  testWidgets('FoldConstrainedLayout.overlay는 배경·테두리를 그리지 않고 480dp로 폭만 제한한다', (
    WidgetTester tester,
  ) async {
    final Key childKey = GlobalKey();
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(size: Size(840, 900)),
          child: SizedBox(
            width: 840,
            height: 900,
            child: FoldConstrainedLayout.overlay(
              child: SizedBox.expand(key: childKey),
            ),
          ),
        ),
      ),
    );

    final Size renderedSize = tester.getSize(find.byKey(childKey));
    expect(renderedSize.width, AppLayout.maxPhoneContentWidth);
    expect(
      find.descendant(
        of: find.byType(FoldConstrainedLayout),
        matching: find.byType(ColoredBox),
      ),
      findsNothing,
    );
    expect(
      find.descendant(
        of: find.byType(FoldConstrainedLayout),
        matching: find.byType(DecoratedBox),
      ),
      findsNothing,
    );
  });

  testWidgets('FoldConstrainedLayout.overlay는 배경·테두리를 그리지 않고 480dp로 폭만 제한한다', (
    WidgetTester tester,
  ) async {
    final Key childKey = GlobalKey();
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(size: Size(840, 900)),
          child: SizedBox(
            width: 840,
            height: 900,
            child: FoldConstrainedLayout.overlay(
              child: SizedBox.expand(key: childKey),
            ),
          ),
        ),
      ),
    );

    final Size renderedSize = tester.getSize(find.byKey(childKey));
    expect(renderedSize.width, AppLayout.maxPhoneContentWidth);
    expect(
      find.descendant(
        of: find.byType(FoldConstrainedLayout),
        matching: find.byType(ColoredBox),
      ),
      findsNothing,
    );
    expect(
      find.descendant(
        of: find.byType(FoldConstrainedLayout),
        matching: find.byType(DecoratedBox),
      ),
      findsNothing,
    );
  });
}

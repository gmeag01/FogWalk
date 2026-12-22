import 'dart:io';
import 'dart:ui' as ui;

import 'package:app/app_dependencies.dart';
import 'package:app/main.dart';
import 'package:app/onboarding/onboarding_models.dart';
import 'package:app/onboarding/permission_channel.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('탐험 OFF → 요약 → 공유 카드 두 비율 → 다이어리에서 다시 열기', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    // 공유창과 임시 폴더만 가짜로 바꾸고 이미지는 실제로 만든다
    final Directory temp = Directory.systemTemp.createTempSync('share_card');
    addTearDown(() => temp.deleteSync(recursive: true));
    final List<Map<Object?, Object?>> shared = <Map<Object?, Object?>>[];
    String shareResult = ''; // 빈 값은 사용자가 공유창을 닫았다는 뜻
    final TestDefaultBinaryMessenger messenger =
        tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (_) async => temp.path,
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel('dev.fluttercommunity.plus/share'),
      (MethodCall call) async {
        shared.add(call.arguments as Map<Object?, Object?>);
        return shareResult;
      },
    );

    final AppDependencies deps = AppDependencies.inMemory(
      permissionBridge: FakePermissionBridge(
        initialStates: <AppPermissionKind, PermissionGrantState>{
          for (final AppPermissionKind k in AppPermissionKind.values)
            k: PermissionGrantState.granted,
        },
        ignoringBatteryOptimizations: true,
      ),
    );
    await tester.pumpWidget(FogExplorerApp(dependencies: deps));
    await tester.pumpAndSettle();

    await tester.tap(find.text('탐험 ON'));
    await tester.pumpAndSettle();
    for (int i = 0; i < 4; i++) {
      await tester.tap(find.text('성수2가3동 도보 칸 1개 해금 테스트'));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('탐험 OFF'));
    await tester.pumpAndSettle();

    expect(find.text('탐험 요약'), findsOneWidget);
    expect(find.text('성수2가3동에서 4칸을 열었어요'), findsOneWidget);
    expect(find.text('0.58 km'), findsOneWidget);
    expect(find.text('760'), findsOneWidget);

    Future<Size> share() async {
      // 이미지 변환과 파일 쓰기는 실제 비동기라 runAsync 안에서 기다린다
      await tester.runAsync(() async {
        final int before = shared.length;
        await tester.tap(find.text('공유하기'));
        for (int i = 0; i < 100 && shared.length == before; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 50));
        }
      });
      await tester.pumpAndSettle();
      final String path =
          (shared.last['paths']! as List<Object?>).single! as String;
      late Size size;
      await tester.runAsync(() async {
        final ui.Codec codec = await ui.instantiateImageCodec(
          File(path).readAsBytesSync(),
        );
        final ui.Image image = (await codec.getNextFrame()).image;
        size = Size(image.width.toDouble(), image.height.toDouble());
        image.dispose();
      });
      return size;
    }

    await tester.tap(find.text('공유 카드 만들기'));
    await tester.pumpAndSettle();
    expect(find.text('성수2가3동을 걷다'), findsOneWidget);
    expect(await share(), const Size(1080, 1920));
    expect(shared.last['text'], '성수2가3동에서 0.58 km를 걷고 안개 4칸을 걷어 냈어요. #FogWalk');
    expect(find.text('공유하기'), findsOneWidget); // 공유창을 닫으면 그대로 남는다

    await tester.tap(find.text('피드 1:1'));
    await tester.pumpAndSettle();
    shareResult = 'com.kakao.talk';
    expect(await share(), const Size(1080, 1080));
    expect(find.text('탐험 요약'), findsOneWidget); // 공유를 마치면 요약으로 돌아온다

    await tester.tap(find.text('기록 보러 가기'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('0.58 km'));
    await tester.pumpAndSettle();
    expect(find.text('성수2가3동에서 4칸을 열었어요'), findsOneWidget);
    expect(find.text('기록 보러 가기'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
    await deps.dispose();
  });
}

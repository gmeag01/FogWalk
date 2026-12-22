import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:app/app_dependencies.dart';
import 'package:app/data/models/data_source_mode.dart';
import 'package:app/main.dart';
import 'package:app/onboarding/onboarding_models.dart';
import 'package:app/onboarding/permission_channel.dart';
import 'package:app/sessions/session_summary.dart';
import 'package:app/sessions/widgets/session_summary_screen.dart';
import 'package:app/sessions/widgets/share_card_screen.dart';
import 'package:flutter/services.dart';
// ignore: implementation_imports
import 'package:flutter_naver_map/src/widget/elements/naver_logo_widget.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../explore_actions.dart';

const String _onePixelPng =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==';

AppDependencies _deps() => AppDependencies.inMemory(
  permissionBridge: FakePermissionBridge(
    initialStates: <AppPermissionKind, PermissionGrantState>{
      for (final AppPermissionKind k in AppPermissionKind.values)
        k: PermissionGrantState.granted,
    },
    ignoringBatteryOptimizations: true,
  ),
);

void main() {
  testWidgets('탐험 끝내기 → 요약 → 공유 카드 두 비율 → 다이어리에서 다시 열기', (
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

    final AppDependencies deps = _deps();
    await tester.pumpWidget(FogExplorerApp(dependencies: deps));
    await tester.pumpAndSettle();

    await tester.tap(find.text('탐험 시작'));
    await tester.pumpAndSettle();
    await tester.openDevTools();
    for (int i = 0; i < 4; i++) {
      await tester.tap(find.text('성수2가3동 도보 칸 1개 해금 테스트'));
      await tester.pumpAndSettle();
    }
    await tester.holdToEnd();
    await tester.pumpAndSettle();

    expect(find.text('공유 카드 만들기'), findsOneWidget);
    expect(find.text('성수2가3동에서\n새 칸 4개를 열었어요'), findsOneWidget);
    expect(find.text('0.58'), findsOneWidget);
    expect(find.text('760'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('경로 크게 보기'));
    await tester.pumpAndSettle();
    expect(find.text('탐험 경로'), findsOneWidget);
    expect(find.byType(InteractiveViewer), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('공유 카드 만들기'), findsOneWidget);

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
    expect(find.text('공유 카드 만들기'), findsOneWidget); // 공유를 마치면 요약으로 돌아온다

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('다이어리'));
    await tester.pumpAndSettle();
    expect(find.text('1번 걸음 · 0.6 km · 새 칸 4'), findsOneWidget);
    await tester.tap(find.text('0.58 km  ·  새 칸 4'));
    await tester.pumpAndSettle();
    expect(find.text('성수2가3동에서\n새 칸 4개를 열었어요'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
    await deps.dispose();
  });

  testWidgets('여러 동을 걸으면 칸 수를 한 동의 것으로 쓰지 않고 0.0%p는 숨긴다', (
    WidgetTester tester,
  ) async {
    final AppDependencies deps = _deps();
    for (final (int id, String dong) in <(int, String)>[
      (1, '1120069000'),
      (2, '1120069000'),
      (3, '1168064000'),
    ]) {
      await deps.cellRepository.recordUnlockedCell(
        cellId: id,
        firstAtMs: id * 1000,
        source: DataSourceMode.real,
        centerLat: 37.5446,
        centerLng: 127.0557,
        dongCode: dong,
      );
    }
    await deps.sessionRepository.upsertSession(
      id: 'two',
      source: DataSourceMode.real,
      startedAtMs: 1000,
      endedAtMs: 3000,
      walkDistanceM: 1200,
      newCells: 3,
      dongGains: const <String, double>{'1120069000': 20, '1168064000': 5},
    );
    await deps.sessionRepository.upsertSession(
      id: 'tiny',
      source: DataSourceMode.real,
      startedAtMs: 1000,
      endedAtMs: 1000,
      newCells: 1,
      dongGains: const <String, double>{'1120069000': 0},
    );

    Future<void> open(String id) async {
      await tester.pumpWidget(
        MaterialApp(
          home: SessionSummaryScreen(
            key: ValueKey<String>(id),
            sessionId: id,
            sessionRepository: deps.sessionRepository,
            conquestAssetDb: deps.conquestAssetDb,
            pinService: deps.pinService,
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    await open('two');
    expect(find.text('성수2가3동 등에서\n새 칸 3개를 열었어요'), findsOneWidget);
    expect(find.textContaining('+20.0%p'), findsOneWidget);
    final SessionSummary? summary = await SessionSummary.load(
      'two',
      sessions: deps.sessionRepository,
      assetDb: deps.conquestAssetDb,
    );
    expect(
      shareText(summary!),
      '성수2가3동 등에서 1.20 km를 걷고 안개 3칸을 걷어 냈어요. #FogWalk',
    );

    // 네이버 로고는 지도를 깐 카드에만, 지도를 깔면 반드시 넣는다
    for (final ImageProvider? map in <ImageProvider?>[
      null,
      MemoryImage(base64Decode(_onePixelPng)),
    ]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: ShareCard(
              summary: summary,
              shape: (route: summary.route, newCells: summary.newCells),
              square: true,
              map: map,
            ),
          ),
        ),
      );
      expect(
        find.byType(NMapLogoWidget),
        map == null ? findsNothing : findsOneWidget,
      );
    }

    await open('tiny');
    expect(find.text('성수2가3동에서\n새 칸 1개를 열었어요'), findsOneWidget);
    expect(find.textContaining('%p'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
    await deps.dispose();
  });

  testWidgets('탐험 중에는 모드가 바뀌지 않고, 저장에 실패하면 다시 끌 수 있다', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final AppDependencies deps = _deps();
    await tester.pumpWidget(FogExplorerApp(dependencies: deps));
    await tester.pumpAndSettle();

    await tester.tap(find.text('탐험 시작'));
    await tester.pumpAndSettle();
    await tester.openDevTools();
    await tester.tap(find.text('REAL'));
    await tester.pumpAndSettle();
    expect(find.text('REAL'), findsOneWidget);
    await tester.tap(find.text('성수2가3동 도보 칸 1개 해금 테스트'));
    await tester.pumpAndSettle();

    await deps.database.customStatement(
      'CREATE TRIGGER fail BEFORE INSERT ON exploration_session '
      "BEGIN SELECT RAISE(ABORT, 'disk full'); END",
    );
    // 1초를 못 채우면 끝나지 않는다
    await tester.holdToEnd(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(find.text('길게 누르면 탐험이 끝나요.'), findsOneWidget);
    expect(find.text('길게 눌러 끝내기'), findsOneWidget);

    await tester.holdToEnd();
    await tester.pumpAndSettle();
    expect(find.textContaining('저장하지 못했어요'), findsOneWidget);

    await deps.database.customStatement('DROP TRIGGER fail');
    ScaffoldMessenger.of(tester.element(find.text('길게 눌러 끝내기')))
        .removeCurrentSnackBar();
    await tester.pumpAndSettle();
    await tester.holdToEnd();
    await tester.pumpAndSettle();
    expect(find.text('성수2가3동에서\n새 칸 1개를 열었어요'), findsOneWidget);
    expect(find.text('0.14'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
    await deps.dispose();
  });
}

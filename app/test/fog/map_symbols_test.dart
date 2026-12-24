import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:app/fog/map_symbols.dart';
import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';
import 'package:flutter_naver_map/flutter_naver_map.dart';
import 'package:flutter_test/flutter_test.dart';

Future<ui.Image> _decodePng(Uint8List bytes) {
  final Completer<ui.Image> completer = Completer<ui.Image>();
  ui.decodeImageFromList(bytes, completer.complete);
  return completer.future;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const List<int> pngSignature = <int>[137, 80, 78, 71, 13, 10, 26, 10];

  group('RecommendationTier.fromPinCount', () {
    test('기본 임계값(1/3/5)에 따라 3단계로 분류한다', () {
      expect(RecommendationTier.fromPinCount(0), RecommendationTier.hidden);
      expect(RecommendationTier.fromPinCount(1), RecommendationTier.hidden);
      expect(RecommendationTier.fromPinCount(2), RecommendationTier.hidden);
      expect(RecommendationTier.fromPinCount(3), RecommendationTier.rising);
      expect(RecommendationTier.fromPinCount(4), RecommendationTier.rising);
      expect(RecommendationTier.fromPinCount(5), RecommendationTier.hot);
      expect(RecommendationTier.fromPinCount(12), RecommendationTier.hot);
    });

    test('커스텀 임계값을 전달하면 해당 기준으로 분류한다', () {
      expect(
        RecommendationTier.fromPinCount(4, risingMin: 5, hotMin: 10),
        RecommendationTier.hidden,
      );
      expect(
        RecommendationTier.fromPinCount(5, risingMin: 5, hotMin: 10),
        RecommendationTier.rising,
      );
      expect(
        RecommendationTier.fromPinCount(10, risingMin: 5, hotMin: 10),
        RecommendationTier.hot,
      );
    });
  });

  group('MapSymbols PNG 렌더링', () {
    test('패시브 발견 마커는 4배 해상도(160x160) PNG로 렌더링된다', () async {
      final Uint8List bytes = await MapSymbols.renderPngBytes(
        MapSymbols.discoverySize,
        (Canvas c) => MapSymbols.paintDiscovery(
          c,
          MapSymbols.discoverySize.center(Offset.zero),
        ),
      );
      expect(bytes.length, greaterThan(pngSignature.length));
      expect(bytes.sublist(0, pngSignature.length), equals(pngSignature));

      final ui.Image decoded = await _decodePng(bytes);
      addTearDown(decoded.dispose);
      expect(decoded.width, 160);
      expect(decoded.height, 160);
    });

    test('추천 스팟 3단계 마커는 모두 4배 해상도(120x144) PNG로 렌더링된다', () async {
      for (final RecommendationTier tier in RecommendationTier.values) {
        final Uint8List bytes = await MapSymbols.renderPngBytes(
          MapSymbols.recommendationSize,
          (Canvas c) =>
              MapSymbols.paintRecommendation(c, const Offset(15, 33), tier),
        );
        expect(bytes.length, greaterThan(pngSignature.length));
        expect(bytes.sublist(0, pngSignature.length), equals(pngSignature));

        final ui.Image decoded = await _decodePng(bytes);
        addTearDown(decoded.dispose);
        expect(decoded.width, 120);
        expect(decoded.height, 144);
      }
    });

    test('discoveryImage와 recommendationImage가 NOverlayImage를 반환한다', () async {
      final Directory tempDir = await Directory.systemTemp.createTemp(
        'fogwalk_map_symbols_test_',
      );
      const MethodChannel pathProviderChannel = MethodChannel(
        'plugins.flutter.io/path_provider',
      );
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(pathProviderChannel, (
            MethodCall call,
          ) async {
            if (call.method == 'getTemporaryDirectory') {
              return tempDir.path;
            }
            return null;
          });
      addTearDown(() async {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(pathProviderChannel, null);
        if (tempDir.existsSync()) {
          await tempDir.delete(recursive: true);
        }
      });

      final NOverlayImage discovery = await MapSymbols.discoveryImage();
      expect(discovery, isA<NOverlayImage>());

      for (final RecommendationTier tier in RecommendationTier.values) {
        final NOverlayImage image = await MapSymbols.recommendationImage(tier);
        expect(image, isA<NOverlayImage>());
      }
    });
  });
}

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_naver_map/flutter_naver_map.dart';

/// `flutter_naver_map` SDK 초기화를 1회만 안전하게 수행하는 부트스트랩.
///
/// Android는 `AndroidManifest.xml`에 주입된 `com.naver.maps.map.CLIENT_ID` 값을
/// `fog/config` 채널로 읽어 전달한다. 데스크톱 테스트 환경에서는 플랫폼 호출을 건너뛴다.
abstract final class NaverMapBootstrap {
  static const MethodChannel _configChannel = MethodChannel('fog/config');
  static const String _envClientId = String.fromEnvironment(
    'NAVER_MAP_CLIENT_ID',
  );

  static final ValueNotifier<String?> authError = ValueNotifier<String?>(null);
  static bool _isInitialized = false;
  static bool _hasClientId = false;

  static bool get isInitialized => _isInitialized;
  static bool get hasClientId => _hasClientId;

  static Future<bool> initialize() async {
    if (_isInitialized) {
      return true;
    }
    if (kIsWeb ||
        !(defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS)) {
      return false;
    }

    String clientId = _envClientId.trim();
    if (clientId.isEmpty) {
      try {
        clientId =
            (await _configChannel.invokeMethod<String>('getNaverMapClientId'))
                ?.trim() ??
            '';
      } on PlatformException {
        clientId = '';
      } on MissingPluginException {
        clientId = '';
      }
    }

    _hasClientId = clientId.isNotEmpty;
    authError.value = null;

    await FlutterNaverMap().init(
      clientId: clientId.isEmpty ? null : clientId,
      onAuthFailed: (NAuthFailedException ex) {
        authError.value = '${ex.code}: ${ex.message}';
      },
    );
    _isInitialized = true;
    return true;
  }
}

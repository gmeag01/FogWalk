import 'package:url_launcher/url_launcher.dart';

/// 설계 5-7 Step 8: 보물 핀 "다시 가기" 네이버 지도 앱 도보 길찾기 URL 스킴 연동.
///
/// 네이버 지도 앱이 설치되어 있으면 `nmap://route/walk?...` 스킴으로 열고,
/// 앱이 없으면 웹 네이버 지도 URL로 폴백한다.
abstract final class NaverMapLauncher {
  static const String defaultAppName = 'com.example.exploring_the_mist';

  /// 네이버 지도 앱 도보 길찾기 URI를 생성한다.
  static Uri buildAppWalkRouteUri({
    required double destLat,
    required double destLng,
    String? destName,
    String appName = defaultAppName,
  }) {
    final Map<String, String> params = <String, String>{
      'dlat': destLat.toStringAsFixed(7),
      'dlng': destLng.toStringAsFixed(7),
      'appname': appName,
      if (destName != null && destName.trim().isNotEmpty)
        'dname': destName.trim(),
    };
    return Uri(
      scheme: 'nmap',
      host: 'route',
      path: '/walk',
      queryParameters: params,
    );
  }

  /// 네이버 지도 앱 미설치 시 사용할 웹 폴백 URI를 생성한다.
  static Uri buildWebFallbackUri({
    required double destLat,
    required double destLng,
    String? destName,
  }) {
    final String label = (destName != null && destName.trim().isNotEmpty)
        ? destName.trim()
        : '목적지';
    return Uri.https(
      'map.naver.com',
      '/p/search/${Uri.encodeComponent(label)}',
      <String, String>{
        'c':
            '${destLng.toStringAsFixed(6)},${destLat.toStringAsFixed(6)},16,0,0,0,dh',
      },
    );
  }

  /// 도보 길찾기를 실행한다. 성공 시 `true`를 반환한다.
  static Future<bool> openWalkDirections({
    required double destLat,
    required double destLng,
    String? destName,
    String appName = defaultAppName,
  }) async {
    final Uri appUri = buildAppWalkRouteUri(
      destLat: destLat,
      destLng: destLng,
      destName: destName,
      appName: appName,
    );

    if (await canLaunchUrl(appUri)) {
      final bool launched = await launchUrl(
        appUri,
        mode: LaunchMode.externalApplication,
      );
      if (launched) {
        return true;
      }
    }

    final Uri webUri = buildWebFallbackUri(
      destLat: destLat,
      destLng: destLng,
      destName: destName,
    );
    return launchUrl(webUri, mode: LaunchMode.externalApplication);
  }
}

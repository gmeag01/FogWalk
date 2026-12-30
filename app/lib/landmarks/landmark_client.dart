import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';

/// Local demonstration only. The caller checks GPS, obtains consent and
/// provides an upright JPEG without EXIF. No Google credential is bundled.
class LandmarkClient {
  static const _host = String.fromEnvironment('LANDMARK_HOST');
  static const _access = String.fromEnvironment('LANDMARK_ACCESS');
  static const _certificate = String.fromEnvironment('LANDMARK_CERT');

  Future<bool> verifyFountain(
    Uint8List jpeg, {
    required bool consent,
    bool useVision = false,
  }) async {
    if (!consent) throw StateError('사진 전송 동의가 필요합니다.');
    if (!kDebugMode ||
        !_host.endsWith('.local') ||
        _access.length != 64 ||
        _certificate.isEmpty) {
      throw StateError('시연 서버 설정을 확인하세요.');
    }
    if (jpeg.isEmpty || jpeg.length > 2 * 1024 * 1024) {
      throw ArgumentError('사진 크기를 확인하세요.');
    }
    final client = HttpClient(context: SecurityContext(withTrustedRoots: false))
      ..connectionTimeout = const Duration(seconds: 8)
      ..badCertificateCallback = (cert, host, port) =>
          host.toLowerCase() == _host.toLowerCase() &&
          port == 8443 &&
          base64Encode(cert.der) == _certificate;
    try {
      final action = useVision ? 'verify-vision' : 'verify';
      final url = Uri.https(
        '$_host:8443',
        '/demo/landmarks/hallym.library.fountain/$action',
      );
      final request = await client.postUrl(url);
      request.followRedirects = false;
      request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $_access');
      request.headers.contentType = ContentType('image', 'jpeg');
      request.contentLength = jpeg.length;
      request.add(jpeg);
      final response = await request.close().timeout(
        const Duration(seconds: 45),
      );
      final body = await utf8.decoder.bind(response).join().timeout(
        const Duration(seconds: 10),
      );
      if (response.statusCode != HttpStatus.ok) {
        throw HttpException('랜드마크 인증 실패 (${response.statusCode})');
      }
      final data = jsonDecode(body) as Map<String, dynamic>;
      return data['matched'] as bool;
    } finally {
      client.close(force: true);
    }
  }
}

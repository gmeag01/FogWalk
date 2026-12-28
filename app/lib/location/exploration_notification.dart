import 'dart:async';

import 'package:flutter/services.dart';

/// 탐험 알림에 보여 줄 내용.
typedef ExplorationNotice = ({String title, String text, bool paused});

/// 탐험 중 알림 클라이언트(`fog/notification`): 요약을 보내고 알림 버튼을 받는다.
class ExplorationNotification {
  ExplorationNotification({
    required this.onPause,
    required this.onResume,
    required this.onStop,
  }) {
    _channel.setMethodCallHandler((MethodCall call) async {
      switch (call.method) {
        case 'pause':
          onPause();
        case 'resume':
          onResume();
        case 'stop':
          onStop();
      }
    });
  }

  static const MethodChannel _channel = MethodChannel('fog/notification');

  /// Android는 알림을 너무 자주 바꾸면 일부를 버린다.
  static const Duration _minInterval = Duration(seconds: 1);

  final void Function() onPause;
  final void Function() onResume;
  final void Function() onStop;

  ({ExplorationNotice notice, bool demo})? _latest;
  ({ExplorationNotice notice, bool demo})? _sent;
  Timer? _throttle;

  /// 알림 내용을 바꾼다. [demo]면 위치를 쓰지 않는 서비스를 띄운다.
  void update(ExplorationNotice notice, {required bool demo}) {
    final bool pausedChanged = notice.paused != _latest?.notice.paused;
    _latest = (notice: notice, demo: demo);
    if (_throttle == null || pausedChanged) _send();
  }

  void _send() {
    final ({ExplorationNotice notice, bool demo})? next = _latest;
    if (next == null || next == _sent) return;
    _sent = next;
    _throttle?.cancel();
    _throttle = Timer(_minInterval, () {
      _throttle = null;
      _send();
    });
    unawaited(
      _invoke('update', <String, Object>{
        'title': next.notice.title,
        'text': next.notice.text,
        'paused': next.notice.paused,
        'demo': next.demo,
      }),
    );
  }

  /// 장기 차량 이동 시 탐험 끝내기 유도 알림을 띄운다.
  void showVehicleStopPrompt() {
    unawaited(_invoke('vehiclePrompt'));
  }

  /// 탐험이 끝나면 알림을 지운다.
  void clear() {
    _throttle?.cancel();
    _throttle = null;
    if (_latest == null) return;
    _latest = null;
    _sent = null;
    unawaited(_invoke('clear'));
  }

  void dispose() {
    clear();
    _channel.setMethodCallHandler(null);
  }

  Future<void> _invoke(String method, [Object? arguments]) async {
    try {
      await _channel.invokeMethod<void>(method, arguments);
    } on MissingPluginException {
      // Android가 아니면(위젯 테스트, iOS) 알림 없이 탐험한다.
    } on PlatformException {
      // 알림을 못 띄워도 탐험 기록은 이어 간다.
    }
  }
}

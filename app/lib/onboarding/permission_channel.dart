import 'package:flutter/services.dart';

import 'onboarding_models.dart';

/// 플랫폼 권한·배터리 설정 조회/요청 추상 인터페이스.
abstract interface class PermissionBridge {
  Future<PermissionGrantState> checkPermission(AppPermissionKind kind);

  Future<Map<AppPermissionKind, PermissionGrantState>> checkAllPermissions();

  Future<PermissionGrantState> requestPermission(AppPermissionKind kind);

  Future<bool> isIgnoringBatteryOptimizations();

  Future<String> getDeviceManufacturer();

  Future<void> openBatteryOptimizationSettings();

  Future<void> openAppSettings();
}

/// Android `MethodChannel("fog/permissions")` 구현체.
class MethodChannelPermissionBridge implements PermissionBridge {
  MethodChannelPermissionBridge({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel('fog/permissions');

  final MethodChannel _channel;

  @override
  Future<PermissionGrantState> checkPermission(AppPermissionKind kind) async {
    try {
      final String? raw = await _channel.invokeMethod<String>(
        'checkPermission',
        <String, Object?>{'permission': kind.channelKey},
      );
      return PermissionGrantState.fromChannelValue(raw);
    } on MissingPluginException {
      return PermissionGrantState.denied;
    }
  }

  @override
  Future<Map<AppPermissionKind, PermissionGrantState>>
  checkAllPermissions() async {
    try {
      final Map<Object?, Object?>? raw = await _channel
          .invokeMapMethod<Object?, Object?>('checkAllPermissions');
      if (raw == null) {
        return _defaultDeniedMap();
      }
      return <AppPermissionKind, PermissionGrantState>{
        for (final AppPermissionKind kind in AppPermissionKind.values)
          kind: PermissionGrantState.fromChannelValue(
            raw[kind.channelKey] as String?,
          ),
      };
    } on MissingPluginException {
      return _defaultDeniedMap();
    }
  }

  @override
  Future<PermissionGrantState> requestPermission(AppPermissionKind kind) async {
    try {
      final String? raw = await _channel.invokeMethod<String>(
        'requestPermission',
        <String, Object?>{'permission': kind.channelKey},
      );
      return PermissionGrantState.fromChannelValue(raw);
    } on MissingPluginException {
      return PermissionGrantState.denied;
    }
  }

  @override
  Future<bool> isIgnoringBatteryOptimizations() async {
    try {
      final bool? ignored = await _channel.invokeMethod<bool>(
        'isIgnoringBatteryOptimizations',
      );
      return ignored ?? false;
    } on MissingPluginException {
      return false;
    }
  }

  @override
  Future<String> getDeviceManufacturer() async {
    try {
      final String? value = await _channel.invokeMethod<String>(
        'getDeviceManufacturer',
      );
      return value ?? '';
    } on MissingPluginException {
      return '';
    }
  }

  @override
  Future<void> openBatteryOptimizationSettings() async {
    try {
      await _channel.invokeMethod<void>('openBatteryOptimizationSettings');
    } on MissingPluginException {
      // 비-Android 테스트 환경에서는 무시
    }
  }

  @override
  Future<void> openAppSettings() async {
    try {
      await _channel.invokeMethod<void>('openAppSettings');
    } on MissingPluginException {
      // 비-Android 테스트 환경에서는 무시
    }
  }

  Map<AppPermissionKind, PermissionGrantState> _defaultDeniedMap() {
    return <AppPermissionKind, PermissionGrantState>{
      for (final AppPermissionKind kind in AppPermissionKind.values)
        kind: PermissionGrantState.denied,
    };
  }
}

/// 단위·위젯 테스트 및 인메모리 프리뷰용 Fake 구현체.
class FakePermissionBridge implements PermissionBridge {
  FakePermissionBridge({
    Map<AppPermissionKind, PermissionGrantState>? initialStates,
    Map<AppPermissionKind, PermissionGrantState>? nextRequestResults,
    this.ignoringBatteryOptimizations = false,
    this.manufacturer = 'samsung',
  }) : _states = <AppPermissionKind, PermissionGrantState>{
         for (final AppPermissionKind kind in AppPermissionKind.values)
           kind: initialStates?[kind] ?? PermissionGrantState.denied,
       },
       _nextRequestResults = Map<AppPermissionKind, PermissionGrantState>.from(
         nextRequestResults ??
             const <AppPermissionKind, PermissionGrantState>{},
       );

  final Map<AppPermissionKind, PermissionGrantState> _states;
  final Map<AppPermissionKind, PermissionGrantState> _nextRequestResults;
  final List<AppPermissionKind> requestLog = <AppPermissionKind>[];

  bool ignoringBatteryOptimizations;
  String manufacturer;
  int batterySettingsOpenCount = 0;
  int appSettingsOpenCount = 0;

  void setState(AppPermissionKind kind, PermissionGrantState state) {
    _states[kind] = state;
  }

  @override
  Future<PermissionGrantState> checkPermission(AppPermissionKind kind) async {
    return _states[kind] ?? PermissionGrantState.denied;
  }

  @override
  Future<Map<AppPermissionKind, PermissionGrantState>>
  checkAllPermissions() async {
    return Map<AppPermissionKind, PermissionGrantState>.unmodifiable(_states);
  }

  @override
  Future<PermissionGrantState> requestPermission(AppPermissionKind kind) async {
    requestLog.add(kind);
    final PermissionGrantState next =
        _nextRequestResults[kind] ?? PermissionGrantState.granted;
    _states[kind] = next;
    return next;
  }

  @override
  Future<bool> isIgnoringBatteryOptimizations() async {
    return ignoringBatteryOptimizations;
  }

  @override
  Future<String> getDeviceManufacturer() async {
    return manufacturer;
  }

  @override
  Future<void> openBatteryOptimizationSettings() async {
    batterySettingsOpenCount++;
  }

  @override
  Future<void> openAppSettings() async {
    appSettingsOpenCount++;
  }
}

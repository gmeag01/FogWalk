import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../location/fog_location_channel.dart';
import '../theme/app_icons.dart';
import '../theme/app_tokens.dart';

/// PoC 5 (12.19~12.21): 포그라운드 GPS·걸음 센서 30분 화면 꺼짐 지속성 검증 화면.
///
/// 확인 항목(설계 5-11 #5):
/// - Galaxy S25에서 화면을 끈 채 30분 동안 위치가 끊기지 않고 수신되는지 확인
/// - `fog/trace` EventChannel의 JSONL(`loc`/`step`/`act`) 실시간 확인
/// - 삼성 절전 예외 설정 바로가기 제공
class ForegroundGpsPocScreen extends StatefulWidget {
  const ForegroundGpsPocScreen({
    super.key,
    required this.locationChannel,
  });

  final FogLocationChannel locationChannel;

  @override
  State<ForegroundGpsPocScreen> createState() => _ForegroundGpsPocScreenState();
}

class _ForegroundGpsPocScreenState extends State<ForegroundGpsPocScreen> {
  StreamSubscription<NativeTraceSample>? _subscription;
  bool _isTracking = false;
  int _locCount = 0;
  int _stepCount = 0;
  int? _lastLocTMs;
  int _maxGapMs = 0;
  String? _statusMessage;
  final List<String> _recentLogs = <String>[];

  @override
  void initState() {
    super.initState();
    _syncTrackingState();
  }

  Future<void> _syncTrackingState() async {
    try {
      final bool running = await widget.locationChannel.isTracking();
      if (!mounted) return;
      setState(() => _isTracking = running);
      if (running) {
        _attachStream();
      }
    } catch (_) {
      // 비 Android 플랫폼 또는 채널 미연결 환경에서는 무시
    }
  }

  void _attachStream() {
    _subscription?.cancel();
    _subscription = widget.locationChannel.traceStream.listen(
      (NativeTraceSample sample) {
        if (!mounted) return;
        setState(() {
          if (sample.type == 'loc') {
            _locCount++;
            if (_lastLocTMs != null) {
              final int gap = sample.tMs - _lastLocTMs!;
              if (gap > _maxGapMs) {
                _maxGapMs = gap;
              }
            }
            _lastLocTMs = sample.tMs;
          } else if (sample.type == 'step') {
            _stepCount += sample.stepCount ?? 1;
          }
          _recentLogs.insert(0, sample.rawJsonLine);
          if (_recentLogs.length > 40) {
            _recentLogs.removeLast();
          }
        });
      },
      onError: (Object error) {
        if (!mounted) return;
        setState(() => _statusMessage = '스트림 오류: $error');
      },
    );
  }

  Future<void> _start() async {
    try {
      _attachStream();
      await widget.locationChannel.startTracking();
      if (!mounted) return;
      setState(() {
        _isTracking = true;
        _statusMessage = '포그라운드 위치·걸음 서비스 시작됨';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _statusMessage = '시작 실패: $e');
    }
  }

  Future<void> _stop() async {
    try {
      await widget.locationChannel.stopTracking();
      await _subscription?.cancel();
      _subscription = null;
      if (!mounted) return;
      setState(() {
        _isTracking = false;
        _statusMessage = '포그라운드 서비스 중지됨';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _statusMessage = '중지 실패: $e');
    }
  }

  Future<void> _measureOnce() async {
    setState(() => _statusMessage = '현재 위치 1회 측정 중 (최대 15초)...');
    try {
      final CurrentLocationFix? fix =
          await widget.locationChannel.getCurrentLocation(timeoutMs: 15000);
      if (!mounted) return;
      if (fix == null) {
        setState(() => _statusMessage = '현재 위치를 얻지 못했습니다.');
        return;
      }
      setState(() {
        _statusMessage = '측정 완료: (${fix.lat.toStringAsFixed(5)}, '
            '${fix.lng.toStringAsFixed(5)}), 정확도 ${fix.accuracyM.toStringAsFixed(1)}m';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _statusMessage = '단발 측정 실패: $e');
    }
  }

  Future<void> _openBatterySettings() async {
    try {
      await widget.locationChannel.openBatteryOptimizationSettings();
    } catch (e) {
      if (!mounted) return;
      setState(() => _statusMessage = '배터리 설정 열기 실패: $e');
    }
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.md),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(AppIcons.gps, color: AppColors.primary),
                    const SizedBox(width: AppSpacing.xs),
                    Text(
                      'PoC 5 · 포그라운드 GPS·걸음 센서',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: _isTracking ? null : _start,
                        icon: const Icon(Icons.play_arrow_rounded),
                        label: const Text('탐험 ON'),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _isTracking ? _stop : null,
                        icon: const Icon(Icons.stop_rounded),
                        label: const Text('탐험 OFF'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xs),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _measureOnce,
                        icon: const Icon(AppIcons.gps, size: 18),
                        label: const Text('현재 위치 1회'),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _openBatterySettings,
                        icon: const Icon(AppIcons.battery, size: 18),
                        label: const Text('절전 예외 설정'),
                      ),
                    ),
                  ],
                ),
                if (_statusMessage != null) ...[
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    _statusMessage!,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
                const Divider(height: AppSpacing.lg),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _CounterCell(label: '수신 GPS', value: '$_locCount건'),
                    _CounterCell(label: '누적 걸음', value: '$_stepCount보'),
                    _CounterCell(
                      label: '최대 GPS 간격',
                      value: '${(_maxGapMs / 1000).toStringAsFixed(1)}초',
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '수신 JSONL 로그 (최근 ${_recentLogs.length}줄)',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: AppSpacing.xs),
                if (_recentLogs.isEmpty)
                  Text(
                    '아직 수신된 이벤트가 없습니다. 실기기에서 위치·신체 활동 권한 허용 후 탐험 ON을 눌러주세요.',
                    style: Theme.of(context).textTheme.bodySmall,
                  )
                else
                  ..._recentLogs.take(15).map(
                        (line) => Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Text(
                            line,
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 11,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ),
                      ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _CounterCell extends StatelessWidget {
  const _CounterCell({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 2),
        Text(
          value,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: AppColors.textPrimary,
          ),
        ),
      ],
    );
  }
}

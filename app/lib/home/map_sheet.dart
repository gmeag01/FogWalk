import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../location/exploration_notification.dart';
import '../sessions/session_summary.dart';
import '../theme/app_icons.dart';
import '../theme/app_tokens.dart';
import '../unlock/model.dart';

/// 화면 좌우와 아래에 붙는 지도 하단 시트(DESIGN.md 5장).
class MapSheet extends StatelessWidget {
  const MapSheet({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      color: AppColors.panel,
      borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
      boxShadow: AppShadows.sheet,
    ),
    child: SafeArea(
      top: false,
      // 폴드를 펼치면 시트는 화면 폭을 다 쓰고 내용만 가운데 둔다
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: AppLayout.maxPhoneContentWidth,
          ),
          child: Material(type: MaterialType.transparency, child: child),
        ),
      ),
    ),
  );
}

/// 지도 위 원형 버튼(48).
class MapCircleButton extends StatelessWidget {
  const MapCircleButton({
    super.key,
    required this.tooltip,
    required this.onTap,
    required this.child,
  });

  final String tooltip;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: DecoratedBox(
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: AppShadows.floating,
      ),
      child: Material(
        color: AppColors.panel,
        shape: const CircleBorder(),
        child: InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: SizedBox.square(dimension: 48, child: Center(child: child)),
        ),
      ),
    ),
  );
}

/// 나침반 바늘. 지도를 돌리면 빨간 쪽이 계속 북쪽을 가리킨다.
class CompassNeedle extends StatelessWidget {
  const CompassNeedle({super.key, required this.bearing});

  /// 지도를 돌린 각도(도).
  final ValueListenable<double> bearing;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<double>(
    valueListenable: bearing,
    builder: (_, double degrees, Widget? needle) =>
        Transform.rotate(angle: -degrees * math.pi / 180, child: needle),
    child: const CustomPaint(
      size: Size.square(36),
      painter: _CompassNeedlePainter(),
    ),
  );
}

class _CompassNeedlePainter extends CustomPainter {
  const _CompassNeedlePainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.translate(size.width / 2, size.height / 2);
    final double r = size.width / 2;
    final Paint tick = Paint()
      ..color = AppColors.fieldEdge
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;
    for (int i = 0; i < 4; i++) {
      canvas.drawLine(Offset(0, -r), Offset(0, -r + 3), tick);
      canvas.rotate(math.pi / 2);
    }
    for (final (double tip, Color color) in <(double, Color)>[
      (-12, AppColors.red),
      (12, AppColors.disabled),
    ]) {
      canvas.drawPath(
        Path()
          ..moveTo(-5, 0)
          ..lineTo(0, tip)
          ..lineTo(5, 0)
          ..close(),
        Paint()..color = color,
      );
    }
    canvas.drawCircle(Offset.zero, 1.8, Paint()..color = AppColors.panel);
  }

  @override
  bool shouldRepaint(_CompassNeedlePainter oldDelegate) => false;
}

/// 이동 상태 글자. 차량의 `info`는 흰 바탕에서 작은 글자에 쓰기엔 옅어 점에만 쓴다.
({String label, Color dot, Color text}) motionStatus(
  MotionMode? mode,
  int pendingCells,
) => switch (mode) {
  MotionMode.walking when pendingCells > 0 => (
    label: '해금 확인 중 ($pendingCells칸)',
    dot: AppColors.amber,
    text: AppColors.amber,
  ),
  MotionMode.walking => (
    label: '도보 기록 중',
    dot: AppColors.lime,
    text: AppColors.lime,
  ),
  MotionMode.vehicle => (
    label: '차량 이동 · 잠금',
    dot: AppColors.aqua,
    text: AppColors.paper,
  ),
  MotionMode.still => (
    label: '정지',
    dot: AppColors.muted,
    text: AppColors.muted,
  ),
  MotionMode.unknown ||
  null => (label: '위치 확인 중', dot: AppColors.amber, text: AppColors.amber),
};

/// 탐험 중 알림에 넣을 요약. 하단 시트와 같은 상태 글자와 숫자를 쓴다.
ExplorationNotice explorationNotice({
  required MotionMode? mode,
  required int pendingCells,
  required int newCells,
  required WalkProgress? progress,
  required bool paused,
}) => (
  title: paused
      ? '탐험 일시정지'
      : '탐험 중 · ${motionStatus(mode, pendingCells).label}',
  text:
      '${formatClock((progress?.durationMs ?? 0) ~/ 1000)} · '
      '${((progress?.meters ?? 0) / 1000).toStringAsFixed(2)}km · '
      '${formatCount(progress?.steps ?? 0)}걸음 · 새 칸 +$newCells',
  paused: paused,
);

/// 탐험 중 하단 시트의 내용(DESIGN.md 11-1).
/// 상단 핸들을 아래로 스와이프하거나 탭하면 1줄 미니 바로 접힌다.
class ExploringPanel extends StatefulWidget {
  const ExploringPanel({
    super.key,
    required this.mode,
    required this.pendingCells,
    required this.newCellsToday,
    required this.progress,
    required this.saving,
    required this.onAddPin,
    required this.onPause,
    required this.onEnd,
    required this.onEndByAssistiveTech,
    required this.onMyLocation,
    this.onResume,
    this.playbackBar,
    this.activityPermissionDenied = false,
    this.onOpenPermissionSettings,
    this.pinLoading = false,
    this.onOpenDiary,
    this.onOpenRegions,
    this.onOpenSettings,
    this.needsBackup = false,
  });

  final MotionMode? mode;
  final int pendingCells;
  final int newCellsToday;
  final WalkProgress? progress;

  /// 기록을 저장하는 중이면 끝내기를 막고 스피너를 보여 준다.
  final bool saving;
  final VoidCallback onAddPin;
  final VoidCallback onPause;
  final VoidCallback onEnd;

  /// 스크린 리더처럼 길게 누르기 어려운 방법으로 끝내기를 골랐을 때.
  final VoidCallback onEndByAssistiveTech;
  final VoidCallback onMyLocation;

  /// 일시정지 중일 때만 있다. 상태 줄과 가운데 버튼으로 다시 시작한다.
  final VoidCallback? onResume;

  /// 데모 재생 막대.
  final Widget? playbackBar;

  /// `EXP-6`: 걸음(신체 활동) 권한만 거부된 경우 true.
  final bool activityPermissionDenied;

  /// 걸음 권한 안내의 `[설정 열기]` 콜백.
  final VoidCallback? onOpenPermissionSettings;

  /// `PIN-3`: 내 위치 핀 좌표 측정 중(최대 15초)이면 true.
  final bool pinLoading;

  /// 탐험 중 하단 바로가기 탭 콜백. 하나 이상 있으면 펼친 시트 하단에 1행 탭 바를 표시한다.
  final VoidCallback? onOpenDiary;
  final VoidCallback? onOpenRegions;
  final VoidCallback? onOpenSettings;
  final bool needsBackup;

  @override
  State<ExploringPanel> createState() => _ExploringPanelState();
}

class _ExploringPanelState extends State<ExploringPanel> {
  bool _collapsed = false;
  double _dragDeltaY = 0;

  void _setCollapsed(bool next) {
    if (_collapsed == next) return;
    setState(() => _collapsed = next);
  }

  void _onVerticalDragUpdate(DragUpdateDetails details) {
    _dragDeltaY += details.primaryDelta ?? 0;
  }

  void _onVerticalDragEnd(DragEndDetails details) {
    final double velocity = details.primaryVelocity ?? 0;
    if (velocity > 180 || _dragDeltaY > 28) {
      _setCollapsed(true);
    } else if (velocity < -180 || _dragDeltaY < -28) {
      _setCollapsed(false);
    }
    _dragDeltaY = 0;
  }

  Widget _buildHandle() {
    return Semantics(
      button: true,
      label: _collapsed ? '탐험 패널 펼치기' : '탐험 패널 접기',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _setCollapsed(!_collapsed),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Center(
            child: Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.edge,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStatusDot(Color color) {
    return Container(
      width: 8,
      height: 8,
      margin: const EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(color: color.withValues(alpha: 0.2), spreadRadius: 4),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool paused = widget.onResume != null;
    final status = paused
        ? (label: '일시정지', dot: AppColors.muted, text: AppColors.muted)
        : motionStatus(widget.mode, widget.pendingCells);
    final double size = MediaQuery.sizeOf(context).width <= 360 ? 36 : 42;
    final bool hasQuickNav =
        widget.onOpenDiary != null ||
        widget.onOpenRegions != null ||
        widget.onOpenSettings != null;

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onVerticalDragUpdate: _onVerticalDragUpdate,
      onVerticalDragEnd: _onVerticalDragEnd,
      onVerticalDragCancel: () => _dragDeltaY = 0,
      child: AnimatedSize(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        alignment: Alignment.bottomCenter,
        child: _collapsed
            ? _buildCollapsedBar(status: status, paused: paused)
            : _buildExpandedSheet(
                status: status,
                size: size,
                paused: paused,
                hasQuickNav: hasQuickNav,
              ),
      ),
    );
  }

  Widget _buildCollapsedBar({
    required ({String label, Color dot, Color text}) status,
    required bool paused,
  }) {
    final WalkProgress? progress = widget.progress;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 12, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildHandle(),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _setCollapsed(false),
                  child: Row(
                    children: [
                      _buildStatusDot(status.dot),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          '${formatClock((progress?.durationMs ?? 0) ~/ 1000)} · '
                          '${((progress?.meters ?? 0) / 1000).toStringAsFixed(2)}km · '
                          '${formatCount(progress?.steps ?? 0)}걸음',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppColors.paper,
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            fontFeatures: <FontFeature>[
                              FontFeature.tabularFigures(),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 2),
                      const Icon(
                        Icons.keyboard_arrow_up_rounded,
                        size: 18,
                        color: AppColors.muted,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              _MiniCircleButton(
                tooltip: '핀 남기기',
                background: AppColors.raised,
                onTap: widget.pinLoading ? null : widget.onAddPin,
                child: widget.pinLoading
                    ? const SizedBox.square(
                        dimension: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppColors.paper,
                        ),
                      )
                    : const Icon(
                        AppIcons.pin,
                        size: 18,
                        color: AppColors.paper,
                      ),
              ),
              const SizedBox(width: 6),
              _MiniCircleButton(
                tooltip: paused ? '탐험 다시 시작' : '탐험 일시정지',
                background: AppColors.lime,
                onTap: widget.saving
                    ? null
                    : (widget.onResume ?? widget.onPause),
                child: widget.saving
                    ? const SizedBox.square(
                        dimension: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppColors.onAccent,
                        ),
                      )
                    : Icon(
                        paused ? Icons.play_arrow_rounded : Icons.pause_rounded,
                        size: 20,
                        color: AppColors.onAccent,
                      ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildExpandedSheet({
    required ({String label, Color dot, Color text}) status,
    required double size,
    required bool paused,
    required bool hasQuickNav,
  }) {
    final WalkProgress? progress = widget.progress;
    return Padding(
      padding: EdgeInsets.fromLTRB(22, 4, 22, hasQuickNav ? 6 : 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildHandle(),
          const SizedBox(height: 6),
          Row(
            children: [
              _buildStatusDot(status.dot),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  status.label,
                  style: TextStyle(
                    color: status.text,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (paused)
                TextButton(
                  onPressed: widget.onResume,
                  child: const Text('다시 시작'),
                ),
              Text.rich(
                TextSpan(
                  text: '오늘 새 칸 ',
                  children: [
                    TextSpan(
                      text: '+${widget.newCellsToday}',
                      style: numberStyle(17),
                    ),
                  ],
                ),
                style: const TextStyle(
                  color: AppColors.paper,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          if (widget.activityPermissionDenied) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
              decoration: BoxDecoration(
                color: AppColors.amber.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(AppRadius.sm),
              ),
              child: Row(
                children: [
                  Container(
                    width: 20,
                    height: 20,
                    decoration: const BoxDecoration(
                      color: AppColors.amber,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.priority_high_rounded,
                      size: 13,
                      color: AppColors.onAccent,
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      '걸음 권한이 꺼져 있어 칸이 열리지 않아요.',
                      style: TextStyle(
                        color: AppColors.paper,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (widget.onOpenPermissionSettings != null)
                    TextButton(
                      onPressed: widget.onOpenPermissionSettings,
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.amber,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        minimumSize: const Size(0, 32),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        textStyle: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      child: const Text('설정 열기'),
                    ),
                ],
              ),
            ),
          ],
          if (widget.playbackBar != null) ...[
            const SizedBox(height: 10),
            widget.playbackBar!,
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                flex: 23,
                child: NumberMetric(
                  formatClock((progress?.durationMs ?? 0) ~/ 1000),
                  '시간',
                  size: size,
                ),
              ),
              Expanded(
                flex: 20,
                child: NumberMetric(
                  ((progress?.meters ?? 0) / 1000).toStringAsFixed(2),
                  'km',
                  size: size,
                ),
              ),
              Expanded(
                flex: 20,
                child: NumberMetric(
                  formatCount(progress?.steps ?? 0),
                  '걸음',
                  size: size,
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _RoundAction(
                label: '핀 남기기',
                icon: AppIcons.pin,
                loading: widget.pinLoading,
                onTap: widget.onAddPin,
              ),
              _HoldToEndButton(
                saving: widget.saving,
                paused: paused,
                onTogglePause: widget.onResume ?? widget.onPause,
                onEnd: widget.onEnd,
                onEndByAssistiveTech: widget.onEndByAssistiveTech,
              ),
              _RoundAction(
                label: '내 위치',
                icon: AppIcons.gps,
                onTap: widget.onMyLocation,
              ),
            ],
          ),
          if (hasQuickNav) ...[
            const SizedBox(height: 10),
            const Divider(height: 1),
            Row(
              children: [
                if (widget.onOpenDiary != null)
                  Expanded(
                    child: _CompactExploreTab(
                      icon: AppIcons.diary,
                      label: '다이어리',
                      onTap: widget.onOpenDiary!,
                    ),
                  ),
                if (widget.onOpenRegions != null)
                  Expanded(
                    child: _CompactExploreTab(
                      icon: Icons.hexagon_outlined,
                      label: '지역 정복률',
                      onTap: widget.onOpenRegions!,
                    ),
                  ),
                if (widget.onOpenSettings != null)
                  Expanded(
                    child: _CompactExploreTab(
                      icon: Icons.settings_outlined,
                      label: '설정',
                      badgeLabel: widget.needsBackup ? '백업 필요' : null,
                      onTap: widget.onOpenSettings!,
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _MiniCircleButton extends StatelessWidget {
  const _MiniCircleButton({
    required this.tooltip,
    required this.background,
    required this.onTap,
    required this.child,
  });

  final String tooltip;
  final Color background;
  final VoidCallback? onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: background,
        shape: const CircleBorder(),
        child: InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: SizedBox.square(dimension: 38, child: Center(child: child)),
        ),
      ),
    );
  }
}

class _CompactExploreTab extends StatelessWidget {
  const _CompactExploreTab({
    required this.icon,
    required this.label,
    required this.onTap,
    this.badgeLabel,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final String? badgeLabel;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.sm),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Semantics(
          hint: badgeLabel,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Badge(
                isLabelVisible: badgeLabel != null,
                backgroundColor: AppColors.amber,
                child: Icon(icon, size: 17, color: AppColors.muted),
              ),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.muted,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 큰 숫자 하나와 아래 이름. 탐험 중 시트와 탐험 요약이 함께 쓴다.
class NumberMetric extends StatelessWidget {
  const NumberMetric(this.value, this.label, {super.key, required this.size});

  final String value;
  final String label;
  final double size;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(value, maxLines: 1, style: numberStyle(size)),
      ),
      const SizedBox(height: 3),
      Text(label, style: const TextStyle(color: AppColors.muted, fontSize: 12)),
    ],
  );
}

class _RoundAction extends StatelessWidget {
  const _RoundAction({
    required this.label,
    required this.icon,
    required this.onTap,
    this.loading = false,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final bool loading;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: SizedBox(
      width: 84,
      child: Column(
        children: [
          SizedBox(
            height: _HoldToEndButton.outerSize,
            child: Center(
              child: Material(
                color: AppColors.raised,
                shape: const CircleBorder(),
                child: InkWell(
                  onTap: loading ? null : onTap,
                  customBorder: const CircleBorder(),
                  child: SizedBox.square(
                    dimension: 56,
                    child: loading
                        ? const Center(
                            child: SizedBox.square(
                              dimension: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.2,
                                color: AppColors.paper,
                              ),
                            ),
                          )
                        : Icon(icon, size: 22, color: AppColors.paper),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: const TextStyle(color: AppColors.muted, fontSize: 12),
          ),
        ],
      ),
    ),
  );
}

/// 짧게 누르면 일시정지·다시 시작, 1초 동안 누르고 있으면 끝나는 버튼.
/// 누르는 동안 바깥 링이 차오른다.
class _HoldToEndButton extends StatefulWidget {
  const _HoldToEndButton({
    required this.saving,
    required this.paused,
    required this.onTogglePause,
    required this.onEnd,
    required this.onEndByAssistiveTech,
  });

  static const double outerSize = 86;

  final bool saving;
  final bool paused;
  final VoidCallback onTogglePause;
  final VoidCallback onEnd;
  final VoidCallback onEndByAssistiveTech;

  @override
  State<_HoldToEndButton> createState() => _HoldToEndButtonState();
}

class _HoldToEndButtonState extends State<_HoldToEndButton>
    with SingleTickerProviderStateMixin {
  /// 짧은 탭으로 일시정지/재개를 허용하는 최대 홀드 비율(1초 기준 0.2초).
  static const double _shortTapMaxProgress = 0.2;

  late final AnimationController _hold =
      AnimationController(
        vsync: this,
        duration: const Duration(seconds: 1),
        reverseDuration: const Duration(milliseconds: 150),
        // 애니메이션 줄이기를 켜도 1초는 그대로 눌러야 한다
        animationBehavior: AnimationBehavior.preserve,
      )..addStatusListener((AnimationStatus status) {
        if (status != AnimationStatus.completed) return;
        HapticFeedback.mediumImpact();
        widget.onEnd();
      });

  void _release() {
    final double held = _hold.value;
    _hold.reverse();
    if (held == 1) return;
    // 끝내려다 일찍 뗀 것을 일시정지나 다시 시작으로 받지 않는다
    if (held < _shortTapMaxProgress) return widget.onTogglePause();
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('길게 누르면 탐험이 끝나요.')));
  }

  @override
  void didUpdateWidget(_HoldToEndButton old) {
    super.didUpdateWidget(old);
    // 저장하는 동안에는 손을 떼는 것을 받지 못하니, 저장이 실패하면 여기서 되감는다
    if (old.saving && !widget.saving) _hold.reset();
  }

  @override
  void dispose() {
    _hold.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool saving = widget.saving;
    return Semantics(
      button: true,
      enabled: !saving,
      label: saving
          ? '탐험 기록을 저장하는 중'
          : widget.paused
          ? '탐험 다시 시작'
          : '탐험 일시정지',
      onLongPressHint: '탐험 끝내기',
      onTap: saving ? null : widget.onTogglePause,
      onLongPress: saving ? null : widget.onEndByAssistiveTech,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: saving ? null : (_) => _hold.forward(),
        onTapUp: saving ? null : (_) => _release(),
        onTapCancel: saving ? null : _hold.reverse,
        child: Column(
          children: [
            SizedBox.square(
              dimension: _HoldToEndButton.outerSize,
              child: AnimatedBuilder(
                animation: _hold,
                builder: (_, Widget? child) => CustomPaint(
                  painter: _HoldRingPainter(_hold.value),
                  child: child,
                ),
                child: Center(
                  child: saving
                      ? const SizedBox.square(
                          dimension: 24,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: AppColors.onAccent,
                          ),
                        )
                      : widget.paused
                      ? const Icon(
                          Icons.play_arrow_rounded,
                          size: 36,
                          color: AppColors.onAccent,
                        )
                      : Container(
                          width: 22,
                          height: 22,
                          decoration: BoxDecoration(
                            color: AppColors.onAccent,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                ),
              ),
            ),
            const SizedBox(height: 2),
            for (final String line
                in saving
                    ? const <String>['저장하는 중']
                    : <String>[
                        widget.paused ? '눌러서 다시 시작' : '눌러서 일시정지',
                        '길게 눌러 끝내기',
                      ])
              Text(
                line,
                style: const TextStyle(color: AppColors.muted, fontSize: 12),
              ),
          ],
        ),
      ),
    );
  }
}

class _HoldRingPainter extends CustomPainter {
  const _HoldRingPainter(this.progress);

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final Offset center = size.center(Offset.zero);
    canvas.drawCircle(center, 37, Paint()..color = AppColors.lime);
    final Paint ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6
      ..color = AppColors.lime.withValues(alpha: 0.15);
    canvas.drawCircle(center, 40, ring);
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: 40),
      -1.5708,
      6.2832 * progress,
      false,
      ring..color = AppColors.lime,
    );
  }

  @override
  bool shouldRepaint(_HoldRingPainter old) => old.progress != progress;
}

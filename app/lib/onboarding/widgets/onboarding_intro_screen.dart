import 'package:material_ui/material_ui.dart';

import '../../theme/app_tokens.dart';
import '../../theme/fogwalk_mascot.dart';
import '../../theme/fold_constrained_layout.dart';

/// 와이어프레임 `03 첫 실행 (#intro)` · `ONB-1` 준수 첫 실행 화면.
///
/// - 상단 `F O G W A L K` (17 Bold lime)
/// - 중앙 7개 육각형 클러스터 + 여우 마스코트
/// - `걸을수록 선명해지는 나만의 지도` (28 Bold) + 서브 카피 2줄
/// - 하단 `[지도 둘러보기]` (56pt lime) — 이 시점에는 권한 팝업을 띄우지 않는다.
class OnboardingIntroScreen extends StatefulWidget {
  const OnboardingIntroScreen({super.key, required this.onCompleted});

  final Future<void> Function() onCompleted;

  @override
  State<OnboardingIntroScreen> createState() => _OnboardingIntroScreenState();
}

class _OnboardingIntroScreenState extends State<OnboardingIntroScreen> {
  bool _submitting = false;

  Future<void> _finish() async {
    if (_submitting) return;
    setState(() => _submitting = true);
    try {
      await widget.onCompleted();
    } finally {
      if (mounted) {
        setState(() => _submitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.ink,
      body: FoldConstrainedLayout(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.page,
              AppSpacing.xl,
              AppSpacing.page,
              AppSpacing.xl,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: AppSpacing.md),
                const Text(
                  'F O G W A L K',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: AppColors.lime,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 3.0,
                  ),
                ),
                const Spacer(flex: 2),
                const Center(child: FogWalkHeroMascot(size: 228)),
                const Spacer(flex: 2),
                const Text(
                  '걸을수록 선명해지는\n나만의 지도',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: AppColors.paper,
                    fontSize: 28,
                    fontWeight: FontWeight.w700,
                    height: 1.35,
                    letterSpacing: -0.5,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                const Text(
                  '걸어서 지나간 칸의 안개가 걷혀요.\n탐험할 때 위치와 걸음 권한을 요청해요.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: AppColors.muted,
                    fontSize: 16,
                    height: 1.65,
                  ),
                ),
                const Spacer(flex: 2),
                FilledButton(
                  onPressed: _submitting ? null : _finish,
                  child: const Text('지도 둘러보기'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

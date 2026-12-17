import 'package:material_ui/material_ui.dart';

import '../theme/app_icons.dart';
import '../theme/app_tokens.dart';

/// PoC 4 (12.17~12.18): Android 16 / Galaxy Z Fold 7 세로 고정 검증 화면.
///
/// 확인 항목(설계 5-11 #4):
/// 1. `AndroidManifest.xml`의 `android:screenOrientation="portrait"` 적용 여부
/// 2. Android 16 targetSdk 36 예외 속성
///    `android.window.PROPERTY_COMPAT_ALLOW_RESTRICTED_RESIZABILITY=true` 적용 여부
/// 3. Fold 7 펼친 화면에서 폭 제한(480dp) 가운데 정렬 폴백 동작 확인
class FoldPortraitPocScreen extends StatelessWidget {
  const FoldPortraitPocScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final MediaQueryData mq = MediaQuery.of(context);
    final Size size = mq.size;
    final bool isPortrait = mq.orientation == Orientation.portrait;
    final bool isWidthConstrained = size.width <= AppLayout.maxPhoneContentWidth;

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
                    const Icon(AppIcons.fold, color: AppColors.primary),
                    const SizedBox(width: AppSpacing.xs),
                    Text(
                      'PoC 4 · Fold 7 세로 고정 검증',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                _SpecRow(
                  label: '현재 화면 방향',
                  value: isPortrait ? '세로 (Portrait) ✅' : '가로 (Landscape) ⚠️',
                ),
                _SpecRow(
                  label: '콘텐츠 논리 크기',
                  value:
                      '${size.width.toStringAsFixed(1)} × ${size.height.toStringAsFixed(1)} dp',
                ),
                _SpecRow(
                  label: '화면 비율 (W/H)',
                  value: (size.width / size.height).toStringAsFixed(3),
                ),
                _SpecRow(
                  label: '디바이스 픽셀 비율',
                  value: '${mq.devicePixelRatio.toStringAsFixed(2)}x',
                ),
                _SpecRow(
                  label: '폭 제한(≤480dp) 적용',
                  value: isWidthConstrained ? '적용됨 ✅' : '초과 (레이아웃 점검 필요)',
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        const Card(
          child: Padding(
            padding: EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '실기기(Fold 7) 체크리스트',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                SizedBox(height: AppSpacing.xs),
                Text(
                  '1. Fold 7 접힌 상태(커버 화면)에서 기기를 90도 돌려도 세로가 유지되는지 확인\n'
                  '2. Fold 7 펼친 상태에서 Android 16 예외 속성으로 세로 고정이 유지되거나, '
                  'FoldConstrainedLayout(최대 480dp 중앙 정렬)로 UI가 깨지지 않는지 확인\n'
                  '3. 접기 ↔ 펼치기 전환 시 상태가 유지되는지 확인',
                  style: TextStyle(
                    fontSize: 13,
                    color: AppColors.textSecondary,
                    height: 1.5,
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

class _SpecRow extends StatelessWidget {
  const _SpecRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: Theme.of(context).textTheme.bodySmall),
          Text(
            value,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

import 'package:material_ui/material_ui.dart';

import 'app_tokens.dart';

/// 설계 5-10 & PoC 4:
/// 모든 화면은 세로 고정을 기본으로 하며,
/// Galaxy Z Fold 7 펼친 화면처럼 폭이 넓은 디스플레이에서는
/// 폭을 [maxWidth]로 제한해 가운데 정렬한다.
class FoldConstrainedLayout extends StatelessWidget {
  const FoldConstrainedLayout({
    super.key,
    required this.child,
    this.maxWidth = AppLayout.maxPhoneContentWidth,
  });

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: AppColors.background,
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth <= maxWidth) {
            return child;
          }
          return Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxWidth),
              child: DecoratedBox(
                decoration: const BoxDecoration(
                  border: Border.symmetric(
                    vertical: BorderSide(color: AppColors.border, width: 1),
                  ),
                ),
                child: child,
              ),
            ),
          );
        },
      ),
    );
  }
}

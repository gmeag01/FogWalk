import 'package:material_ui/material_ui.dart';

import 'app_tokens.dart';

/// 설계 5-10 & PoC 4 & DESIGN.md:
/// 모든 화면은 세로 고정을 기본으로 하며,
/// Galaxy Z Fold 7 펼친 화면처럼 폭이 넓은 디스플레이에서는
/// 배경(지도·AppBar·Scaffold 배경)은 전체 폭을 쓰고 콘텐츠 폭만 [maxWidth]로 제한해 가운데 정렬한다.
///
/// 지도 위 오버레이처럼 아래 위젯으로 터치를 통과시켜야 하는 경우에는
/// [FoldConstrainedLayout.overlay]를 사용한다.
class FoldConstrainedLayout extends StatelessWidget {
  const FoldConstrainedLayout({
    super.key,
    required this.child,
    this.maxWidth = AppLayout.maxPhoneContentWidth,
    this.backgroundColor = AppColors.background,
    this.showSideBorders = true,
  });

  /// 배경색과 세로 테두리를 그리지 않고 가운데 [maxWidth] 제약만 거는 오버레이용 생성자.
  ///
  /// `ColoredBox`·`DecoratedBox`가 영역 전체의 포인터 이벤트를 가로채지 않도록 생략해
  /// 아래 지도 제스처(드래그·길게 누르기·심볼 탭)가 그대로 동작하게 한다.
  const FoldConstrainedLayout.overlay({
    super.key,
    required this.child,
    this.maxWidth = AppLayout.maxPhoneContentWidth,
  }) : backgroundColor = null,
       showSideBorders = false;

  final Widget child;
  final double maxWidth;
  final Color? backgroundColor;
  final bool showSideBorders;

  @override
  Widget build(BuildContext context) {
    final Widget layout = LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth <= maxWidth) {
          return child;
        }
        Widget content = child;
        if (showSideBorders) {
          content = DecoratedBox(
            decoration: const BoxDecoration(
              border: Border.symmetric(
                vertical: BorderSide(color: AppColors.border, width: 1),
              ),
            ),
            child: content,
          );
        }
        return Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxWidth),
            child: content,
          ),
        );
      },
    );

    if (backgroundColor == null) {
      return layout;
    }
    return ColoredBox(color: backgroundColor!, child: layout);
  }
}

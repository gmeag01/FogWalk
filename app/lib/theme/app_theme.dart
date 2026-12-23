import 'package:material_ui/material_ui.dart';

import 'app_tokens.dart';
import 'fold_constrained_layout.dart';

/// 다이어리와 지역 정복률의 앱 바. 뒤로 버튼 아래에 왼쪽 정렬 큰 제목을 둔다.
AppBar largeTitleAppBar(String title) => AppBar(
  toolbarHeight: 48,
  bottom: PreferredSize(
    preferredSize: const Size.fromHeight(48),
    child: FoldConstrainedLayout.overlay(
      child: Align(
        alignment: Alignment.centerLeft,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 0, 22, 4),
          child: Text(
            title,
            style: const TextStyle(
              color: AppColors.paper,
              fontSize: 30,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.4,
            ),
          ),
        ),
      ),
    ),
  ),
);

/// FogWalk / UI 01 공통 Flutter ThemeData. 다크 색은 아직 정하지 않아 라이트만 있다.
abstract final class AppTheme {
  static ThemeData get light {
    const ColorScheme colorScheme = ColorScheme.light(
      primary: AppColors.lime,
      onPrimary: AppColors.onAccent,
      secondary: AppColors.aqua,
      onSecondary: AppColors.onAccent,
      tertiary: AppColors.amber,
      onTertiary: AppColors.onAccent,
      surface: AppColors.panel,
      onSurface: AppColors.paper,
      error: AppColors.red,
      onError: AppColors.onAccent,
      outline: AppColors.edge,
      surfaceContainerHighest: AppColors.raised,
      scrim: AppColors.scrim,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: AppColors.ink,
      actionIconTheme: ActionIconThemeData(
        backButtonIconBuilder: (_) =>
            const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.ink,
        foregroundColor: AppColors.paper,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: AppColors.paper,
          fontSize: 18,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.2,
        ),
      ),
      cardTheme: CardThemeData(
        color: AppColors.panel,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.card),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: AppColors.divider,
        thickness: 1,
        space: 1,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.lime,
          foregroundColor: AppColors.onAccent,
          disabledBackgroundColor: AppColors.raised,
          disabledForegroundColor: AppColors.disabled,
          minimumSize: const Size(
            AppLayout.minTouchTarget,
            AppLayout.buttonHeight,
          ),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.sm,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.button),
          ),
          textStyle: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.2,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          backgroundColor: AppColors.raised,
          foregroundColor: AppColors.paper,
          disabledForegroundColor: AppColors.disabled,
          side: BorderSide.none,
          minimumSize: const Size(
            AppLayout.minTouchTarget,
            AppLayout.buttonHeight,
          ),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.sm,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.button),
          ),
          textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.lime,
          textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.panel,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.md,
        ),
        hintStyle: const TextStyle(color: AppColors.muted, fontSize: 15),
        labelStyle: const TextStyle(color: AppColors.muted, fontSize: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: const BorderSide(color: AppColors.fieldEdge),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: const BorderSide(color: AppColors.fieldEdge),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: const BorderSide(color: AppColors.lime, width: 1.5),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: AppColors.ink,
        surfaceTintColor: Colors.transparent,
        indicatorColor: AppColors.raised,
        height: 68,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final bool isSelected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: isSelected ? AppColors.lime : AppColors.muted,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final bool isSelected = states.contains(WidgetState.selected);
          return IconThemeData(
            color: isSelected ? AppColors.lime : AppColors.muted,
            size: 22,
          );
        }),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: AppColors.panel,
        modalBarrierColor: AppColors.scrim,
        surfaceTintColor: Colors.transparent,
        constraints: BoxConstraints(maxWidth: AppLayout.maxPhoneContentWidth),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(AppRadius.xl),
          ),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: AppColors.raised,
        contentTextStyle: const TextStyle(
          color: AppColors.paper,
          fontSize: 14,
          fontWeight: FontWeight.w700,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          side: const BorderSide(color: AppColors.edge),
        ),
        behavior: SnackBarBehavior.floating,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: AppColors.raised,
        selectedColor: AppColors.lime.withValues(alpha: 0.2),
        labelStyle: const TextStyle(
          color: AppColors.paper,
          fontSize: 13,
          fontWeight: FontWeight.w700,
        ),
        side: const BorderSide(color: AppColors.edge),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.pill),
        ),
      ),
      textTheme: const TextTheme(
        headlineMedium: TextStyle(
          fontSize: 26,
          fontWeight: FontWeight.w700,
          color: AppColors.paper,
          letterSpacing: -0.4,
          height: 1.3,
        ),
        titleLarge: TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w700,
          color: AppColors.paper,
          letterSpacing: -0.3,
        ),
        titleMedium: TextStyle(
          fontSize: 17,
          fontWeight: FontWeight.w700,
          color: AppColors.paper,
          letterSpacing: -0.2,
        ),
        bodyLarge: TextStyle(fontSize: 16, color: AppColors.paper, height: 1.5),
        bodyMedium: TextStyle(
          fontSize: 15,
          color: AppColors.paper,
          height: 1.48,
        ),
        bodySmall: TextStyle(fontSize: 13, color: AppColors.muted, height: 1.4),
        labelMedium: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: AppColors.muted,
        ),
      ),
    );
  }
}

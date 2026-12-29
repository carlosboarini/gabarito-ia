import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';

import 'app_colors.dart';

class AppTheme {
  const AppTheme._();

  static TextStyle tabular(TextStyle base) => base.copyWith(
        fontFeatures: const [FontFeature.tabularFigures()],
      );

  static ThemeData light() {
    final displayFamily = GoogleFonts.plusJakartaSans().fontFamily;
    final bodyFamily = GoogleFonts.ibmPlexSans().fontFamily;

    final colorScheme = ColorScheme.fromSeed(
      seedColor: AppColors.azulBic,
      brightness: Brightness.light,
      primary: AppColors.azulBic,
      onPrimary: Colors.white,
      secondary: AppColors.verdeAcerto,
      onSecondary: Colors.white,
      error: AppColors.vermelhoErro,
      onError: Colors.white,
      surface: AppColors.folha,
      onSurface: AppColors.tinta,
      surfaceContainerLowest: AppColors.folha,
      surfaceContainerLow: AppColors.papel,
      surfaceContainer: AppColors.prancheta,
      outline: AppColors.borda,
      outlineVariant: AppColors.borda,
    );

    final textTheme = TextTheme(
      headlineMedium: TextStyle(
        fontFamily: displayFamily,
        fontSize: 26,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.5,
        height: 1.18,
        color: AppColors.tinta,
      ),
      headlineSmall: TextStyle(
        fontFamily: displayFamily,
        fontSize: 21,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.35,
        height: 1.22,
        color: AppColors.tinta,
      ),
      titleLarge: TextStyle(
        fontFamily: displayFamily,
        fontSize: 18,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.2,
        height: 1.28,
        color: AppColors.tinta,
      ),
      titleMedium: TextStyle(
        fontFamily: bodyFamily,
        fontSize: 15,
        fontWeight: FontWeight.w600,
        height: 1.32,
        color: AppColors.tinta,
      ),
      bodyLarge: TextStyle(
        fontFamily: bodyFamily,
        fontSize: 15,
        fontWeight: FontWeight.w400,
        height: 1.45,
        color: AppColors.tinta,
      ),
      bodyMedium: TextStyle(
        fontFamily: bodyFamily,
        fontSize: 14,
        fontWeight: FontWeight.w400,
        height: 1.42,
        color: AppColors.grafite,
      ),
      bodySmall: TextStyle(
        fontFamily: bodyFamily,
        fontSize: 12.5,
        fontWeight: FontWeight.w400,
        height: 1.35,
        color: AppColors.grafite,
      ),
      labelLarge: TextStyle(
        fontFamily: bodyFamily,
        fontSize: 14,
        fontWeight: FontWeight.w600,
        height: 1.2,
        color: AppColors.tinta,
      ),
      labelMedium: TextStyle(
        fontFamily: bodyFamily,
        fontSize: 12.5,
        fontWeight: FontWeight.w500,
        height: 1.2,
        color: AppColors.grafite,
      ),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: AppColors.papel,
      textTheme: textTheme,
      splashFactory: InkRipple.splashFactory,
      dividerTheme: const DividerThemeData(
        color: AppColors.borda,
        thickness: 1,
        space: 1,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.papel,
        foregroundColor: AppColors.tinta,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
        titleTextStyle: textTheme.titleLarge,
        shape: const Border(
          bottom: BorderSide(color: AppColors.borda, width: 1),
        ),
      ),
      cardTheme: CardThemeData(
        color: AppColors.folha,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: const BorderSide(color: AppColors.borda, width: 1),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.azulBic,
          foregroundColor: Colors.white,
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(7),
          ),
          textStyle: textTheme.labelLarge?.copyWith(color: Colors.white),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.tinta,
          backgroundColor: AppColors.folha,
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          side: const BorderSide(color: AppColors.bordaForte, width: 1),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(7),
          ),
          textStyle: textTheme.labelLarge,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.azulBic,
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(6),
          ),
          textStyle: textTheme.labelLarge?.copyWith(color: AppColors.azulBic),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.folha,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(7),
          borderSide: const BorderSide(color: AppColors.bordaForte),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(7),
          borderSide: const BorderSide(color: AppColors.borda),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(7),
          borderSide: const BorderSide(color: AppColors.azulBic, width: 1.5),
        ),
        labelStyle: textTheme.bodyMedium,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: AppColors.folha,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        height: 68,
        indicatorColor: AppColors.azulBicFundo,
        indicatorShape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
        ),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const IconThemeData(color: AppColors.azulBic, size: 22);
          }
          return const IconThemeData(color: AppColors.grafite, size: 22);
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return textTheme.labelMedium?.copyWith(
              color: AppColors.azulBic,
              fontWeight: FontWeight.w600,
            );
          }
          return textTheme.labelMedium;
        }),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: AppColors.folha,
        selectedColor: AppColors.azulBicFundo,
        side: const BorderSide(color: AppColors.borda),
        shape: const StadiumBorder(),
        labelStyle: textTheme.labelMedium!,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: AppColors.tinta,
        contentTextStyle:
            textTheme.bodyMedium?.copyWith(color: Colors.white),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
      ),
    );
  }
}

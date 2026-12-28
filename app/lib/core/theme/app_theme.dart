import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

abstract final class AppColors {
  static const lilac = Color(0xFFC7B5FF);
  static const lilacLight = Color(0xFFF1ECFF);
  static const ink = Color(0xFF24103F);

  /// Só com [ink] por cima: branco sobre coral não tem contraste suficiente.
  static const coral = Color(0xFFFF4A26);
  static const seed = lilac;
  static const success = Color(0xFF2BB673);
  static const error = Color(0xFFE5484D);
}

/// Espaçamentos consistentes (múltiplos de 8).
abstract final class Gaps {
  static const double s = 8;
  static const double m = 16;
  static const double l = 24;
}

abstract final class AppTheme {
  static const double radius = 16;

  /// Fonte do logo, usada também em títulos grandes.
  static const brandFont = 'Bricolage Grotesque';

  static ThemeData light() => _build(Brightness.light);
  static ThemeData dark() => _build(Brightness.dark);

  // Inicializado uma única vez, no primeiro tema criado.
  static final bool _fontLicense = _registerFontLicense();

  static bool _registerFontLicense() {
    LicenseRegistry.addLicense(() async* {
      yield LicenseEntryWithLineBreaks(const [
        brandFont,
      ], await rootBundle.loadString('assets/fonts/OFL.txt'));
    });
    return true;
  }

  static ColorScheme _scheme(Brightness brightness) {
    final base = ColorScheme.fromSeed(
      seedColor: AppColors.seed,
      brightness: brightness,
    );
    if (brightness == Brightness.light) {
      return base.copyWith(
        primary: AppColors.ink,
        onPrimary: Colors.white,
        primaryContainer: AppColors.lilac,
        onPrimaryContainer: AppColors.ink,
        secondary: AppColors.coral,
        onSecondary: AppColors.ink,
        secondaryContainer: AppColors.lilacLight,
        onSecondaryContainer: AppColors.ink,
        tertiaryContainer: AppColors.lilac,
        onTertiaryContainer: AppColors.ink,
        surface: const Color(0xFFFDFBFF),
        onSurface: AppColors.ink,
        surfaceContainerHighest: const Color(0xFFE6DEFA),
        // Mais escuro que AppColors.error para o texto passar em AA.
        error: const Color(0xFFC62828),
        onError: Colors.white,
      );
    }
    return base.copyWith(
      primary: AppColors.lilac,
      onPrimary: AppColors.ink,
      primaryContainer: const Color(0xFF4A3478),
      onPrimaryContainer: AppColors.lilacLight,
      secondary: AppColors.coral,
      onSecondary: AppColors.ink,
      secondaryContainer: const Color(0xFF3B2A5E),
      onSecondaryContainer: AppColors.lilacLight,
      tertiaryContainer: const Color(0xFF4A3578),
      onTertiaryContainer: AppColors.lilacLight,
      surface: const Color(0xFF180A2C),
      onSurface: AppColors.lilacLight,
      surfaceContainerLowest: const Color(0xFF130724),
      surfaceContainerLow: const Color(0xFF1F0E37),
      surfaceContainer: AppColors.ink,
      surfaceContainerHigh: const Color(0xFF2F1A4F),
      surfaceContainerHighest: const Color(0xFF3A255C),
      error: const Color(0xFFFFB4AB),
      onError: const Color(0xFF690005),
    );
  }

  static ThemeData _build(Brightness brightness) {
    final _ = _fontLicense;
    final scheme = _scheme(brightness);
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(radius),
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: scheme.surface,
      textTheme: const TextTheme(
        displayLarge: TextStyle(fontFamily: brandFont),
        displayMedium: TextStyle(fontFamily: brandFont),
        displaySmall: TextStyle(fontFamily: brandFont),
        headlineLarge: TextStyle(fontFamily: brandFont),
        headlineMedium: TextStyle(fontFamily: brandFont),
        headlineSmall: TextStyle(fontFamily: brandFont),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        shape: shape,
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(64, 52),
          shape: shape,
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(64, 52),
          shape: shape,
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(minimumSize: const Size(64, 48)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radius),
        ),
        filled: true,
        fillColor: scheme.surfaceContainerHighest.withValues(alpha: 0.4),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: shape,
      ),
      appBarTheme: const AppBarTheme(centerTitle: false),
    );
  }
}

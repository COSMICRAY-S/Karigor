import 'package:flutter/material.dart';

class AppColors {
  // Brand & Primary
  static const Color terracotta = Color(0xFFC1502E);
  static const Color terracottaDark = Color(0xFF9A3D22);
  static const Color terracottaSoft = Color(0xFFF9ECE7);

  // Secondary & Accent
  static const Color slate = Color(0xFF2B4C45);
  static const Color slateDark = Color(0xFF1E3731);
  static const Color slateDarker = Color(0xFF152924);
  static const Color slateLight = Color(0xFF5D8078);
  static const Color sageBg = Color(0xFFEEF4F2);

  static const Color brass = Color(0xFFC49232);
  static const Color brassDark = Color(0xFF9E721D);
  static const Color brassSoft = Color(0xFFFBF4E4);

  // Surfaces & Neutrals
  static const Color clayBg = Color(0xFFF7F5F2);
  static const Color panel = Color(0xFFFFFFFF);
  static const Color surfaceSubtle = Color(0xFFF1EDE7);
  static const Color ink = Color(0xFF1E2220);
  static const Color inkSoft = Color(0xFF5F6461);
  static const Color inkMuted = Color(0xFF8A8F8B);
  static const Color line = Color(0xFFE3DED6);
  static const Color offline = Color(0xFFA7ACA8);

  // Semantic Feedback
  static const Color success = Color(0xFF2F7A4D);
  static const Color successSoft = Color(0xFFEBF6EF);
  static const Color warning = Color(0xFFC77D1A);
  static const Color warningSoft = Color(0xFFFEF5E7);
  static const Color danger = Color(0xFFC0392B);
  static const Color dangerSoft = Color(0xFFFDECEC);
  static const Color info = Color(0xFF2563EB);
  static const Color infoSoft = Color(0xFFEFF6FF);

  // Restraint: only targeted brand accents where genuinely appropriate
  static const LinearGradient terracottaGradient = LinearGradient(
    colors: [terracotta, terracottaDark],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient brassGradient = LinearGradient(
    colors: [brass, brassDark],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient slateGradient = LinearGradient(
    colors: [slate, slateDark],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient roleScreenGradient = LinearGradient(
    colors: [slateDark, slateDarker],
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
  );

  static const LinearGradient slateLightGradient = LinearGradient(
    colors: [slate, slateLight],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );
}

class AppSpacing {
  static const double xxs = 4;
  static const double xs = 6;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 20;
  static const double xxl = 24;
  static const double xxxl = 32;
}

class AppRadius {
  static const double sm = 10;
  static const double md = 14;
  static const double lg = 18;
  static const double xl = 24;
  static const double pill = 999;
}

class AppTextStyles {
  static const String displayFont = 'Baloo Da 2';
  static const String bodyFont = 'Hind Siliguri';

  static const TextStyle display = TextStyle(
    fontFamily: displayFont,
    fontSize: 28,
    fontWeight: FontWeight.bold,
    color: AppColors.ink,
    height: 1.2,
  );

  static const TextStyle h1 = TextStyle(
    fontFamily: bodyFont,
    fontSize: 21,
    fontWeight: FontWeight.w700,
    color: AppColors.ink,
    height: 1.25,
  );

  static const TextStyle h2 = TextStyle(
    fontFamily: bodyFont,
    fontSize: 17,
    fontWeight: FontWeight.w700,
    color: AppColors.ink,
    height: 1.3,
  );

  static const TextStyle h3 = TextStyle(
    fontFamily: bodyFont,
    fontSize: 15,
    fontWeight: FontWeight.w600,
    color: AppColors.ink,
    height: 1.35,
  );

  static const TextStyle body = TextStyle(
    fontFamily: bodyFont,
    fontSize: 14,
    color: AppColors.ink,
    height: 1.45,
  );

  static const TextStyle bodyMuted = TextStyle(
    fontFamily: bodyFont,
    fontSize: 13,
    color: AppColors.inkSoft,
    height: 1.4,
  );

  static const TextStyle caption = TextStyle(
    fontFamily: bodyFont,
    fontSize: 11.5,
    color: AppColors.inkSoft,
    height: 1.35,
  );

  static const TextStyle label = TextStyle(
    fontFamily: bodyFont,
    fontSize: 13.5,
    fontWeight: FontWeight.w600,
    color: AppColors.ink,
    height: 1.3,
  );
}

class AppTheme {
  static List<BoxShadow> get subtleShadow => [
        BoxShadow(
          color: AppColors.ink.withValues(alpha: 0.04),
          blurRadius: 10,
          offset: const Offset(0, 3),
        ),
      ];

  static List<BoxShadow> get softShadow => [
        BoxShadow(
          color: AppColors.ink.withValues(alpha: 0.06),
          blurRadius: 16,
          offset: const Offset(0, 4),
        ),
      ];

  static List<BoxShadow> get liftShadow => [
        BoxShadow(
          color: AppColors.ink.withValues(alpha: 0.12),
          blurRadius: 24,
          offset: const Offset(0, 8),
        ),
      ];

  static ThemeData get lightTheme => themeForRole(null);

  static ThemeData themeForRole(String? role) {
    final isSeeker = role == 'seeker';
    final primary = isSeeker ? AppColors.slate : AppColors.terracotta;
    final primarySoft = isSeeker ? AppColors.sageBg : AppColors.terracottaSoft;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadius.md),
    );
    return ThemeData(
      useMaterial3: true,
      scaffoldBackgroundColor: AppColors.clayBg,
      primaryColor: primary,
      colorScheme: ColorScheme.light(
        primary: primary,
        onPrimary: Colors.white,
        primaryContainer: primarySoft,
        onPrimaryContainer: primary,
        secondary: primary,
        onSecondary: Colors.white,
        secondaryContainer: primarySoft,
        surface: AppColors.panel,
        onSurface: AppColors.ink,
        error: AppColors.danger,
        onError: Colors.white,
      ),
      fontFamily: AppTextStyles.bodyFont,
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.panel,
        foregroundColor: AppColors.ink,
        elevation: 0,
        scrolledUnderElevation: 0.5,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: AppColors.ink,
          fontSize: 18,
          fontWeight: FontWeight.w700,
          fontFamily: AppTextStyles.bodyFont,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: Colors.white,
          elevation: 0,
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          shape: shape,
          textStyle: const TextStyle(
            fontSize: 14.5,
            fontWeight: FontWeight.w600,
            fontFamily: AppTextStyles.bodyFont,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: primary,
          minimumSize: const Size(0, 46),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          side: const BorderSide(color: AppColors.line),
          shape: shape,
          textStyle: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            fontFamily: AppTextStyles.bodyFont,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: primary,
          minimumSize: const Size(44, 40),
          textStyle: const TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
            fontFamily: AppTextStyles.bodyFont,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.panel,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: const BorderSide(color: AppColors.line),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: const BorderSide(color: AppColors.line),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: BorderSide(color: primary, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: const BorderSide(color: AppColors.danger),
        ),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        hintStyle: const TextStyle(color: AppColors.inkMuted, fontSize: 13.5),
        labelStyle: const TextStyle(color: AppColors.inkSoft, fontSize: 13.5),
      ),
      cardTheme: CardThemeData(
        color: AppColors.panel,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          side: const BorderSide(color: AppColors.line),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: AppColors.panel,
        selectedColor: primarySoft,
        side: const BorderSide(color: AppColors.line),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.pill),
        ),
        labelStyle: const TextStyle(fontSize: 12.5, color: AppColors.ink),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: AppColors.panel,
        indicatorColor: primarySoft,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final active = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 11.5,
            fontWeight: active ? FontWeight.w700 : FontWeight.w500,
            color: active ? primary : AppColors.inkSoft,
            fontFamily: AppTextStyles.bodyFont,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final active = states.contains(WidgetState.selected);
          return IconThemeData(
            color: active ? primary : AppColors.inkSoft,
            size: 22,
          );
        }),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.panel,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: AppColors.panel,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius:
              BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
        ),
      ),
      dividerTheme:
          const DividerThemeData(color: AppColors.line, thickness: 1, space: 1),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.sm)),
      ),
    );
  }
}

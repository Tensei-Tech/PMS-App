// lib/theme/app_theme.dart
// Material Design 3 theme with police-grade professional color palette.

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

// ── Color Palette ─────────────────────────────────────────────────────────────
class AppColors {
  // Primary navy (M3 spec: #1A237E deep navy)
  static const Color navyDark = Color(0xFF0D1B3E);
  static const Color navyMid = Color(0xFF1A237E);
  static const Color navyLight = Color(0xFF283593);
  static const Color navyAccent = Color(0xFF3949AB); // lighter for hover/states

  // Cyan accent (Issue 11: #00BCD4)
  static const Color cyanPrimary = Color(0xFF00BCD4);
  static const Color cyanLight = Color(0xFF4DD0E1);
  static const Color cyanDark = Color(0xFF00838F);

  // Gold accent (professional police badge gold)
  static const Color goldPrimary = Color(0xFFFFB300); // Issue 11: #FFB300
  static const Color goldLight = Color(0xFFFFCA28);
  static const Color goldDark = Color(0xFFFF8F00);
  static const Color goldAccent = Color(0xFFFFD740);

  // Semantic colors
  static const Color successGreen = Color(0xFF00C853);
  static const Color warningOrange = Color(0xFFFF6D00);
  static const Color dangerRed = Color(0xFFD50000);
  static const Color infoBlue = Color(0xFF0288D1);

  // Light mode surfaces
  static const Color lightBg = Color(0xFFF0F4FF);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightCard = Color(0xFFFFFFFF);
  static const Color lightText = Color(0xFF0D1B3E);
  static const Color lightSubText = Color(0xFF546E7A);
  static const Color lightBorder = Color(0xFFCFD8DC);

  // Dark mode surfaces
  static const Color darkBg = Color(0xFF050D1A);
  static const Color darkSurface = Color(0xFF0A1628);
  static const Color darkCard = Color(0xFF0F1F3D);
  static const Color darkText = Color(0xFFE8EAF6);
  static const Color darkSubText = Color(0xFF90A4AE);
  static const Color darkBorder = Color(0xFF1A2D5A);

  // Gradient helpers
  static const LinearGradient primaryGradient = LinearGradient(
    colors: [navyMid, navyDark],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient goldGradient = LinearGradient(
    colors: [goldLight, goldPrimary],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient cyanGradient = LinearGradient(
    colors: [cyanLight, cyanPrimary],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );
}

// ── Spacing ───────────────────────────────────────────────────────────────────
class AppSpacing {
  static const double xs = 4.0;
  static const double sm = 8.0;
  static const double md = 16.0;
  static const double lg = 24.0;
  static const double xl = 32.0;
  static const double xxl = 48.0;
}

// ── Border Radius ─────────────────────────────────────────────────────────────
class AppRadius {
  static const double sm = 8.0;
  static const double md = 12.0;
  static const double lg = 16.0;
  static const double xl = 20.0;
  static const double xxl = 28.0;
  static const double full = 100.0;

  static BorderRadius get cardRadius => BorderRadius.circular(lg);
  static BorderRadius get buttonRadius => BorderRadius.circular(md);
  static BorderRadius get inputRadius => BorderRadius.circular(md);
}

// ── Theme ─────────────────────────────────────────────────────────────────────
class AppTheme {
  /// Responsive max height for dropdown popups so mobile menus fit cleanly
  /// inside the viewport without colliding with top/bottom bars.
  static double dropdownMaxHeight(BuildContext context) {
    final h = MediaQuery.of(context).size.height;
    return (h * 0.6).clamp(240.0, 380.0);
  }

  /// Styled item child for [DropdownButtonFormField] matching [menuButtonTheme].
  static Widget dropdownItemChild(
    String label, {
    bool showDivider = true,
    bool italic = false,
  }) {
    return Container(
      width: double.infinity,
      alignment: Alignment.centerLeft,
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: showDivider
          ? const BoxDecoration(
              border: Border(bottom: BorderSide(color: Color(0xFFF1F5F9))),
            )
          : null,
      child: Text(
        label,
        overflow: TextOverflow.ellipsis,
        style: GoogleFonts.poppins(
          fontSize: 12.5,
          fontWeight: FontWeight.w500,
          color: AppColors.navyDark,
          fontStyle: italic ? FontStyle.italic : FontStyle.normal,
        ),
      ),
    );
  }

  static ThemeData lightTheme({double fontScale = 1.0}) {
    return ThemeData(
      brightness: Brightness.light,
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.navyMid,
        brightness: Brightness.light,
        primary: AppColors.navyMid,
        secondary: AppColors.cyanPrimary,
        tertiary: AppColors.goldPrimary,
        surface: AppColors.lightSurface,
        onPrimary: Colors.white,
        onSecondary: AppColors.navyDark,
        onSurface: AppColors.lightText,
        error: AppColors.dangerRed,
      ),
      scaffoldBackgroundColor: AppColors.lightBg,
      canvasColor: Colors.white,
      focusColor: AppColors.navyMid.withValues(alpha: 0.08),
      hoverColor: AppColors.navyMid.withValues(alpha: 0.05),
      highlightColor: AppColors.navyMid.withValues(alpha: 0.08),
      fontFamily: GoogleFonts.poppins().fontFamily,
      textTheme: _buildTextTheme(
        AppColors.lightText,
        AppColors.lightSubText,
        fontScale,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.lightSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
        shadowColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
        titleTextStyle: GoogleFonts.poppins(
          fontSize: 18,
          fontWeight: FontWeight.w700,
          color: AppColors.lightText,
        ),
        iconTheme: const IconThemeData(color: AppColors.lightText),
        actionsIconTheme: const IconThemeData(color: AppColors.lightText),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.navyMid,
          foregroundColor: Colors.white,
          disabledBackgroundColor: AppColors.navyMid.withValues(alpha: 0.65),
          disabledForegroundColor: Colors.white.withValues(alpha: 0.8),
          elevation: 0,
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 20),
          minimumSize: const Size(64, 44),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.md),
          ),
          textStyle: GoogleFonts.poppins(
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.navyMid,
          side: const BorderSide(color: AppColors.navyMid),
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 20),
          minimumSize: const Size(64, 44),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.md),
          ),
          textStyle: GoogleFonts.poppins(
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      inputDecorationTheme: _buildInputTheme(
        fillColor: const Color(0xFFF8FAFF),
        textColor: AppColors.lightText,
        borderColor: AppColors.lightBorder,
        focusColor: AppColors.navyMid,
        labelColor: AppColors.navyLight,
        hintColor: AppColors.lightSubText,
      ),
      cardTheme: CardThemeData(
        color: AppColors.lightCard,
        elevation: 2,
        shadowColor: Colors.black12,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
        ),
        margin: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm,
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: AppColors.lightBorder,
        thickness: 1,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? AppColors.navyMid
              : Colors.grey.shade400,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? AppColors.navyMid.withValues(alpha: 0.4)
              : Colors.grey.shade300,
        ),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: AppColors.navyMid,
        titleTextStyle: GoogleFonts.poppins(
          fontSize: 14,
          fontWeight: FontWeight.w500,
          color: AppColors.lightText,
        ),
        subtitleTextStyle: GoogleFonts.poppins(
          fontSize: 12,
          color: AppColors.lightSubText,
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
        ),
        titleTextStyle: GoogleFonts.poppins(
          fontSize: 17,
          fontWeight: FontWeight.w700,
          color: AppColors.navyDark,
        ),
        contentTextStyle: GoogleFonts.poppins(
          fontSize: 13.5,
          color: AppColors.lightText,
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: AppColors.navyDark,
        contentTextStyle: GoogleFonts.poppins(
          fontSize: 13,
          fontWeight: FontWeight.w500,
          color: Colors.white,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
        behavior: SnackBarBehavior.floating,
      ),
      menuTheme: const MenuThemeData(
        style: MenuStyle(
          backgroundColor: WidgetStatePropertyAll(Colors.white),
          surfaceTintColor: WidgetStatePropertyAll(Colors.transparent),
          elevation: WidgetStatePropertyAll(8),
          shadowColor: WidgetStatePropertyAll(Color(0x1F0F172A)),
          padding: WidgetStatePropertyAll(EdgeInsets.symmetric(vertical: 6)),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.all(Radius.circular(12)),
              side: BorderSide(color: Color(0xFFE2E8F0)),
            ),
          ),
        ),
      ),
      menuButtonTheme: MenuButtonThemeData(
        style: ButtonStyle(
          foregroundColor: const WidgetStatePropertyAll(AppColors.navyDark),
          overlayColor: WidgetStatePropertyAll(
            AppColors.navyMid.withValues(alpha: 0.08),
          ),
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.focused) ||
                states.contains(WidgetState.hovered)) {
              return AppColors.navyMid.withValues(alpha: 0.06);
            }
            return Colors.transparent;
          }),
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          ),
          minimumSize: const WidgetStatePropertyAll(Size(0, 40)),
          shape: WidgetStatePropertyAll(
            LinearBorder.bottom(
              side: const BorderSide(color: Color(0xFFF1F5F9)),
            ),
          ),
          textStyle: WidgetStatePropertyAll(
            GoogleFonts.poppins(
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
              color: AppColors.navyDark,
            ),
          ),
        ),
      ),
      dropdownMenuTheme: DropdownMenuThemeData(
        textStyle: GoogleFonts.poppins(
          fontSize: 13,
          fontWeight: FontWeight.w500,
          color: AppColors.navyDark,
        ),
        menuStyle: const MenuStyle(
          backgroundColor: WidgetStatePropertyAll(Colors.white),
          surfaceTintColor: WidgetStatePropertyAll(Colors.transparent),
          elevation: WidgetStatePropertyAll(8),
          shadowColor: WidgetStatePropertyAll(Color(0x1F0F172A)),
          padding: WidgetStatePropertyAll(EdgeInsets.symmetric(vertical: 6)),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.all(Radius.circular(12)),
              side: BorderSide(color: Color(0xFFE2E8F0)),
            ),
          ),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 8,
        shadowColor: const Color(0x1F0F172A),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: Color(0xFFE2E8F0)),
        ),
        textStyle: GoogleFonts.poppins(
          fontSize: 12.5,
          fontWeight: FontWeight.w500,
          color: AppColors.navyDark,
        ),
      ),
    );
  }

  static TextTheme _buildTextTheme(
    Color primary,
    Color secondary,
    double scale,
  ) {
    return TextTheme(
      displayLarge: GoogleFonts.poppins(
        fontSize: 32 * scale,
        fontWeight: FontWeight.w800,
        color: primary,
      ),
      displayMedium: GoogleFonts.poppins(
        fontSize: 28 * scale,
        fontWeight: FontWeight.w700,
        color: primary,
      ),
      headlineLarge: GoogleFonts.poppins(
        fontSize: 24 * scale,
        fontWeight: FontWeight.w700,
        color: primary,
      ),
      headlineMedium: GoogleFonts.poppins(
        fontSize: 20 * scale,
        fontWeight: FontWeight.w600,
        color: primary,
      ),
      headlineSmall: GoogleFonts.poppins(
        fontSize: 18 * scale,
        fontWeight: FontWeight.w600,
        color: primary,
      ),
      titleLarge: GoogleFonts.poppins(
        fontSize: 16 * scale,
        fontWeight: FontWeight.w600,
        color: primary,
      ),
      titleMedium: GoogleFonts.poppins(
        fontSize: 14 * scale,
        fontWeight: FontWeight.w500,
        color: primary,
      ),
      titleSmall: GoogleFonts.poppins(
        fontSize: 13 * scale,
        fontWeight: FontWeight.w500,
        color: secondary,
      ),
      bodyLarge: GoogleFonts.poppins(
        fontSize: 15 * scale,
        fontWeight: FontWeight.w400,
        color: primary,
      ),
      bodyMedium: GoogleFonts.poppins(
        fontSize: 13 * scale,
        fontWeight: FontWeight.w400,
        color: secondary,
      ),
      bodySmall: GoogleFonts.poppins(
        fontSize: 11 * scale,
        fontWeight: FontWeight.w400,
        color: secondary,
      ),
      labelLarge: GoogleFonts.poppins(
        fontSize: 14 * scale,
        fontWeight: FontWeight.w600,
        color: Colors.white,
      ),
    );
  }

  static InputDecorationTheme _buildInputTheme({
    required Color fillColor,
    required Color textColor,
    required Color borderColor,
    required Color focusColor,
    required Color labelColor,
    required Color hintColor,
  }) {
    return InputDecorationTheme(
      filled: true,
      fillColor: fillColor,
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.md),
        borderSide: BorderSide(color: borderColor),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.md),
        borderSide: BorderSide(color: borderColor),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.md),
        borderSide: BorderSide(color: focusColor, width: 2),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.md),
        borderSide: const BorderSide(color: AppColors.dangerRed),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.md),
        borderSide: const BorderSide(color: AppColors.dangerRed, width: 2),
      ),
      hintStyle: GoogleFonts.poppins(color: hintColor, fontSize: 14),
      labelStyle: GoogleFonts.poppins(
        color: labelColor,
        fontSize: 14,
        fontWeight: FontWeight.w500,
      ),
      errorStyle: GoogleFonts.poppins(
        color: AppColors.dangerRed,
        fontSize: 12,
        fontWeight: FontWeight.w500,
      ),
      prefixIconColor: labelColor,
      suffixIconColor: hintColor,
    );
  }

  /// Smooth page route with fade+slide transition
  static Route<T> fadeSlideRoute<T>({required Widget page}) {
    return PageRouteBuilder<T>(
      pageBuilder: (context, animation, secondaryAnimation) => page,
      transitionsBuilder: (context, animation, secondaryAnimation, child) {
        const begin = Offset(0.0, 0.05);
        const end = Offset.zero;
        const curve = Curves.easeOutCubic;
        final tween = Tween(
          begin: begin,
          end: end,
        ).chain(CurveTween(curve: curve));
        final fadeTween = Tween<double>(
          begin: 0.0,
          end: 1.0,
        ).chain(CurveTween(curve: Curves.easeIn));
        return SlideTransition(
          position: animation.drive(tween),
          child: FadeTransition(
            opacity: animation.drive(fadeTween),
            child: child,
          ),
        );
      },
      transitionDuration: const Duration(milliseconds: 350),
    );
  }
}

// ── Typography System ─────────────────────────────────────────────────────────
class AppTypography {
  /// Top page titles and login hero text (20–22px, bold)
  static TextStyle pageTitle(BuildContext context, {Color? color}) {
    final scale = MediaQuery.textScalerOf(context).scale(20.0);
    return GoogleFonts.poppins(
      fontSize: scale,
      fontWeight: FontWeight.w700,
      color: color ?? AppColors.navyDark,
      letterSpacing: -0.2,
    );
  }

  /// Section headers and dialog titles (16–17px, semi-bold)
  static TextStyle sectionTitle(BuildContext context, {Color? color}) {
    final scale = MediaQuery.textScalerOf(context).scale(16.0);
    return GoogleFonts.poppins(
      fontSize: scale,
      fontWeight: FontWeight.w600,
      color: color ?? AppColors.navyDark,
      letterSpacing: 0.1,
    );
  }

  /// Card titles, list headers, and modal labels (14px, semi-bold)
  static TextStyle cardTitle(BuildContext context, {Color? color}) {
    final scale = MediaQuery.textScalerOf(context).scale(14.0);
    return GoogleFonts.poppins(
      fontSize: scale,
      fontWeight: FontWeight.w600,
      color: color ?? AppColors.navyDark,
    );
  }

  /// Primary body text and table cell content (13px, regular)
  static TextStyle body(BuildContext context,
      {Color? color, FontWeight? fontWeight}) {
    final scale = MediaQuery.textScalerOf(context).scale(13.0);
    return GoogleFonts.poppins(
      fontSize: scale,
      fontWeight: fontWeight ?? FontWeight.w400,
      color: color ?? AppColors.lightText,
      height: 1.35,
    );
  }

  /// Small body text, subtitles, and descriptions (12px, regular)
  static TextStyle bodySmall(BuildContext context,
      {Color? color, FontWeight? fontWeight}) {
    final scale = MediaQuery.textScalerOf(context).scale(12.0);
    return GoogleFonts.poppins(
      fontSize: scale,
      fontWeight: fontWeight ?? FontWeight.w400,
      color: color ?? AppColors.lightSubText,
      height: 1.3,
    );
  }

  /// Captions, metadata, and helper text (11px, regular/medium)
  static TextStyle caption(BuildContext context,
      {Color? color, FontWeight? fontWeight}) {
    final scale = MediaQuery.textScalerOf(context).scale(11.0);
    return GoogleFonts.poppins(
      fontSize: scale,
      fontWeight: fontWeight ?? FontWeight.w400,
      color: color ?? AppColors.lightSubText,
      height: 1.25,
    );
  }

  /// Grid tile labels (10px on mobile, grows gracefully up to 3 lines)
  static TextStyle gridLabel(BuildContext context,
      {Color? color, FontWeight? fontWeight}) {
    return GoogleFonts.poppins(
      fontSize: 10.0,
      fontWeight: fontWeight ?? FontWeight.w500,
      color: color ?? AppColors.lightText,
      height: 1.25,
    );
  }

  /// Tab bar items (13px, bold if selected, medium if not)
  static TextStyle tabLabel(BuildContext context,
      {required bool isSelected, Color? color}) {
    return GoogleFonts.poppins(
      fontSize: 13.0,
      fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
      color: color,
    );
  }
}

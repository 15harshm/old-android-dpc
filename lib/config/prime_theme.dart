import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Prime Locker Pro design tokens — the single source of truth for colours,
/// gradients, radii, shadows and typography of the PRIME LOCKER (renewjss)
/// flavor ONLY.
///
/// A luxury dark-navy + gold look matched to the client's kiosk reference:
/// near-black navy backgrounds, gold-gradient buttons and borders, white
/// headings with gold accents, dark cards with a hairline gold edge.
///
/// Scoped strictly to the renewjss flavor (gated by AppConfig.isPrimeLocker at
/// the call sites). No other client references these tokens, so nothing here can
/// affect any other flavor's look.
abstract class PL {
  // ── Backgrounds (dark navy) ────────────────────────────────────────────────
  static const Color bg0 = Color(0xFF080D1A); // darkest (page)
  static const Color bg1 = Color(0xFF0B1324);
  static const Color bg2 = Color(0xFF0F1A30);
  static const Color card = Color(0xFF111C36); // card fill
  static const Color cardAlt = Color(0xFF0E1830);
  static const Color fieldFill = Color(0xFF0C1526);

  // ── Gold ───────────────────────────────────────────────────────────────────
  static const Color gold = Color(0xFFE8B52E); // primary gold
  static const Color goldLight = Color(0xFFF8D65B);
  static const Color goldDeep = Color(0xFFC68E1E);
  static const Color goldBorder = Color(0xFFCB9E2A);

  // ── Text ───────────────────────────────────────────────────────────────────
  static const Color textWhite = Color(0xFFFFFFFF);
  static const Color textGold = Color(0xFFF0C84B);
  static const Color textCream = Color(0xFFEFE3BE);
  static const Color textMuted = Color(0xFF9BA7C4);
  static const Color textDim = Color(0xFF6B779A);
  static const Color onGold = Color(0xFF1B1405); // text on gold buttons

  // ── Semantic ───────────────────────────────────────────────────────────────
  static const Color green = Color(0xFF35D07F);
  static const Color red = Color(0xFFFF5A5F);
  static const Color amber = Color(0xFFF5A623);

  // ── Gradients ──────────────────────────────────────────────────────────────
  static const LinearGradient pageGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFF0C1528), Color(0xFF080D1A)],
  );

  static const LinearGradient headerGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF12203E), Color(0xFF0B1324), Color(0xFF0D1830)],
    stops: [0.0, 0.55, 1.0],
  );

  /// Gold button gradient (bright top-left → deep bottom-right).
  static const LinearGradient goldGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFFF8D65B), Color(0xFFE3A733)],
  );

  static const LinearGradient goldSheen = LinearGradient(
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
    colors: [Color(0xFFC68E1E), Color(0xFFF8D65B), Color(0xFFC68E1E)],
  );

  // ── Radii ──────────────────────────────────────────────────────────────────
  static const double rCard = 18;
  static const double rTile = 14;
  static const double rField = 12;

  // ── Shadows / glow ─────────────────────────────────────────────────────────
  static List<BoxShadow> get cardShadow => [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.45),
          blurRadius: 18,
          offset: const Offset(0, 8),
        ),
      ];

  static List<BoxShadow> goldGlow({double a = 0.4, double blur = 16}) => [
        BoxShadow(
          color: gold.withValues(alpha: a),
          blurRadius: blur,
          offset: const Offset(0, 6),
        ),
      ];

  static BoxDecoration cardDecoration({
    double radius = rCard,
    Color? color,
    Color? border,
    double borderWidth = 1.3,
  }) =>
      BoxDecoration(
        color: color ?? card,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: border ?? goldBorder, width: borderWidth),
        boxShadow: cardShadow,
      );

  // ── Typography (Poppins) ───────────────────────────────────────────────────
  static TextStyle font({
    double size = 14,
    FontWeight weight = FontWeight.w500,
    Color color = textWhite,
    double? height,
    double? letterSpacing,
  }) =>
      GoogleFonts.poppins(
        fontSize: size,
        fontWeight: weight,
        color: color,
        height: height,
        letterSpacing: letterSpacing,
      );
}

/// Global Material theme for the Prime Locker flavor of the customer app.
ThemeData buildPrimeTheme() {
  final base = ThemeData(useMaterial3: true, brightness: Brightness.dark);
  final textTheme = GoogleFonts.poppinsTextTheme(base.textTheme).apply(
    bodyColor: PL.textWhite,
    displayColor: PL.textWhite,
  );

  OutlineInputBorder border(Color c, [double w = 1.2]) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(PL.rField),
        borderSide: BorderSide(color: c, width: w),
      );

  return base.copyWith(
    scaffoldBackgroundColor: PL.bg0,
    colorScheme: const ColorScheme(
      brightness: Brightness.dark,
      primary: PL.gold,
      onPrimary: PL.onGold,
      primaryContainer: Color(0xFF2A2310),
      onPrimaryContainer: PL.goldLight,
      secondary: PL.goldLight,
      onSecondary: PL.onGold,
      secondaryContainer: Color(0xFF2A2310),
      onSecondaryContainer: PL.goldLight,
      tertiary: PL.gold,
      onTertiary: PL.onGold,
      error: PL.red,
      onError: Colors.white,
      errorContainer: Color(0xFF3A1416),
      onErrorContainer: Color(0xFFFFB4B6),
      surface: PL.card,
      onSurface: PL.textWhite,
      surfaceContainerHighest: PL.fieldFill,
      onSurfaceVariant: PL.textMuted,
      outline: PL.goldBorder,
      outlineVariant: Color(0xFF2A3350),
      shadow: Colors.black,
      scrim: Colors.black,
      inverseSurface: PL.textWhite,
      onInverseSurface: PL.bg0,
      inversePrimary: PL.goldDeep,
    ),
    textTheme: textTheme,
    primaryTextTheme: textTheme,
    iconTheme: const IconThemeData(color: PL.textGold),
    dividerTheme: const DividerThemeData(color: Color(0xFF24314F), thickness: 1),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: PL.fieldFill,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      hintStyle: PL.font(size: 14, color: PL.textDim),
      labelStyle: PL.font(size: 14, color: PL.textMuted),
      floatingLabelStyle: PL.font(size: 14, color: PL.gold),
      prefixIconColor: PL.textGold,
      suffixIconColor: PL.textMuted,
      border: border(PL.goldBorder),
      enabledBorder: border(const Color(0xFF2A3350)),
      focusedBorder: border(PL.gold, 1.6),
      errorBorder: border(PL.red),
      focusedErrorBorder: border(PL.red, 1.6),
      disabledBorder: border(const Color(0xFF24314F)),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: PL.gold,
        foregroundColor: PL.onGold,
        textStyle: PL.font(size: 15, weight: FontWeight.w700),
        padding: const EdgeInsets.symmetric(vertical: 15, horizontal: 28),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        elevation: 0,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: PL.gold,
        side: const BorderSide(color: PL.goldBorder),
        textStyle: PL.font(size: 14, weight: FontWeight.w600),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: PL.gold,
        textStyle: PL.font(size: 14, weight: FontWeight.w600),
      ),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: PL.bg1,
      foregroundColor: PL.textWhite,
      elevation: 0,
      centerTitle: true,
      titleTextStyle:
          PL.font(size: 18, weight: FontWeight.w700, color: PL.textWhite),
      iconTheme: const IconThemeData(color: PL.textGold),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: PL.card,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: PL.goldBorder),
      ),
      titleTextStyle: PL.font(size: 17, weight: FontWeight.w700),
      contentTextStyle: PL.font(size: 14, color: PL.textMuted),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(color: PL.gold),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: PL.card,
      contentTextStyle:
          PL.font(size: 13, weight: FontWeight.w500, color: PL.textWhite),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      elevation: 6,
    ),
  );
}

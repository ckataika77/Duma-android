import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// One set of colours. Swivt ships a dark and a light one; [Sw] reads
/// whichever is active.
class Palette {
  const Palette({
    required this.brightness,
    required this.bg,
    required this.surface1,
    required this.surface2,
    required this.surface3,
    required this.text,
    required this.text2,
    required this.text3,
    required this.text4,
    required this.success,
    required this.danger,
    required this.star,
    required this.ink,
  });

  final Brightness brightness;
  final Color bg, surface1, surface2, surface3;
  final Color text, text2, text3, text4;
  final Color success, danger, star;

  /// The colour hairlines and glass are made of: white on dark, black on light.
  final Color ink;

  // Lake darks, from malawi-jobs: Material's Vibrant dark scheme for the
  // seed #86D1EA (surface, containers, on-surface, outlines). Deep blue-teal
  // instead of near-black, with the orange accent kept on top.
  static const dark = Palette(
    brightness: Brightness.dark,
    bg: Color(0xFF0A1519),
    surface1: Color(0xFF162125),
    surface2: Color(0xFF202C30),
    surface3: Color(0xFF2B363B),
    text: Color(0xFFD8E4EA),
    text2: Color(0xFFB9C9D0),
    text3: Color(0xFF849399),
    text4: Color(0xFF3A494F),
    success: Color(0xFF5CC689),
    danger: Color(0xFFFF6B5C),
    star: Color(0xFFFFB951),
    ink: Colors.white,
  );

  // Warm paper: the same warm greys, inverted. Cards are white on a
  // slightly darker canvas, so they still lift without shadows.
  static const light = Palette(
    brightness: Brightness.light,
    bg: Color(0xFFF5F4F0),
    surface1: Color(0xFFFFFFFF),
    surface2: Color(0xFFEEEDE7),
    surface3: Color(0xFFE3E1D9),
    text: Color(0xFF16150F),
    text2: Color(0xFF5E5D55),
    text3: Color(0xFF8D8C83),
    text4: Color(0xFFC6C4BB),
    success: Color(0xFF1E9A55),
    danger: Color(0xFFD63F2E),
    star: Color(0xFFE8960F),
    ink: Colors.black,
  );
}

/// Swivt design tokens.
///
/// The structure is the evens design language (docs/design-language.md in
/// evens_app): warm canvas, one accent used sparingly, fully round pills,
/// cards lit from above, hairlines made of the ink colour at low alpha.
/// The colour and type are Swivt's brand: DumaBuy Orange with black on it, and
/// Poppins, always upright (only the wordmark slants).
///
/// Colours are getters over the active [Palette] ([use] switches it), so they
/// can't be used in `const` expressions; the brand colours stay const.
class Sw {
  Sw._();

  static Palette _p = Palette.dark;
  static Palette get palette => _p;
  static bool get isDark => _p.brightness == Brightness.dark;
  static void use(Brightness b) =>
      _p = b == Brightness.dark ? Palette.dark : Palette.light;

  static Color get bg => _p.bg;
  static Color get surface1 => _p.surface1;
  static Color get surface2 => _p.surface2;
  static Color get surface3 => _p.surface3;

  static Color get text => _p.text;
  static Color get text2 => _p.text2;
  static Color get text3 => _p.text3;
  static Color get text4 => _p.text4;

  // DumaBuy orange. Primary action, active nav, selection, the route.
  // Black on orange, per the brand, in both themes.
  static const accent = Color(0xFFF58020); // DumaBuy orange
  static const onAccent = Color(0xFF000000);
  // Orange as text or a small icon. On the light canvas the brand orange
  // is too faint to read (2:1), so ink drops to a burnt orange (5.4:1).
  static Color get accentInk => isDark ? accent : const Color(0xFF9A5000);
  static Color get accentSoft => accent.withValues(alpha: isDark ? 0.16 : 0.2);

  // Brand neutrals kept for light moments (receipts, the QR card).
  static const warmWhite = Color(0xFFFFF8EE);
  static const deepAmber = Color(0xFFB25F00);

  static Color get success => _p.success;
  static Color get danger => _p.danger;
  static Color get star => _p.star;

  // Opacity over new colours: borders and glass are the ink at low alpha.
  static Color get line => _p.ink.withValues(alpha: isDark ? 0.06 : 0.08);
  static Color get lineStrong => _p.ink.withValues(alpha: isDark ? 0.12 : 0.14);
  static Color get glass => _p.ink.withValues(alpha: isDark ? 0.06 : 0.05);
  static Color get scrim => bg.withValues(alpha: 0.6);

  /// A soft drop shadow, for cards that should lift off the page.
  static List<BoxShadow> get lift => [
    BoxShadow(
      color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.14),
      blurRadius: 16,
      offset: const Offset(0, 6),
    ),
  ];

  // Motion.
  static const ease = Curves.easeInOutCubic;
  static const fast = Duration(milliseconds: 200);
  static const med = Duration(milliseconds: 220);
  static const slow = Duration(milliseconds: 450);

  // Layout.
  static const pad = 20.0;
  static const rControl = 14.0; // fields, icon chips, thumbnails
  static const rCard = 22.0;
  static const rSheet = 28.0;
  static const rBar = 26.0; // bottom corners of frosted top bars
}

/// Type scale: the evens scale set in Poppins. Weights 400 for body, 600 for
/// titles and labels. Tight tracking on large text, loose on small caps.
class T {
  T._();

  static TextStyle _p(
    double size,
    FontWeight w,
    Color c, {
    double? h,
    double ls = 0,
  }) => GoogleFonts.poppins(
    fontSize: size,
    fontWeight: w,
    color: c,
    height: h,
    letterSpacing: ls,
  );

  /// Screen hero line.
  static TextStyle get display =>
      _p(30, FontWeight.w600, Sw.text, h: 1.12, ls: -1.0);

  /// Screen titles and big figures.
  static TextStyle get title =>
      _p(22, FontWeight.w600, Sw.text, h: 1.18, ls: -0.7);

  /// Card and sheet titles.
  static TextStyle get heading =>
      _p(17, FontWeight.w600, Sw.text, h: 1.25, ls: -0.4);

  static TextStyle get label =>
      _p(15, FontWeight.w600, Sw.text, h: 1.3, ls: -0.2);

  static TextStyle get body => _p(15, FontWeight.w400, Sw.text2, h: 1.5);
  static TextStyle get small => _p(13, FontWeight.w400, Sw.text2, h: 1.4);
  static TextStyle get meta => _p(12, FontWeight.w400, Sw.text3, h: 1.35);

  /// Section labels: uppercase with positive tracking, muted.
  static TextStyle get caps =>
      _p(12, FontWeight.w500, Sw.text3, h: 1.2, ls: 1.0);
}

extension TextStyleX on TextStyle {
  /// Tabular figures, for every number that can sit in a column.
  TextStyle get fig =>
      copyWith(fontFeatures: const [FontFeature.tabularFigures()]);
  TextStyle tint(Color c) => copyWith(color: c);
  TextStyle get regular => copyWith(fontWeight: FontWeight.w400);
  TextStyle get medium => copyWith(fontWeight: FontWeight.w500);
}

/// The Material theme for the active [Palette]; call [Sw.use] first.
ThemeData buildSwivtTheme() {
  final dark = Sw.isDark;
  final base = ThemeData(
    useMaterial3: true,
    brightness: dark ? Brightness.dark : Brightness.light,
  );

  return base.copyWith(
    scaffoldBackgroundColor: Sw.bg,
    canvasColor: Sw.bg,
    colorScheme:
        ColorScheme.fromSeed(
          seedColor: Sw.accent,
          brightness: dark ? Brightness.dark : Brightness.light,
        ).copyWith(
          primary: Sw.accent,
          onPrimary: Sw.onAccent,
          secondary: Sw.accent,
          onSecondary: Sw.onAccent,
          surface: Sw.surface1,
          onSurface: Sw.text,
          surfaceContainerHighest: Sw.surface2,
          outline: Sw.line,
          error: Sw.danger,
        ),
    textTheme: GoogleFonts.poppinsTextTheme(
      base.textTheme,
    ).apply(bodyColor: Sw.text, displayColor: Sw.text),
    iconTheme: IconThemeData(color: Sw.text, size: 20),
    splashFactory: InkSparkle.splashFactory,
    highlightColor: Colors.transparent,
    dividerColor: Sw.line,
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: Sw.accent,
      selectionColor: Sw.accent.withValues(alpha: 0.3),
      selectionHandleColor: Sw.accent,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: Sw.surface1,
      modalBackgroundColor: Sw.surface1,
      surfaceTintColor: Colors.transparent,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: Sw.surface1,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Sw.rCard),
        side: BorderSide(color: Sw.line),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: Sw.surface2,
      contentTextStyle: GoogleFonts.poppins(
        color: Sw.text,
        fontSize: 13.5,
        fontWeight: FontWeight.w500,
        letterSpacing: -0.1,
      ),
      actionTextColor: Sw.accentInk,
      elevation: 8,
      insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: Sw.lineStrong, width: 0.5),
      ),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.all(
        Sw.isDark ? Colors.white : Sw.surface1,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? Sw.accent : Sw.surface3,
      ),
      trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: Sw.accent,
      linearTrackColor: Sw.surface3,
    ),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: CupertinoPageTransitionsBuilder(),
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
      },
    ),
  );
}

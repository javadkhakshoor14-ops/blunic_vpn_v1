import 'package:flutter/material.dart';

import '../config.dart';

/// Colour tokens. Dark: deep navy with a bright "signal" blue; light: cool white.
class Pal {
  const Pal({
    required this.dark,
    required this.bg0,
    required this.bg1,
    required this.card,
    required this.cardHi,
    required this.border,
    required this.text,
    required this.dim,
    required this.primary,
    required this.accent,
    required this.good,
    required this.warn,
    required this.bad,
  });

  final bool dark;
  final Color bg0;
  final Color bg1;
  final Color card;
  final Color cardHi;
  final Color border;
  final Color text;
  final Color dim;
  final Color primary;
  final Color accent;
  final Color good;
  final Color warn;
  final Color bad;

  static const Pal darkPal = Pal(
    dark: true,
    bg0: Color(0xFF060A14),
    bg1: Color(0xFF0D1736),
    card: Color(0x12FFFFFF),
    cardHi: Color(0x1FFFFFFF),
    border: Color(0x1AFFFFFF),
    text: Color(0xFFF1F5FF),
    dim: Color(0xFF8D9AB8),
    primary: Color(0xFF2F6BFF),
    accent: Color(0xFF22D3EE),
    good: Color(0xFF34D399),
    warn: Color(0xFFF5B942),
    bad: Color(0xFFFF5C7A),
  );

  static const Pal lightPal = Pal(
    dark: false,
    bg0: Color(0xFFF3F6FD),
    bg1: Color(0xFFE3ECFF),
    card: Color(0xCCFFFFFF),
    cardHi: Color(0xFFFFFFFF),
    border: Color(0x1A0B1B4D),
    text: Color(0xFF0B1330),
    dim: Color(0xFF5B6784),
    primary: Color(0xFF2358E6),
    accent: Color(0xFF0DA5C0),
    good: Color(0xFF12A36F),
    warn: Color(0xFFC98A0B),
    bad: Color(0xFFD6334F),
  );

  static Pal of(BuildContext c) =>
      Theme.of(c).brightness == Brightness.dark ? darkPal : lightPal;
}

extension ColorAlpha on Color {
  /// Same colour with opacity [o] (0..1) - avoids deprecated withOpacity.
  Color a(double o) {
    var v = (o * 255).round();
    if (v < 0) v = 0;
    if (v > 255) v = 255;
    return withAlpha(v);
  }
}

ThemeData buildTheme(Brightness b) {
  final p = b == Brightness.dark ? Pal.darkPal : Pal.lightPal;
  final scheme = ColorScheme.fromSeed(seedColor: p.primary, brightness: b)
      .copyWith(primary: p.primary, secondary: p.accent, error: p.bad);
  return ThemeData(
    useMaterial3: true,
    brightness: b,
    fontFamily: kFontFamily,
    colorScheme: scheme,
    scaffoldBackgroundColor: p.bg0,
    splashFactory: InkRipple.splashFactory,
    snackBarTheme: SnackBarThemeData(
      backgroundColor: b == Brightness.dark ? const Color(0xFF1B2A55) : const Color(0xFF0B1330),
      contentTextStyle: const TextStyle(color: Colors.white, fontSize: 13.5),
      actionTextColor: p.accent,
    ),
    checkboxTheme: CheckboxThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
    ),
  );
}

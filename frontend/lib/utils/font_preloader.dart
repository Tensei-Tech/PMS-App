// lib/utils/font_preloader.dart
// The app's text font (Poppins) comes from google_fonts, which downloads
// each weight the first time it is drawn. On the web that happened after
// the first screen was already up, so every text redrew a few seconds after
// opening (the "blink"). Loading the weights before the first frame avoids
// that. A time limit keeps a slow or offline network from holding the app.

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// The Poppins weights the app draws (normal = w400, bold = w700).
const preloadedFontWeights = [
  FontWeight.w400,
  FontWeight.w500,
  FontWeight.w600,
  FontWeight.w700,
  FontWeight.w800,
];

/// Starts loading every Poppins weight and waits for them, at most [timeout].
/// Never throws: a font that fails still falls back as before.
Future<void> preloadAppFonts({
  Duration timeout = const Duration(seconds: 4),
}) async {
  try {
    final styles = [
      for (final w in preloadedFontWeights) GoogleFonts.poppins(fontWeight: w),
    ];
    await GoogleFonts.pendingFonts(styles).timeout(timeout);
  } catch (e) {
    debugPrint('[FONTS] preload skipped: $e');
  }
}

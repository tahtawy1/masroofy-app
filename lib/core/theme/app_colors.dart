import 'package:flutter/material.dart';

/// Centralized color palette for Masroofy.
///
/// Chosen as a restrained, high-contrast financial-app palette suitable for
/// Material 3 light surfaces. Individual screens must use [Theme.of(context)]
/// or these tokens rather than hardcoded colors.
abstract final class AppColors {
  static const Color primary = Color(0xFF0F6B5E);
  static const Color onPrimary = Color(0xFFFFFFFF);
  static const Color primaryContainer = Color(0xFFC8EFE7);
  static const Color onPrimaryContainer = Color(0xFF062E28);

  static const Color secondary = Color(0xFF335C67);
  static const Color onSecondary = Color(0xFFFFFFFF);
  static const Color secondaryContainer = Color(0xFFD6E6EB);
  static const Color onSecondaryContainer = Color(0xFF0F262C);

  static const Color background = Color(0xFFF6F8F7);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceVariant = Color(0xFFEAF0EE);
  static const Color onSurface = Color(0xFF17211F);
  static const Color onSurfaceMuted = Color(0xFF536360);
  static const Color outline = Color(0xFFC8D4D1);

  static const Color positive = Color(0xFF16794C);
  static const Color negative = Color(0xFFB3261E);
  static const Color warning = Color(0xFFB26A00);
}

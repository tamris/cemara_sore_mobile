import 'package:flutter/material.dart';

class AppColors {
  // Primary - Cemara Sore Deep Pine (#102F15) & Warm Sand (#D8CBB7)
  static const Color primary = Color(0xFF102F15);
  static const Color primaryLight = Color(0xFF1E4D26);
  static const Color primaryDark = Color(0xFF0A1F0E);
  static const Color primarySoft = Color(0xFFEAF2EC);

  // Brand Accent - Warm Sand
  static const Color sand = Color(0xFFD8CBB7);
  static const Color sandSoft = Color(0xFFF5F0E8);

  // Secondary - Indigo & Violet
  static const Color secondary = Color(0xFF4F46E5);
  static const Color secondaryLight = Color(0xFF818CF8);
  static const Color secondarySoft = Color(0xFFEEF2FF);

  // Status & Accents
  static const Color success = Color(0xFF10B981);
  static const Color successSoft = Color(0xFFD1FAE5);
  static const Color warning = Color(0xFFF59E0B);
  static const Color warningDark = Color(0xFFD97706);
  static const Color warningSoft = Color(0xFFFEF3C7);
  static const Color danger = Color(0xFFEF4444);
  static const Color dangerSoft = Color(0xFFFEE2E2);
  static const Color info = Color(0xFF0EA5E9);
  static const Color infoSoft = Color(0xFFE0F2FE);

  // Neutral & Pine Charcoal (100% Matching Cemara Sore Web Dark Mode)
  static const Color darkBackground = Color(0xFF0D1110);
  static const Color darkCard = Color(0xFF141A18);
  static const Color darkSurface = Color(0xFF1B2220);
  static const Color darkBorder = Color(0xFF28322F);
  static const Color darkTextPrimary = Color(0xFFF5F5F4);
  static const Color darkTextSecondary = Color(0xFFA8A29E);
  static const Color darkPrimaryFill = Color(0xFF194320);
  static const Color darkPrimarySoft = Color(0xFF19271E);
  static const Color darkSandSoft = Color(0xFF26231C);
  static const Color darkWarningSoft = Color(0xFF2B2212);
  static const Color darkDangerSoft = Color(0xFF2C1718);
  static const Color darkInfoSoft = Color(0xFF13242F);

  // Theme-Aware Dynamic Helpers (Single Source of Truth)
  static bool isDark(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark;

  static Color bg(BuildContext context) =>
      isDark(context) ? darkBackground : lightBackground;

  static Color card(BuildContext context) =>
      isDark(context) ? darkCard : lightCard;

  static Color surface(BuildContext context) =>
      isDark(context) ? darkSurface : lightBackground;

  static Color border(BuildContext context) =>
      isDark(context) ? darkBorder : lightBorder;

  static Color textMain(BuildContext context) =>
      isDark(context) ? darkTextPrimary : textPrimary;

  static Color textSub(BuildContext context) =>
      isDark(context) ? darkTextSecondary : textSecondary;

  static Color accent(BuildContext context) =>
      isDark(context) ? sand : primary;

  static Color accentDark(BuildContext context) =>
      isDark(context) ? sand : primaryDark;

  static Color accentFill(BuildContext context) =>
      isDark(context) ? darkPrimaryFill : primary;

  static Color accentSoft(BuildContext context) =>
      isDark(context) ? darkPrimarySoft : primarySoft;

  static Color sandBg(BuildContext context) =>
      isDark(context) ? darkSandSoft : sandSoft;

  static Color warningBg(BuildContext context) =>
      isDark(context) ? darkWarningSoft : warningSoft;

  static Color dangerBg(BuildContext context) =>
      isDark(context) ? darkDangerSoft : dangerSoft;

  static Color infoBg(BuildContext context) =>
      isDark(context) ? darkInfoSoft : infoSoft;

  static Color secondaryBg(BuildContext context) =>
      isDark(context) ? const Color(0xFF1E2235) : secondarySoft;

  static Color successBg(BuildContext context) =>
      isDark(context) ? const Color(0xFF142B20) : successSoft;

  static Color keypad(BuildContext context) =>
      isDark(context) ? darkSurface : keypadButton;

  // Light Palette
  static const Color lightBackground = Color(0xFFF8FAFC);
  static const Color lightCard = Color(0xFFFFFFFF);
  static const Color lightBorder = Color(0xFFE2E8F0);
  static const Color divider = Color(0xFFCBD5E1);

  // Text Colors
  static const Color textPrimary = Color(0xFF0F172A);
  static const Color textSecondary = Color(0xFF64748B);
  static const Color textMuted = Color(0xFF94A3B8);
  static const Color textOnPrimary = Colors.white;

  // POS Custom Colors
  static const Color tableOccupied = Color(0xFFDC2626);
  static const Color tableAvailable = Color(0xFF16A34A);
  static const Color tableSelected = Color(0xFF2563EB);
  static const Color keypadButton = Color(0xFFF1F5F9);
  static const Color keypadPressed = Color(0xFFE2E8F0);
}

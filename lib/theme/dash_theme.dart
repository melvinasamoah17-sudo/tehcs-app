import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_theme.dart';

/// Day / night mode. Staff (with the admin) and customers each have their own
/// choice, saved on the device. It applies while they are signed in
/// ([staffSession] or [customerSession]); sign-in screens are always day.
class ThemeController {
  static const _prefKey = 'dash_dark_mode';
  static const _customerKey = 'customer_dark_mode';

  /// What the admin/staff picked (persisted).
  static final darkPreferred = ValueNotifier<bool>(false);

  /// What the customer picked (persisted).
  static final customerDark = ValueNotifier<bool>(false);

  /// True while the admin/staff portal is open.
  static final staffSession = ValueNotifier<bool>(false);

  /// True while the customer's main screen is open.
  static final customerSession = ValueNotifier<bool>(false);

  /// Night mode is actually on right now.
  static bool get isDark => staffSession.value
      ? darkPreferred.value
      : customerSession.value && customerDark.value;

  /// Rebuilds when any of them changes.
  static final Listenable changes = Listenable.merge(
      [darkPreferred, staffSession, customerDark, customerSession]);

  static Future<void> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      darkPreferred.value = p.getBool(_prefKey) ?? false;
      customerDark.value = p.getBool(_customerKey) ?? false;
    } catch (_) {}
  }

  static Future<void> toggle() async {
    final staff = staffSession.value;
    final choice = staff ? darkPreferred : customerDark;
    choice.value = !choice.value;
    try {
      final p = await SharedPreferences.getInstance();
      await p.setBool(staff ? _prefKey : _customerKey, choice.value);
    } catch (_) {}
  }
}

/// Colours that follow day/night. Use these instead of AppTheme.white /
/// offWhite / border / navyDark-as-text.
class Dash {
  static bool get _d => ThemeController.isDark;

  // Night palette (deep navy, in the TEHCS brand family)
  static const _nightBg = Color(0xFF0A1326);
  static const _nightCard = Color(0xFF14213D);
  static const _nightField = Color(0xFF1B2A4A);
  static const _nightBorder = Color(0xFF263A63);
  static const _nightAccent = Color(0xFF8FB4FF);

  /// Page background.
  static Color get bg => _d ? _nightBg : const Color(0xFFF3F5F9);

  /// Cards, sheets, list rows.
  static Color get card => _d ? _nightCard : AppTheme.white;

  /// Inputs, chips, subtle fills.
  static Color get field => _d ? _nightField : AppTheme.offWhite;

  static Color get border => _d ? _nightBorder : AppTheme.border;

  /// Main text.
  static Color get text => _d ? Colors.white : AppTheme.navyDark;

  /// Secondary text.
  static Color get textMid => _d ? const Color(0xFFB6C2D9) : AppTheme.textMid;

  /// Hints, captions.
  static Color get textMute => _d ? const Color(0xFF7D8BA6) : AppTheme.textMute;

  /// Brand navy used for icons/labels/links; brightened at night so it
  /// stays readable on dark cards.
  static Color get accent => _d ? _nightAccent : AppTheme.navy;

  /// Customer page backgrounds: off-white and plain white by day.
  static Color get page => _d ? _nightBg : AppTheme.offWhite;
  static Color get plain => _d ? _nightBg : AppTheme.white;

  /// Search boxes and tiles.
  static Color get light => _d ? _nightField : AppTheme.light;

  /// Navy buttons and bubbles with white on them.
  static Color get fill => _d ? const Color(0xFF34509E) : AppTheme.navy;

  /// Dark navy panels with white on them.
  static Color get panel => _d ? _nightField : AppTheme.navyDark;

  // Text and icons in the other brand colours, brightened at night.
  static Color get blue => _d ? const Color(0xFF6DB3F2) : AppTheme.blue;
  static Color get gold => _d ? AppTheme.gold : AppTheme.goldDark;
  static Color get red => _d ? const Color(0xFFFF8078) : AppTheme.red;
  static Color get green =>
      _d ? const Color(0xFF4ADE80) : const Color(0xFF15803D);

  /// Any other colour used for text or icons on a card.
  static Color on(Color c) => _d ? Color.lerp(c, Colors.white, .45)! : c;

  /// Bottom bar / header surfaces.
  static Color get bar => _d ? const Color(0xFF0F1B33) : AppTheme.white;

  static Color get shadow => _d
      ? Colors.black.withValues(alpha: .35)
      : Colors.black.withValues(alpha: .05);
}

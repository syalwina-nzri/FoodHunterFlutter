import 'package:flutter/material.dart';

/// Colors ported from res/values/colors.xml and the drawable shapes.
class AppColors {
  static const primary = Color(0xFF2E7D32);
  static const primaryDark = Color(0xFF1B5E20);
  static const primaryLight = Color(0xFF4CAF50);
  static const loginBackground = Color(0xFF1A2A1A);
  static const textPrimary = Color(0xFF212121);
  static const textSecondary = Color(0xFF757575);
  static const gray50 = Color(0xFFFAFAFA);
  static const gray100 = Color(0xFFF5F5F5);
  static const gray200 = Color(0xFFE0E0E0);
  static const gray300 = Color(0xFFD1D5DB);
  static const logoutRed = Color(0xFFD32F2F);
  static const orangeGold = Color(0xFFE67E22);
  static const profileBackground = Color(0xFFF1F5F9);
  static const tabInactive = Color(0xFF9CA3AF);
  static const menuBlue = Color(0xFF1D4ED8);
  static const star = Color(0xFFF59E0B);
  static const tagRed = Color(0xFFE74C3C);
  static const tagGreen = Color(0xFF27AE60);
  static const tagGold = Color(0xFFF39C12);
  static const tagBlue = Color(0xFF3498DB);
  static const tagPurple = Color(0xFF9B59B6);
  static const tagTeal = Color(0xFF1ABC9C);
  static const notificationUnread = Color(0xFFF0F8FF);
}

/// Default location used when GPS is unavailable (UiTM Shah Alam).
const double kDefaultLat = 3.0687; // UiTM Shah Alam campus
const double kDefaultLng = 101.4996;

class AppTheme {
  static ThemeData get light {
    final scheme = ColorScheme.fromSeed(
      seedColor: AppColors.primary,
      primary: AppColors.primary,
      brightness: Brightness.light,
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: Colors.white,
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        elevation: 0,
        centerTitle: false,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          minimumSize: const Size.fromHeight(50),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.gray100,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: Colors.white,
        indicatorColor: AppColors.primary.withValues(alpha: 0.12),
        labelTextStyle: WidgetStateProperty.resolveWith((s) => TextStyle(
              fontSize: 12,
              color: s.contains(WidgetState.selected)
                  ? AppColors.primary
                  : AppColors.textSecondary,
            )),
      ),
    );
  }
}

/// Crowd level helpers: "low" | "moderate" | "high".
class Crowd {
  static const low = 'low';
  static const moderate = 'moderate';
  static const high = 'high';

  static String label(String c) => switch (c) {
        moderate => 'Moderate',
        high => 'High Crowd',
        _ => 'Low Crowd',
      };

  static String labelWithEmoji(String c) => switch (c) {
        moderate => 'Moderate 😐',
        high => 'High Crowd 😰',
        _ => 'Low Crowd 😊',
      };

  static Color color(String c) => switch (c) {
        moderate => const Color(0xFFF59E0B),
        high => const Color(0xFFEF4444),
        _ => const Color(0xFF22C55E),
      };

  static Color background(String c) => switch (c) {
        moderate => const Color(0xFFFEF3C7),
        high => const Color(0xFFFEE2E2),
        _ => const Color(0xFFDCFCE7),
      };

  /// Hue for Google Map markers.
  static double markerHue(String c) => switch (c) {
        moderate => 30.0, // orange
        high => 0.0, // red
        _ => 120.0, // green
      };

  static int score(String c) => switch (c) {
        moderate => 2,
        high => 3,
        _ => 1,
      };

  /// Weighted average of report scores -> level (same thresholds as Android).
  static String fromAverage(double avg) {
    if (avg < 1.5) return low;
    if (avg < 2.5) return moderate;
    return high;
  }
}

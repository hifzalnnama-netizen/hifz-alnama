import 'package:flutter/material.dart';

// The only place for app colours. Sampled from the presentation (page 14), so they are close, not exact.
class AppColors {
  static const olive = Color(0xFF5E6E3C);
  static const darkGreen = Color(0xFF529470); // same green as the individual card
  static const lightGreen = Color(0xFFA2BE66); // same green as the restaurant card
  static const orange = Color(0xFFFBA867); // same orange as the charity card
  static const mint = Color(0xFFE3F1E4);
  static const offWhite = Color(0xFFF9F9F1); // warm cream behind the content
  static const text = Color(0xFF262820);

  // role cards on the start screen: background and the text on top of it
  static const restaurantCard = lightGreen;
  static const charityCard = orange;
  static const individualCard = darkGreen;
  static const onRestaurantCard = text;
  static const onCharityCard = text;
  static const onIndividualCard = Color(0xFFF9F9F0);
  static const secondary = Color(0xFF8E8E93); // iOS secondary label
  static const separator = Color(0xFFD1D1D6); // iOS separator
}

/// Material widgets styled to look and behave like an iPhone app:
/// iOS transitions and swipe-back, bouncing scroll, chevron back button,
/// 17pt semibold buttons, 10-12pt rounded corners and hairline borders.
ThemeData buildTheme() {
  const radius = 12.0;
  final fieldBorder = OutlineInputBorder(
    borderRadius: BorderRadius.circular(10),
    borderSide: const BorderSide(color: AppColors.separator, width: 0.6),
  );
  final buttonShape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius));
  const buttonText = TextStyle(fontFamily: 'PlexArabic', fontSize: 17, fontWeight: FontWeight.w700);

  return ThemeData(
    useMaterial3: true,
    platform: TargetPlatform.iOS,
    fontFamily: 'PlexArabic',
    colorScheme: ColorScheme.fromSeed(seedColor: AppColors.olive, primary: AppColors.olive, surface: Colors.white),
    scaffoldBackgroundColor: AppColors.offWhite,
    // iOS has no ink ripple, only a light highlight
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.black.withValues(alpha: 0.05),
    textTheme: const TextTheme(
      bodyLarge: TextStyle(fontSize: 17, color: AppColors.text),
      bodyMedium: TextStyle(fontSize: 15, color: AppColors.text, height: 1.45),
      bodySmall: TextStyle(fontSize: 13, color: AppColors.secondary),
      titleMedium: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
      labelLarge: TextStyle(fontSize: 17, fontWeight: FontWeight.w500),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: Color(0xF2FFFFFF),
      surfaceTintColor: Colors.transparent,
      foregroundColor: AppColors.olive,
      centerTitle: true,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleTextStyle: TextStyle(fontFamily: 'PlexArabic', fontSize: 17, fontWeight: FontWeight.w700, color: AppColors.text),
      shape: Border(bottom: BorderSide(color: AppColors.separator, width: 0.5)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      hintStyle: const TextStyle(color: Color(0xFFAEAEB2), fontSize: 16),
      border: fieldBorder,
      enabledBorder: fieldBorder,
      focusedBorder: fieldBorder.copyWith(borderSide: const BorderSide(color: AppColors.olive, width: 1.2)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: AppColors.olive,
        foregroundColor: Colors.white,
        disabledBackgroundColor: AppColors.olive.withValues(alpha: 0.4),
        elevation: 0,
        minimumSize: const Size.fromHeight(50),
        shape: buttonShape,
        textStyle: buttonText,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(elevation: 0, shape: buttonShape, textStyle: buttonText.copyWith(fontSize: 15)),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.olive,
        side: const BorderSide(color: AppColors.olive, width: 1),
        minimumSize: const Size(0, 46),
        shape: buttonShape,
        textStyle: buttonText.copyWith(fontSize: 15),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: AppColors.olive,
        textStyle: const TextStyle(fontFamily: 'PlexArabic', fontSize: 15, fontWeight: FontWeight.w500),
      ),
    ),
    cardTheme: CardThemeData(
      color: Colors.white,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Color(0xFFE5E5EA), width: 0.6),
      ),
    ),
    // iOS tab bar: white, hairline on top, no pill behind the selected icon
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: const Color(0xF7FFFFFF),
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      height: 58,
      indicatorColor: Colors.transparent,
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(color: states.contains(WidgetState.selected) ? AppColors.olive : AppColors.secondary, size: 25),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => TextStyle(
          fontFamily: 'PlexArabic',
          fontSize: 10.5,
          fontWeight: FontWeight.w500,
          color: states.contains(WidgetState.selected) ? AppColors.olive : AppColors.secondary,
        ),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: const Color(0xFFF9F9F9),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      titleTextStyle: const TextStyle(fontFamily: 'PlexArabic', fontSize: 17, fontWeight: FontWeight.w700, color: AppColors.text),
      contentTextStyle: const TextStyle(fontFamily: 'PlexArabic', fontSize: 14, color: AppColors.text),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(14))),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      contentTextStyle: const TextStyle(fontFamily: 'PlexArabic', fontSize: 14, color: Colors.white),
    ),
    dividerTheme: const DividerThemeData(color: AppColors.separator, thickness: 0.5, space: 1),
    listTileTheme: const ListTileThemeData(iconColor: AppColors.olive),
    switchTheme: SwitchThemeData(
      trackColor: WidgetStateProperty.resolveWith((states) => states.contains(WidgetState.selected) ? const Color(0xFF34C759) : null),
    ),
  );
}

import 'package:flutter/material.dart';

/// Clean, open theme inspired by MongoDB Compass: soft dividers, no heavy
/// box borders, restrained color, generous spacing, compact controls.
class AppTheme {
  static const _accent = Color(0xFF00684A); // deep teal-green
  static const _accentDark = Color(0xFF00ED64); // bright green for dark mode

  static const _lightSurface = Color(0xFFFFFFFF);
  static const _lightPanel = Color(0xFFF9FAFB);
  static const _lightSubtle = Color(0xFFF3F4F6);
  static const _lightDivider = Color(0xFFE5E7EB);
  static const _lightText = Color(0xFF111827);
  static const _lightMuted = Color(0xFF6B7280);

  static const _darkSurface = Color(0xFF1B1B1F);
  static const _darkPanel = Color(0xFF212126);
  static const _darkSubtle = Color(0xFF2A2A31);
  static const _darkDivider = Color(0xFF2F2F37);
  static const _darkText = Color(0xFFE5E7EB);
  static const _darkMuted = Color(0xFF9CA3AF);

  static ThemeData light() => _build(
    brightness: Brightness.light,
    surface: _lightSurface,
    panel: _lightPanel,
    subtle: _lightSubtle,
    divider: _lightDivider,
    text: _lightText,
    muted: _lightMuted,
    accent: _accent,
  );

  static ThemeData dark() => _build(
    brightness: Brightness.dark,
    surface: _darkSurface,
    panel: _darkPanel,
    subtle: _darkSubtle,
    divider: _darkDivider,
    text: _darkText,
    muted: _darkMuted,
    accent: _accentDark,
  );

  static ThemeData _build({
    required Brightness brightness,
    required Color surface,
    required Color panel,
    required Color subtle,
    required Color divider,
    required Color text,
    required Color muted,
    required Color accent,
  }) {
    final base = brightness == Brightness.light
        ? ThemeData.light(useMaterial3: true)
        : ThemeData.dark(useMaterial3: true);

    final colorScheme = ColorScheme.fromSeed(
      seedColor: accent,
      brightness: brightness,
      surface: surface,
    );

    return base.copyWith(
      brightness: brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: surface,
      canvasColor: surface,
      dividerColor: divider,
      dividerTheme: DividerThemeData(color: divider, thickness: 1, space: 1),
      iconTheme: IconThemeData(color: muted, size: 18),
      textTheme: base.textTheme.apply(bodyColor: text, displayColor: text),
      splashFactory: NoSplash.splashFactory,
      inputDecorationTheme: InputDecorationTheme(
        isDense: true,
        filled: true,
        fillColor: subtle,
        hintStyle: TextStyle(color: muted, fontSize: 13),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 10,
          vertical: 10,
        ),
        border: OutlineInputBorder(
          borderSide: BorderSide(color: divider, width: 1),
          borderRadius: BorderRadius.circular(6),
        ),
        enabledBorder: OutlineInputBorder(
          borderSide: BorderSide(color: divider, width: 1),
          borderRadius: BorderRadius.circular(6),
        ),
        focusedBorder: OutlineInputBorder(
          borderSide: BorderSide(color: accent, width: 1.2),
          borderRadius: BorderRadius.circular(6),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: accent,
          foregroundColor: brightness == Brightness.light
              ? Colors.white
              : Colors.black,
          elevation: 0,
          textStyle: const TextStyle(fontWeight: FontWeight.w500, fontSize: 13),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: text,
          side: BorderSide(color: divider),
          textStyle: const TextStyle(fontWeight: FontWeight.w500, fontSize: 13),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: accent,
          textStyle: const TextStyle(fontWeight: FontWeight.w500, fontSize: 13),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        ),
      ),
      tabBarTheme: TabBarThemeData(
        indicatorColor: accent,
        labelColor: text,
        unselectedLabelColor: muted,
        labelStyle: const TextStyle(fontWeight: FontWeight.w500, fontSize: 13),
        unselectedLabelStyle: const TextStyle(
          fontWeight: FontWeight.w400,
          fontSize: 13,
        ),
        dividerColor: divider,
        indicator: UnderlineTabIndicator(
          borderSide: BorderSide(color: accent, width: 2),
        ),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: muted,
        textColor: text,
        dense: true,
        horizontalTitleGap: 10,
        minVerticalPadding: 6,
        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 0),
      ),
      extensions: [
        _CuurlSurfaces(
          panel: panel,
          subtle: subtle,
          muted: muted,
          accent: accent,
        ),
      ],
    );
  }
}

@immutable
class _CuurlSurfaces extends ThemeExtension<_CuurlSurfaces> {
  final Color panel;
  final Color subtle;
  final Color muted;
  final Color accent;

  const _CuurlSurfaces({
    required this.panel,
    required this.subtle,
    required this.muted,
    required this.accent,
  });

  @override
  _CuurlSurfaces copyWith({
    Color? panel,
    Color? subtle,
    Color? muted,
    Color? accent,
  }) => _CuurlSurfaces(
    panel: panel ?? this.panel,
    subtle: subtle ?? this.subtle,
    muted: muted ?? this.muted,
    accent: accent ?? this.accent,
  );

  @override
  _CuurlSurfaces lerp(ThemeExtension<_CuurlSurfaces>? other, double t) {
    if (other is! _CuurlSurfaces) return this;
    return _CuurlSurfaces(
      panel: Color.lerp(panel, other.panel, t)!,
      subtle: Color.lerp(subtle, other.subtle, t)!,
      muted: Color.lerp(muted, other.muted, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
    );
  }
}

extension AppSurfaces on ThemeData {
  Color get panelColor => extension<_CuurlSurfaces>()!.panel;
  Color get subtleColor => extension<_CuurlSurfaces>()!.subtle;
  Color get mutedColor => extension<_CuurlSurfaces>()!.muted;
  Color get accentColor => extension<_CuurlSurfaces>()!.accent;
}

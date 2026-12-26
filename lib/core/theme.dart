import 'package:material_ui/material_ui.dart';

class MaterialYouSeedOption {
  final String id;
  final String labelAr;
  final String labelEn;
  final Color previewColor;
  final bool isDynamicWallpaper;

  const MaterialYouSeedOption({
    required this.id,
    required this.labelAr,
    required this.labelEn,
    required this.previewColor,
    this.isDynamicWallpaper = false,
  });
}

/// Material You (Material 3 Dynamic Color) & Vivid semantic color engine
/// for **Router Wizard** with bundled `Nizar_Cocon_Kurdish` typography.
class VividPalette {
  // Curated Material You Seed Palettes (plus Android 12+ Wallpaper Dynamic)
  static const String seedDynamicId = 'dynamic';
  static const Color defaultMaterialYouSeed = Color(0xFF6750A4); // Expressive M3 Indigo-Violet

  static const List<MaterialYouSeedOption> seedOptions = [
    MaterialYouSeedOption(
      id: seedDynamicId,
      labelAr: 'ألوان الخلفية (تلقائي)',
      labelEn: 'Wallpaper Dynamic',
      previewColor: Color(0xFF6750A4),
      isDynamicWallpaper: true,
    ),
    MaterialYouSeedOption(
      id: 'indigo',
      labelAr: 'بنفسجي بيكسل',
      labelEn: 'Pixel Indigo',
      previewColor: Color(0xFF5E5CE6),
    ),
    MaterialYouSeedOption(
      id: 'crimson',
      labelAr: 'أحمر قرمزي',
      labelEn: 'Vivid Crimson',
      previewColor: Color(0xFFE60039),
    ),
    MaterialYouSeedOption(
      id: 'emerald',
      labelAr: 'أخضر نعناعي',
      labelEn: 'Mint Emerald',
      previewColor: Color(0xFF00A86B),
    ),
    MaterialYouSeedOption(
      id: 'ocean',
      labelAr: 'أزرق محيطي',
      labelEn: 'Ocean Sky',
      previewColor: Color(0xFF0089D6),
    ),
    MaterialYouSeedOption(
      id: 'amber',
      labelAr: 'كهرماني دافئ',
      labelEn: 'Sunset Gold',
      previewColor: Color(0xFFE07A00),
    ),
  ];

  static Color seedColorForId(String id, {Color? systemWallpaperSeed}) {
    if (id == seedDynamicId) {
      return systemWallpaperSeed ?? defaultMaterialYouSeed;
    }
    for (final opt in seedOptions) {
      if (opt.id == id) return opt.previewColor;
    }
    return defaultMaterialYouSeed;
  }

  // Semantic vivid accent tokens (retained for status indicators & charts)
  static const Color crimson = Color(0xFFFF1744);
  static const Color coral = Color(0xFFFF5277);
  static const Color deepRed = Color(0xFFC50E29);
  static const Color cyan = Color(0xFF00C2E0);
  static const Color electricBlue = Color(0xFF2979FF);
  static const Color violet = Color(0xFF7C4DFF);
  static const Color magenta = Color(0xFFD500F9);
  static const Color emerald = Color(0xFF00C853);
  static const Color amber = Color(0xFFFF9F00);
  static const Color orange = Color(0xFFFF6D00);
  static const Color rose = Color(0xFFFF1744);

  // Fallback surface tokens for custom modal sheets
  static const Color darkBg = Color(0xFF10131C);
  static const Color darkSurface = Color(0xFF161A26);
  static const Color darkCard = Color(0xFF1D2231);
  static const Color darkBorder = Color(0xFF2D3448);

  static const Color lightBg = Color(0xFFF6F7FC);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightCard = Color(0xFFFFFFFF);
  static const Color lightBorder = Color(0xFFE2E6F2);

  // Expressive gradients (VividGradientCard adapts heroGradient to active Material You scheme!)
  static const LinearGradient heroGradient = LinearGradient(
    colors: [Color(0xFF6750A4), Color(0xFF7C4DFF), Color(0xFFE040FB)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static LinearGradient dynamicHeroGradient(ColorScheme scheme) {
    final isDark = scheme.brightness == Brightness.dark;
    return LinearGradient(
      colors: isDark
          ? [
              Color.lerp(scheme.primaryContainer, scheme.primary, 0.35)!,
              Color.lerp(scheme.tertiaryContainer, scheme.tertiary, 0.35)!,
            ]
          : [
              scheme.primary,
              Color.lerp(scheme.primary, scheme.tertiary, 0.65)!,
            ],
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
    );
  }

  static const LinearGradient cyanGradient = LinearGradient(
    colors: [Color(0xFF0097B2), Color(0xFF2979FF)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient emeraldGradient = LinearGradient(
    colors: [Color(0xFF00A86B), Color(0xFF00897B)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient violetGradient = LinearGradient(
    colors: [Color(0xFF6750A4), Color(0xFF9C27B0)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient amberGradient = LinearGradient(
    colors: [Color(0xFFE67E00), Color(0xFFD84315)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const String appFontFamily = 'NizarCoconKurdish';
  static const List<String> appFontFallback = ['Roboto', 'sans-serif'];

  static ThemeData buildMaterialYouTheme({
    required Brightness brightness,
    Color seedColor = defaultMaterialYouSeed,
  }) {
    final scheme = ColorScheme.fromSeed(
      seedColor: seedColor,
      brightness: brightness,
      dynamicSchemeVariant: DynamicSchemeVariant.vibrant,
    );
    final isDark = brightness == Brightness.dark;

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      fontFamily: appFontFamily,
      fontFamilyFallback: appFontFallback,
      colorScheme: scheme,
      scaffoldBackgroundColor: scheme.surface,
      cardTheme: CardThemeData(
        color: isDark ? scheme.surfaceContainerLow : scheme.surfaceContainerLowest,
        surfaceTintColor: scheme.surfaceTint,
        elevation: 0,
        margin: const EdgeInsets.symmetric(vertical: 4),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(26),
          side: BorderSide(
            color: scheme.outlineVariant.withValues(alpha: isDark ? 0.55 : 0.75),
            width: 1,
          ),
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 2,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontFamily: appFontFamily,
          fontFamilyFallback: appFontFallback,
          fontSize: 21,
          fontWeight: FontWeight.w800,
          color: scheme.onSurface,
          letterSpacing: -0.2,
        ),
        iconTheme: IconThemeData(color: scheme.onSurface),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surfaceContainerHighest.withValues(alpha: isDark ? 0.55 : 0.65),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(20),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(20),
          borderSide: BorderSide(
            color: scheme.outlineVariant.withValues(alpha: 0.7),
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(20),
          borderSide: BorderSide(color: scheme.primary, width: 2),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: scheme.primary,
          foregroundColor: scheme.onPrimary,
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 15),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          textStyle: const TextStyle(
            fontFamily: appFontFamily,
            fontFamilyFallback: appFontFallback,
            fontSize: 15,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: scheme.primary,
          side: BorderSide(color: scheme.outline.withValues(alpha: 0.6)),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
          ),
        ),
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.7)),
      ),
      switchTheme: SwitchThemeData(
        thumbIcon: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const Icon(Icons.check_rounded, size: 15);
          }
          return null;
        }),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: scheme.surfaceContainerHigh,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(28),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: scheme.surfaceContainerHigh,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: scheme.surfaceContainer,
        surfaceTintColor: Colors.transparent,
        indicatorColor: scheme.secondaryContainer,
        indicatorShape: const StadiumBorder(),
        height: 74,
        elevation: 0,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontFamily: appFontFamily,
            fontFamilyFallback: appFontFallback,
            fontSize: 11.5,
            fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
            color: selected ? scheme.onSurface : scheme.onSurfaceVariant,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            color: selected
                ? scheme.onSecondaryContainer
                : scheme.onSurfaceVariant,
            size: selected ? 24 : 22,
          );
        }),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
      dividerTheme: DividerThemeData(
        color: scheme.outlineVariant.withValues(alpha: 0.45),
        thickness: 1,
      ),
    );
  }

  static ThemeData darkTheme({Color seedColor = defaultMaterialYouSeed}) =>
      buildMaterialYouTheme(
        brightness: Brightness.dark,
        seedColor: seedColor,
      );

  static ThemeData lightTheme({Color seedColor = defaultMaterialYouSeed}) =>
      buildMaterialYouTheme(
        brightness: Brightness.light,
        seedColor: seedColor,
      );
}

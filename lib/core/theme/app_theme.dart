import 'package:material_ui/material_ui.dart';

/// Custom semantic tokens for Whistle-Chat's modern layered glass & obsidian
/// aesthetic across dark and light modes.
@immutable
class WhistlePalette extends ThemeExtension<WhistlePalette> {
  const WhistlePalette({
    required this.canvasBg,
    required this.panelBg,
    required this.elevatedBg,
    required this.subtleBorder,
    required this.incomingBubble,
    required this.composerBg,
    required this.railBg,
    required this.ambientGlowPrimary,
    required this.ambientGlowSecondary,
  });

  final Color canvasBg;
  final Color panelBg;
  final Color elevatedBg;
  final Color subtleBorder;
  final Color incomingBubble;
  final Color composerBg;
  final Color railBg;
  final Color ambientGlowPrimary;
  final Color ambientGlowSecondary;

  static const dark = WhistlePalette(
    canvasBg: Color(0xFF060A13),
    panelBg: Color(0xFF0C1220),
    elevatedBg: Color(0xFF131C2E),
    subtleBorder: Color(0x18FFFFFF),
    incomingBubble: Color(0xFF151F33),
    composerBg: Color(0xFF121B2D),
    railBg: Color(0xFF080D18),
    ambientGlowPrimary: Color(0x2406B6D4),
    ambientGlowSecondary: Color(0x1E6366F1),
  );

  static const light = WhistlePalette(
    canvasBg: Color(0xFFF3F6FB),
    panelBg: Color(0xFFFFFFFF),
    elevatedBg: Color(0xFFF8FAFE),
    subtleBorder: Color(0x140F172A),
    incomingBubble: Color(0xFFFFFFFF),
    composerBg: Color(0xFFFFFFFF),
    railBg: Color(0xFFEDF2F9),
    ambientGlowPrimary: Color(0x1A06B6D4),
    ambientGlowSecondary: Color(0x146366F1),
  );

  @override
  WhistlePalette copyWith({
    Color? canvasBg,
    Color? panelBg,
    Color? elevatedBg,
    Color? subtleBorder,
    Color? incomingBubble,
    Color? composerBg,
    Color? railBg,
    Color? ambientGlowPrimary,
    Color? ambientGlowSecondary,
  }) {
    return WhistlePalette(
      canvasBg: canvasBg ?? this.canvasBg,
      panelBg: panelBg ?? this.panelBg,
      elevatedBg: elevatedBg ?? this.elevatedBg,
      subtleBorder: subtleBorder ?? this.subtleBorder,
      incomingBubble: incomingBubble ?? this.incomingBubble,
      composerBg: composerBg ?? this.composerBg,
      railBg: railBg ?? this.railBg,
      ambientGlowPrimary: ambientGlowPrimary ?? this.ambientGlowPrimary,
      ambientGlowSecondary: ambientGlowSecondary ?? this.ambientGlowSecondary,
    );
  }

  @override
  WhistlePalette lerp(WhistlePalette? other, double t) {
    if (other is! WhistlePalette) return this;
    return WhistlePalette(
      canvasBg: Color.lerp(canvasBg, other.canvasBg, t)!,
      panelBg: Color.lerp(panelBg, other.panelBg, t)!,
      elevatedBg: Color.lerp(elevatedBg, other.elevatedBg, t)!,
      subtleBorder: Color.lerp(subtleBorder, other.subtleBorder, t)!,
      incomingBubble: Color.lerp(incomingBubble, other.incomingBubble, t)!,
      composerBg: Color.lerp(composerBg, other.composerBg, t)!,
      railBg: Color.lerp(railBg, other.railBg, t)!,
      ambientGlowPrimary:
          Color.lerp(ambientGlowPrimary, other.ambientGlowPrimary, t)!,
      ambientGlowSecondary:
          Color.lerp(ambientGlowSecondary, other.ambientGlowSecondary, t)!,
    );
  }
}

extension WhistleThemeExt on BuildContext {
  WhistlePalette get palette =>
      Theme.of(this).extension<WhistlePalette>() ?? WhistlePalette.dark;
}

/// Whistle-Chat modern design system: luminous cyan-to-indigo gradients,
/// obsidian layered glass panels, and crisp elevated light mode.
abstract final class AppTheme {
  static const Color brandSeed = Color(0xFF06B6D4);
  static const Color brandAccent = Color(0xFF14B8A6);
  static const Color brandIndigo = Color(0xFF3B82F6);
  static const Color onlineGreen = Color(0xFF22C55E);
  static const Color e2eeBadgeColor = Color(0xFF10B981);
  static const Color disappearingAmber = Color(0xFFF59E0B);

  static const LinearGradient brandGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF06B6D4), Color(0xFF0EA5E9), Color(0xFF4F46E5)],
  );

  static const LinearGradient outgoingBubbleGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF0891B2), Color(0xFF0284C7), Color(0xFF2563EB)],
  );

  static const List<List<Color>> _avatarPalettes = [
    [Color(0xFF06B6D4), Color(0xFF3B82F6)], // Ocean
    [Color(0xFF10B981), Color(0xFF0D9488)], // Emerald
    [Color(0xFF8B5CF6), Color(0xFFEC4899)], // Orchid
    [Color(0xFFF97316), Color(0xFFEF4444)], // Sunset
    [Color(0xFF6366F1), Color(0xFF06B6D4)], // Aurora
    [Color(0xFFEC4899), Color(0xFFF59E0B)], // Coral
  ];

  static LinearGradient avatarGradientFor(String seed) {
    final hash = seed.codeUnits.fold<int>(0, (acc, c) => (acc * 31 + c) & 0x7FFFFFFF);
    final colors = _avatarPalettes[hash % _avatarPalettes.length];
    return LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: colors,
    );
  }

  static ThemeData light() {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: brandSeed,
      brightness: Brightness.light,
      surface: const Color(0xFFFFFFFF),
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      extensions: const [WhistlePalette.light],
      scaffoldBackgroundColor: WhistlePalette.light.canvasBg,
      appBarTheme: AppBarTheme(
        backgroundColor: WhistlePalette.light.panelBg,
        foregroundColor: colorScheme.onSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: WhistlePalette.light.panelBg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: WhistlePalette.light.subtleBorder),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: WhistlePalette.light.panelBg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(color: WhistlePalette.light.subtleBorder),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: WhistlePalette.light.panelBg,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: const Color(0xFFF1F5FA),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: WhistlePalette.light.subtleBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: WhistlePalette.light.subtleBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: brandSeed, width: 1.6),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      ),
      dividerTheme: DividerThemeData(
        color: WhistlePalette.light.subtleBorder,
        thickness: 1,
      ),
    );
  }

  static ThemeData dark() {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: brandSeed,
      brightness: Brightness.dark,
      surface: WhistlePalette.dark.panelBg,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      extensions: const [WhistlePalette.dark],
      scaffoldBackgroundColor: WhistlePalette.dark.canvasBg,
      appBarTheme: AppBarTheme(
        backgroundColor: WhistlePalette.dark.panelBg,
        foregroundColor: colorScheme.onSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: WhistlePalette.dark.panelBg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: WhistlePalette.dark.subtleBorder),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: WhistlePalette.dark.elevatedBg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(color: WhistlePalette.dark.subtleBorder),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: WhistlePalette.dark.panelBg,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: WhistlePalette.dark.elevatedBg,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: WhistlePalette.dark.subtleBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: WhistlePalette.dark.subtleBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: brandSeed, width: 1.6),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      ),
      dividerTheme: DividerThemeData(
        color: WhistlePalette.dark.subtleBorder,
        thickness: 1,
      ),
    );
  }
}

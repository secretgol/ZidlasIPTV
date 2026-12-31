import 'package:flutter/material.dart';
import 'l10n.dart';

// Default palette: Zümrüt Gece — derin gece laciverti & zümrüt yeşili
const kBg = Color(0xFF0B0E17);
const kPanel = Color(0xFF131826);
const kSurface = Color(0xFF181E30);
const kSurface2 = Color(0xFF1E263B);
const kBorder = Color(0x1AFFFFFF); // rgba(255,255,255,0.10)
const kBorderSoft = Color(0x0FFFFFFF); // rgba(255,255,255,0.06)

const kCyan = Color(0xFF10B981); // Primary accent (Zümrüt Gece default)
const kGold = Color(0xFFD9BC84);
const kGoldInk = Color(0xFF17130A);
const kLive = Color(0xFFEF4444);
const kOk = Color(0xFF34D399);
const kText = Color(0xFFF2F4F8);
const kTextSoft = Color(0xFFC6CCDA);
const kTextMuted = Color(0xFF8B93A7);

// Alias kept for compatibility
const kAccent = kCyan;

class AppThemeSpec {
  final String id, name, subtitle;
  final Color bg, panel, surface2, accent, onAccent;
  const AppThemeSpec({
    required this.id,
    required this.name,
    required this.subtitle,
    required this.bg,
    required this.panel,
    required this.surface2,
    required this.accent,
    required this.onAccent,
  });
}

const kAppThemes = <AppThemeSpec>[
  AppThemeSpec(
    id: 'liquid_glass',
    name: 'Liquid Glass (tvOS 26)',
    subtitle: 'Translucent refractive glass, twilight aurora & luminous focus rim',
    bg: Color(0xFF070D19),
    panel: Color(0xFF121C30),
    surface2: Color(0xFF1C2A45),
    accent: Color(0xFF56CCF2),
    onAccent: Color(0xFF04131E),
  ),
  AppThemeSpec(
    id: 'tvos_glass',
    name: 'tvOS Glass',
    subtitle: 'Frosted glass top bar, deep night blue & white focus glow',
    bg: Color(0xFF0A0F1D),
    panel: Color(0xFF131B2E),
    surface2: Color(0xFF1D2842),
    accent: Color(0xFF38BDF8),
    onAccent: Color(0xFF06131F),
  ),
  AppThemeSpec(
    id: 'emerald_night',
    name: 'Emerald Night',
    subtitle: 'Deep midnight navy & emerald green',
    bg: Color(0xFF0B0E17),
    panel: Color(0xFF131826),
    surface2: Color(0xFF1E263B),
    accent: Color(0xFF10B981),
    onAccent: Color(0xFF041C13),
  ),
  AppThemeSpec(
    id: 'crimson',
    name: 'Crimson Cinema',
    subtitle: 'Matte charcoal & cinema crimson',
    bg: Color(0xFF0B0B0F),
    panel: Color(0xFF13131A),
    surface2: Color(0xFF20202D),
    accent: Color(0xFFE50914),
    onAccent: Colors.white,
  ),
  AppThemeSpec(
    id: 'midnight',
    name: 'Midnight Indigo',
    subtitle: 'Deep midnight navy & indigo accent',
    bg: Color(0xFF090B12),
    panel: Color(0xFF121624),
    surface2: Color(0xFF1B2135),
    accent: Color(0xFF6366F1),
    onAccent: Colors.white,
  ),
  AppThemeSpec(
    id: 'obsidian',
    name: 'Obsidian Cyan',
    subtitle: 'Original obsidian dark navy & bright cyan',
    bg: Color(0xFF05060B),
    panel: Color(0xFF0C0E16),
    surface2: Color(0xFF171B2A),
    accent: Color(0xFF22D3EE),
    onAccent: Color(0xFF03171B),
  ),
];

const kCustomAccentSwatches = <(String, int)>[
  ('Theme Default', 0),
  ('Emerald Green', 0xFF10B981),
  ('Bright Cyan', 0xFF22D3EE),
  ('Gold Amber', 0xFFF59E0B),
  ('Cinema Red', 0xFFEF4444),
  ('Amethyst Purple', 0xFFA855F7),
  ('Cobalt Blue', 0xFF3B82F6),
  ('Orange', 0xFFF97316),
  ('Fuchsia Pink', 0xFFEC4899),
];

bool isGlassTheme(String id) => id == 'tvos_glass' || id == 'liquid_glass';

bool isLiquidGlassTheme(String id) => id == 'liquid_glass';

BoxDecoration liquidGlassBox({
  Color? tint,
  double radius = 18,
  bool focused = false,
  Color? accent,
  double fillAlpha = 0.54,
}) {
  final base = tint ?? const Color(0xFF142038);
  final glow = accent ?? const Color(0xFF56CCF2);
  return BoxDecoration(
    gradient: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [
        Colors.white.withValues(alpha: focused ? 0.22 : 0.13),
        base.withValues(alpha: fillAlpha),
      ],
    ),
    borderRadius: BorderRadius.circular(radius),
    border: Border.all(
      color: focused ? Colors.white : Colors.white.withValues(alpha: 0.24),
      width: focused ? 2.4 : 1.1,
    ),
    boxShadow: focused
        ? [
            BoxShadow(color: glow.withValues(alpha: 0.45), blurRadius: 18, spreadRadius: 1),
            BoxShadow(color: Colors.white.withValues(alpha: 0.28), blurRadius: 10),
          ]
        : [
            BoxShadow(color: Colors.black.withValues(alpha: 0.30), blurRadius: 16, offset: const Offset(0, 6)),
          ],
  );
}

AppThemeSpec themeSpecById(String id) =>
    kAppThemes.where((t) => t.id == id).firstOrNull ?? kAppThemes.first;

ThemeData buildTheme([String themeId = 'tvos_glass', int customAccentHex = 0, String fontStyle = 'modern']) {
  final spec = themeSpecById(themeId);
  final bg = spec.bg;
  final panel = spec.panel;
  final s2 = spec.surface2;
  final accent = customAccentHex != 0 ? Color(customAccentHex) : spec.accent;
  final onAccent = customAccentHex != 0
      ? (accent.computeLuminance() > 0.45 ? const Color(0xFF061310) : Colors.white)
      : spec.onAccent;
  final isGlass = isGlassTheme(themeId);
  final isLiquid = isLiquidGlassTheme(themeId);
  final fontFamily = fontStyle == 'cinema' ? 'serif' : null;
  final bodyWeight = fontStyle == 'bold' ? FontWeight.w600 : FontWeight.w400;

  final scheme = ColorScheme.fromSeed(
    seedColor: accent,
    brightness: Brightness.dark,
  ).copyWith(
    primary: accent,
    onPrimary: onAccent,
    secondary: kGold,
    onSecondary: kGoldInk,
    surface: panel,
    onSurface: kText,
    error: kLive,
  );

  final focusSide = WidgetStateProperty.resolveWith<BorderSide?>((states) {
    if (states.contains(WidgetState.focused)) {
      return const BorderSide(color: Colors.white, width: 2.2);
    }
    return null;
  });

  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: scheme,
    scaffoldBackgroundColor: bg,
    canvasColor: panel,
    dividerColor: kBorderSoft,
    focusColor: accent.withValues(alpha: 0.34),
    hoverColor: accent.withValues(alpha: 0.14),
    highlightColor: accent.withValues(alpha: 0.22),
    textButtonTheme: TextButtonThemeData(
      style: ButtonStyle(side: focusSide),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: ButtonStyle(side: focusSide),
    ),
    listTileTheme: ListTileThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      selectedTileColor: accent.withValues(alpha: 0.16),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: bg,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      titleTextStyle: const TextStyle(
        color: kText,
        fontSize: 18,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.3,
      ),
    ),
    cardTheme: CardThemeData(
      color: isLiquid ? panel.withValues(alpha: 0.62) : (isGlass ? panel.withValues(alpha: 0.78) : panel),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(isLiquid ? 20 : (isGlass ? 18 : 14)),
        side: BorderSide(color: isLiquid ? Colors.white.withValues(alpha: 0.22) : (isGlass ? Colors.white.withValues(alpha: 0.14) : kBorder)),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: isLiquid ? panel.withValues(alpha: 0.90) : panel,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(isLiquid ? 22 : 18),
        side: BorderSide(color: isLiquid ? Colors.white.withValues(alpha: 0.24) : kBorder),
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: panel,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        side: BorderSide(color: kBorder),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: panel,
      indicatorColor: accent.withValues(alpha: 0.20),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => TextStyle(
          fontSize: 11,
          fontWeight: states.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500,
          color: states.contains(WidgetState.selected) ? accent : kTextMuted,
        ),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          color: states.contains(WidgetState.selected) ? accent : kTextMuted,
          size: 22,
        ),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: s2,
      selectedColor: accent.withValues(alpha: 0.24),
      checkmarkColor: accent,
      labelStyle: const TextStyle(color: kTextSoft, fontSize: 12.5, fontWeight: FontWeight.w500),
      side: const BorderSide(color: kBorderSoft),
      shape: const StadiumBorder(),
    ),
    inputDecorationTheme: InputDecorationTheme(
      isDense: true,
      filled: true,
      fillColor: s2,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      hintStyle: const TextStyle(color: kTextMuted, fontSize: kSearchBarFontSize),
      labelStyle: const TextStyle(color: kTextSoft, fontSize: kSearchBarFontSize),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(kSearchBarRadius),
        borderSide: const BorderSide(color: kBorder),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(kSearchBarRadius),
        borderSide: const BorderSide(color: kBorderSoft),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(kSearchBarRadius),
        borderSide: BorderSide(color: accent, width: 1.4),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: accent,
        foregroundColor: onAccent,
        textStyle: const TextStyle(fontWeight: FontWeight.w700),
        shape: const StadiumBorder(),
      ).copyWith(side: focusSide),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: kText,
        side: const BorderSide(color: kBorder),
        shape: const StadiumBorder(),
      ).copyWith(
        side: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.focused)) return const BorderSide(color: Colors.white, width: 2.2);
          return const BorderSide(color: kBorder, width: 1);
        }),
      ),
    ),
    textTheme: TextTheme(
      headlineMedium: TextStyle(color: kText, fontFamily: fontFamily, fontWeight: FontWeight.w800, letterSpacing: -0.6),
      titleLarge: TextStyle(color: kText, fontFamily: fontFamily, fontWeight: FontWeight.w700, letterSpacing: -0.4),
      titleMedium: TextStyle(color: kText, fontFamily: fontFamily, fontWeight: FontWeight.w600, letterSpacing: -0.2),
      titleSmall: TextStyle(color: kTextSoft, fontFamily: fontFamily, fontWeight: FontWeight.w600),
      bodyMedium: TextStyle(color: kText, fontFamily: fontFamily, fontWeight: bodyWeight),
      bodySmall: TextStyle(color: kTextMuted, fontFamily: fontFamily, fontWeight: bodyWeight),
    ),
  );
}

const double kSearchBarHeight = 34.0;
const double kSearchBarWidth = 260.0;
const double kSearchBarRadius = 12.0;
const double kSearchBarIconSize = 16.0;
const double kSearchBarFontSize = 12.5;

class LiveBadge extends StatelessWidget {
  final String? text;
  const LiveBadge({this.text, super.key});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
        decoration: BoxDecoration(
          color: kLive,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 5,
            height: 5,
            decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
          ),
          const SizedBox(width: 4),
          Text(
            text ?? AppL10n.tr('live_badge'),
            style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 0.4),
          ),
        ]),
      );
}

class TagPill extends StatelessWidget {
  final String label;
  final Color? color;
  final Color? textColor;
  const TagPill(this.label, {this.color, this.textColor, super.key});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(
          color: color ?? kSurface2,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: kBorder),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: textColor ?? kTextSoft,
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.2,
          ),
        ),
      );
}

class RatingBadge extends StatelessWidget {
  final String rating;
  const RatingBadge(this.rating, {super.key});

  @override
  Widget build(BuildContext context) {
    final v = rating.trim();
    if (v.isEmpty || v == '0' || v == '0.0' || v == 'null') return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: kGold.withValues(alpha: 0.45)),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        const Icon(Icons.star_rounded, size: 12, color: kGold),
        const SizedBox(width: 2),
        Text(v, style: const TextStyle(color: kGold, fontSize: 11, fontWeight: FontWeight.w700)),
      ]),
    );
  }
}

import 'package:flutter/material.dart';

// Default palette: Tema 2 — Crimson Cinema (Mat Kömür + Sinema Kırmızısı + Şampanya Altın)
const kBg = Color(0xFF0B0B0F);
const kPanel = Color(0xFF13131A);
const kSurface = Color(0xFF181822);
const kSurface2 = Color(0xFF20202D);
const kBorder = Color(0x1AFFFFFF); // rgba(255,255,255,0.10)
const kBorderSoft = Color(0x0FFFFFFF); // rgba(255,255,255,0.06)

const kCyan = Color(0xFFE50914); // Primary accent (Crimson Cinema default)
const kGold = Color(0xFFD9BC84);
const kGoldInk = Color(0xFF17130A);
const kLive = Color(0xFFEF4444);
const kOk = Color(0xFF34D399);
const kText = Color(0xFFF2F3F7);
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
    id: 'crimson',
    name: 'Crimson Cinema',
    subtitle: 'Mat kömür & sinema kırmızısı (Varsayılan)',
    bg: Color(0xFF0B0B0F),
    panel: Color(0xFF13131A),
    surface2: Color(0xFF20202D),
    accent: Color(0xFFE50914),
    onAccent: Colors.white,
  ),
  AppThemeSpec(
    id: 'midnight',
    name: 'Midnight Indigo',
    subtitle: 'IPVIO tarzı derin gece laciverti & indigo vurgu',
    bg: Color(0xFF090B12),
    panel: Color(0xFF121624),
    surface2: Color(0xFF1B2135),
    accent: Color(0xFF6366F1),
    onAccent: Colors.white,
  ),
  AppThemeSpec(
    id: 'obsidian',
    name: 'Obsidian Cyan',
    subtitle: 'Obsidyen siyah-lacivert & parlak cyan',
    bg: Color(0xFF05060B),
    panel: Color(0xFF0C0E16),
    surface2: Color(0xFF171B2A),
    accent: Color(0xFF22D3EE),
    onAccent: Color(0xFF03171B),
  ),
  AppThemeSpec(
    id: 'emerald',
    name: 'Aurora Emerald',
    subtitle: 'Gece mavisi & zümrüt yeşili',
    bg: Color(0xFF06111C),
    panel: Color(0xFF0D1B2A),
    surface2: Color(0xFF162A3E),
    accent: Color(0xFF10B981),
    onAccent: Color(0xFF041C13),
  ),
];

AppThemeSpec themeSpecById(String id) =>
    kAppThemes.where((t) => t.id == id).firstOrNull ?? kAppThemes.first;

ThemeData buildTheme([String themeId = 'crimson']) {
  final spec = themeSpecById(themeId);
  final bg = spec.bg;
  final panel = spec.panel;
  final s2 = spec.surface2;
  final accent = spec.accent;
  final onAccent = spec.onAccent;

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

  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: scheme,
    scaffoldBackgroundColor: bg,
    canvasColor: panel,
    dividerColor: kBorderSoft,
    focusColor: accent.withValues(alpha: 0.24),
    hoverColor: accent.withValues(alpha: 0.10),
    highlightColor: accent.withValues(alpha: 0.16),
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
      color: panel,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: kBorder),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: panel,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: kBorder),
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
      filled: true,
      fillColor: s2,
      hintStyle: const TextStyle(color: kTextMuted),
      labelStyle: const TextStyle(color: kTextSoft),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: kBorder),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: kBorderSoft),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: accent, width: 1.4),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: accent,
        foregroundColor: onAccent,
        textStyle: const TextStyle(fontWeight: FontWeight.w700),
        shape: const StadiumBorder(),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: kText,
        side: const BorderSide(color: kBorder),
        shape: const StadiumBorder(),
      ),
    ),
    textTheme: const TextTheme(
      headlineMedium: TextStyle(color: kText, fontWeight: FontWeight.w800, letterSpacing: -0.6),
      titleLarge: TextStyle(color: kText, fontWeight: FontWeight.w700, letterSpacing: -0.4),
      titleMedium: TextStyle(color: kText, fontWeight: FontWeight.w600, letterSpacing: -0.2),
      titleSmall: TextStyle(color: kTextSoft, fontWeight: FontWeight.w600),
      bodyMedium: TextStyle(color: kText),
      bodySmall: TextStyle(color: kTextMuted),
    ),
  );
}

class LiveBadge extends StatelessWidget {
  final String text;
  const LiveBadge({this.text = 'CANLI', super.key});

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
            text,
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

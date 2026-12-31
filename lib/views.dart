import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';
import 'db.dart';
import 'l10n.dart';
import 'models.dart';
import 'multiview.dart';
import 'player.dart';
import 'store.dart';
import 'theme.dart';
import 'util.dart';
import 'xtream.dart';

enum ViewMode { live, guide, favorites }

PlayItem channelItem(
  Channel c, {
  String ua = kUa,
  List<Channel> zapList = const [],
  int zapIndex = -1,
}) =>
    PlayItem(
      title: c.displayName,
      url: c.url,
      isLive: true,
      key: c.url,
      kind: 'live',
      subtitle: c.nowTitle,
      userAgent: ua,
      variants: c.variants,
      zapList: zapList,
      zapIndex: zapIndex,
    );

class ChannelLogo extends StatelessWidget {
  final String url;
  final String name;
  final double width;
  final double height;
  const ChannelLogo(this.url, {this.name = '', this.width = 50, this.height = 38, super.key});

  static const _badgeColors = [
    Color(0xFF0D9488),
    Color(0xFF2563EB),
    Color(0xFF7C3AED),
    Color(0xFFDB2777),
    Color(0xFFD97706),
    Color(0xFF059669),
    Color(0xFFDC2626),
    Color(0xFF4F46E5),
  ];

  Widget _monogram() {
    final clean = name.replaceAll(RegExp(r'[^a-zA-Z0-9çğıöşüÇĞİÖŞÜ\s]'), '').trim();
    if (clean.isEmpty) {
      return const Icon(Icons.tv_rounded, size: 18, color: kTextMuted);
    }
    final parts = clean.split(RegExp(r'\s+')).where((x) => x.isNotEmpty).toList();
    final initials = parts.length >= 2
        ? '${parts[0][0]}${parts[1][0]}'.toUpperCase()
        : clean.substring(0, clean.length >= 2 ? 2 : 1).toUpperCase();
    final c = _badgeColors[clean.codeUnits.fold<int>(0, (a, b) => a + b) % _badgeColors.length];
    return Container(
      alignment: Alignment.center,
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: [c, c.withValues(alpha: 0.65)], begin: Alignment.topLeft, end: Alignment.bottomRight),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(initials, style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w800)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final fb = name.isNotEmpty ? fallbackLogoUrl(name) : '';
    Widget fallbackWidget() => fb.isEmpty
        ? _monogram()
        : Image.network(
            fb,
            fit: BoxFit.contain,
            cacheWidth: 120,
            filterQuality: FilterQuality.low,
            errorBuilder: (_, __, ___) => _monogram(),
          );
    return Container(
      width: width,
      height: height,
      padding: EdgeInsets.all(height < 30 ? 2 : 4),
      decoration: BoxDecoration(
        color: kSurface2,
        borderRadius: BorderRadius.circular(height < 30 ? 6 : 8),
        border: Border.all(color: kBorderSoft),
      ),
      child: url.isEmpty
          ? fallbackWidget()
          : Image.network(
              url,
              fit: BoxFit.contain,
              cacheWidth: 120,
              filterQuality: FilterQuality.low,
              errorBuilder: (_, __, ___) => fallbackWidget(),
            ),
    );
  }
}

InputDecoration searchDecoration(String hint) => InputDecoration(
      isDense: true,
      prefixIconConstraints: const BoxConstraints(minWidth: 34, minHeight: kSearchBarHeight),
      prefixIcon: const Icon(Icons.search, color: kCyan, size: kSearchBarIconSize),
      hintText: hint,
      hintStyle: const TextStyle(fontSize: kSearchBarFontSize),
      filled: true,
      fillColor: kSurface2,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(kSearchBarRadius), borderSide: const BorderSide(color: kBorderSoft)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(kSearchBarRadius), borderSide: const BorderSide(color: kBorderSoft)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(kSearchBarRadius), borderSide: const BorderSide(color: kCyan)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
    );

/// Geniş ekranda (Windows / tablet) aşağı-yukarı kaydırılabilir, sürükleyerek genişletilip daraltılabilir kategori paneli.
class _CategorySidebar extends StatefulWidget {
  final String title;
  final List<({String id, String label, bool isCustom})> entries;
  final String selectedId;
  final bool selectedIsCustom;
  final void Function(String id, bool isCustom) onSelect;
  final VoidCallback? onManageHidden;

  const _CategorySidebar({
    required this.title,
    required this.entries,
    required this.selectedId,
    required this.selectedIsCustom,
    required this.onSelect,
    // ignore: unused_element_parameter
    this.onManageHidden,
  });

  @override
  State<_CategorySidebar> createState() => _CategorySidebarState();
}

class _CategorySidebarState extends State<_CategorySidebar> {
  final ScrollController _sc = ScrollController();
  double _width = 172;
  bool _collapsed = false;
  bool _manualPin = false;
  String _filter = '';

  @override
  void dispose() {
    _sc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final screenW = MediaQuery.of(context).size.width;
    final accent = Theme.of(context).colorScheme.primary;
    final panelBg = Theme.of(context).colorScheme.surface;
    if (_collapsed) {
      return Focus(
        skipTraversal: true,
        onFocusChange: (hasFocus) {
          if (hasFocus && mounted) setState(() => _collapsed = false);
        },
        child: InkWell(
          onTap: () => setState(() {
            _collapsed = false;
            _manualPin = true;
          }),
          focusColor: accent.withValues(alpha: 0.24),
          child: Container(
            width: 40,
            decoration: BoxDecoration(
              color: panelBg,
              border: const Border(right: BorderSide(color: kBorder)),
            ),
            child: Column(children: [
              const SizedBox(height: 6),
              IconButton(
                tooltip: AppL10n.tr('cat_expand'),
                icon: Icon(Icons.chevron_right_rounded, color: accent),
                onPressed: () => setState(() {
                  _collapsed = false;
                  _manualPin = true;
                }),
              ),
              const SizedBox(height: 6),
              RotatedBox(
                quarterTurns: 3,
                child: Text(AppL10n.tr('cats_upper'), style: const TextStyle(color: kTextMuted, fontSize: 10.5, fontWeight: FontWeight.w700, letterSpacing: 1)),
              ),
            ]),
          ),
        ),
      );
    }

    final q = _filter.trim().toLowerCase();
    final filtered = q.isEmpty
        ? widget.entries
        : [for (final e in widget.entries) if (e.id.isEmpty || e.label.toLowerCase().contains(q)) e];

    return Focus(
      skipTraversal: true,
      onFocusChange: (hasFocus) {
        if (!hasFocus && !_manualPin && screenW < 1360 && mounted) {
          setState(() => _collapsed = true);
        }
      },
      child: Row(mainAxisSize: MainAxisSize.min, children: [
      Container(
        width: _width,
        color: panelBg,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 4, 4),
            child: Row(children: [
              Expanded(
                child: Text(
                  '${widget.title} (${(widget.entries.length - 1).clamp(0, 9999)})',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: kTextMuted, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 0.3),
                ),
              ),
              if (widget.onManageHidden != null)
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: AppL10n.tr('cat_toggle_title'),
                  icon: const Icon(Icons.visibility_off_outlined, size: 16, color: kTextMuted),
                  onPressed: widget.onManageHidden,
                ),
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: AppL10n.tr('cat_collapse'),
                icon: const Icon(Icons.chevron_left_rounded, size: 18, color: kTextSoft),
                onPressed: () => setState(() {
                  _collapsed = true;
                  _manualPin = false;
                }),
              ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () async {
                final res = await showTvSearchDialog(
                  context,
                  title: AppL10n.tr('cat_filter_title'),
                  initialQuery: _filter,
                  hint: AppL10n.tr('cat_name_hint'),
                );
                if (res != null && mounted) setState(() => _filter = res);
              },
              child: Builder(builder: (innerCtx) {
                final focused = Focus.of(innerCtx).hasFocus;
                return Container(
                  height: 34,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    color: focused ? Colors.white : kSurface2,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: focused ? accent : kBorderSoft, width: focused ? 2 : 1),
                  ),
                  child: Row(children: [
                    Icon(Icons.filter_list_rounded, size: 16, color: focused ? const Color(0xFF0A0F1D) : kTextMuted),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        _filter.isEmpty ? AppL10n.tr('cat_filter_hint') : _filter,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: focused ? FontWeight.w700 : FontWeight.w500,
                          color: focused ? const Color(0xFF0A0F1D) : (_filter.isEmpty ? kTextMuted : kText),
                        ),
                      ),
                    ),
                    if (_filter.isNotEmpty)
                      GestureDetector(
                        onTap: () => setState(() => _filter = ''),
                        child: Icon(Icons.close_rounded, size: 15, color: focused ? const Color(0xFF0A0F1D) : kTextMuted),
                      ),
                  ]),
                );
              }),
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: Scrollbar(
              controller: _sc,
              thumbVisibility: true,
              child: ListView.builder(
                controller: _sc,
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                itemCount: filtered.length,
                itemBuilder: (_, i) {
                  final e = filtered[i];
                  final sel = e.id == widget.selectedId && e.isCustom == widget.selectedIsCustom;
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 1),
                    child: StatefulBuilder(builder: (ctx, setLocal) {
                      return InkWell(
                        borderRadius: BorderRadius.circular(8),
                        focusColor: accent.withValues(alpha: 0.24),
                        onFocusChange: (_) => setLocal(() {}),
                        onTap: () => widget.onSelect(e.id, e.isCustom),
                        child: Builder(builder: (innerCtx) {
                          final focused = Focus.of(innerCtx).hasFocus;
                          return Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5.5),
                            decoration: BoxDecoration(
                              color: focused
                                  ? accent.withValues(alpha: 0.24)
                                  : sel
                                      ? accent.withValues(alpha: 0.16)
                                      : Colors.transparent,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: focused
                                    ? accent
                                    : sel
                                        ? accent.withValues(alpha: 0.55)
                                        : Colors.transparent,
                                width: focused ? 1.8 : 1,
                              ),
                            ),
                            child: Row(children: [
                              if (e.isCustom) ...[
                                const Icon(Icons.folder_special_rounded, size: 14, color: kGold),
                                const SizedBox(width: 5),
                              ],
                              Expanded(
                                child: Text(
                                  e.label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: (sel || focused) ? kText : kTextSoft,
                                    fontWeight: (sel || focused) ? FontWeight.w700 : FontWeight.w500,
                                  ),
                                ),
                              ),
                            ]),
                          );
                        }),
                      );
                    }),
                  );
                },
              ),
            ),
          ),
        ]),
      ),
      // Sürüklenebilir genişlik tutamacı
      MouseRegion(
        cursor: SystemMouseCursors.resizeColumn,
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onHorizontalDragUpdate: (d) {
            setState(() => _width = (_width + d.delta.dx).clamp(160.0, 420.0));
          },
          child: Container(
            width: 6,
            color: Colors.transparent,
            child: Center(child: Container(width: 1, color: kBorder)),
          ),
        ),
      ),
    ]),
    );
  }
}

/// TV kumandası (D-pad) ile ekran klavyesine ihtiyaç duymadan harf/rakam yazmayı sağlayan
/// yüksek kontrastlı yerleşik mini klavye şeridi.
class TvSearchPad extends StatelessWidget {
  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final VoidCallback? onSubmit;

  const TvSearchPad({
    required this.controller,
    required this.onChanged,
    this.onSubmit,
    super.key,
  });

  static const _rows = <List<String>>[
    ['A', 'B', 'C', 'Ç', 'D', 'E', 'F', 'G', 'Ğ', 'H', 'I', 'İ'],
    ['J', 'K', 'L', 'M', 'N', 'O', 'Ö', 'P', 'Q', 'R', 'S', 'Ş'],
    ['T', 'U', 'Ü', 'V', 'W', 'X', 'Y', 'Z', '0', '1', '2', '3'],
    ['4', '5', '6', '7', '8', '9', '__SPACE__', '⌫', '__CLEAR__'],
  ];

  void _tapKey(String k) {
    final cur = controller.text;
    String next = cur;
    if (k == '⌫') {
      if (cur.isNotEmpty) next = cur.substring(0, cur.length - 1);
    } else if (k == '__CLEAR__') {
      next = '';
    } else if (k == '__SPACE__') {
      next = '$cur ';
    } else {
      next = '$cur${k.toLowerCase()}';
    }
    controller.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: next.length),
    );
    onChanged(next);
  }

  Widget _keyBtn(BuildContext context, String label, {bool autofocus = false}) {
    final accent = Theme.of(context).colorScheme.primary;
    final displayLabel = switch (label) {
      '__SPACE__' => AppL10n.tr('pad_space'),
      '__CLEAR__' => AppL10n.tr('pad_clear'),
      _ => label,
    };
    final wide = displayLabel.length > 1;
    return StatefulBuilder(builder: (ctx, setLocal) {
      return InkWell(
        autofocus: autofocus,
        borderRadius: BorderRadius.circular(8),
        onFocusChange: (_) => setLocal(() {}),
        onTap: () => _tapKey(label),
        child: Builder(builder: (innerCtx) {
          final focused = Focus.of(innerCtx).hasFocus;
          return AnimatedScale(
            duration: const Duration(milliseconds: 90),
            scale: focused ? 1.08 : 1.0,
            child: Container(
              width: wide ? null : 36,
              height: 36,
              padding: EdgeInsets.symmetric(horizontal: wide ? 12 : 0),
              decoration: BoxDecoration(
                color: focused ? Colors.white : kSurface2,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: focused ? accent : Colors.white12,
                  width: focused ? 2.2 : 1,
                ),
                boxShadow: focused ? [BoxShadow(color: accent.withValues(alpha: 0.45), blurRadius: 8)] : null,
              ),
              child: Center(
                widthFactor: 1.0,
                child: Text(
                  displayLabel,
                  style: TextStyle(
                    fontSize: wide ? 11.5 : 13,
                    fontWeight: FontWeight.w800,
                    color: focused ? const Color(0xFF0A0F1D) : Colors.white,
                  ),
                ),
              ),
            ),
          );
        }),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return FocusTraversalGroup(
      policy: ReadingOrderTraversalPolicy(),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        for (var r = 0; r < _rows.length; r++)
          Padding(
            padding: const EdgeInsets.only(bottom: 5),
            child: Wrap(
              spacing: 5,
              runSpacing: 5,
              alignment: WrapAlignment.center,
              children: [
                for (var c = 0; c < _rows[r].length; c++)
                  _keyBtn(context, _rows[r][c], autofocus: r == 0 && c == 0),
                if (r == _rows.length - 1 && onSubmit != null)
                  StatefulBuilder(builder: (ctx, setLocal) {
                    final accent = Theme.of(ctx).colorScheme.primary;
                    return InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onFocusChange: (_) => setLocal(() {}),
                      onTap: onSubmit,
                      child: Builder(builder: (innerCtx) {
                        final focused = Focus.of(innerCtx).hasFocus;
                        return Container(
                          height: 36,
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          decoration: BoxDecoration(
                            color: focused ? Colors.white : accent,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: Colors.white, width: focused ? 2.2 : 0),
                          ),
                          child: const Center(
                            widthFactor: 1.0,
                            child: Text(
                              'ARA ↵',
                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: Color(0xFF0A0F1D)),
                            ),
                          ),
                        );
                      }),
                    );
                  }),
              ],
            ),
          ),
      ]),
    );
  }
}

/// Hem TV kumandası (yerleşik harf tuş takımı) hem de fiziksel/dokunmatik klavye ile sorunsuz çalışan arama diyaloğu.
Future<String?> showTvSearchDialog(
  BuildContext context, {
  required String title,
  required String initialQuery,
  required String hint,
}) async {
  final ctrl = TextEditingController(text: initialQuery);
  final res = await showDialog<String>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setLocal) {
        final accent = Theme.of(ctx).colorScheme.primary;
        return Dialog(
          insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          backgroundColor: kPanel,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: const BorderSide(color: kBorder)),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 14),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  Icon(Icons.search_rounded, color: accent),
                  const SizedBox(width: 8),
                  Expanded(child: Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800))),
                  TextButton(onPressed: () => Navigator.pop(ctx), child: Text(AppL10n.tr('close'))),
                ]),
                const SizedBox(height: 8),
                // Fiziksel klavye veya telefon/tablet dokunmatik klavyesi için metin alanı (otomatik odak çalmaz!)
                TextField(
                  controller: ctrl,
                  autofocus: false,
                  decoration: searchDecoration(hint).copyWith(
                    suffixIcon: ctrl.text.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear_rounded, size: 18),
                            onPressed: () {
                              ctrl.clear();
                              setLocal(() {});
                            },
                          )
                        : null,
                  ),
                  onChanged: (_) => setLocal(() {}),
                  onSubmitted: (v) => Navigator.pop(ctx, v.trim()),
                ),
                const SizedBox(height: 12),
                // TV Kumandası (D-pad) için doğrudan çalışan harf/rakam tuş takımı
                TvSearchPad(
                  controller: ctrl,
                  onChanged: (_) => setLocal(() {}),
                  onSubmit: () => Navigator.pop(ctx, ctrl.text.trim()),
                ),
                const SizedBox(height: 8),
                Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                  if (initialQuery.isNotEmpty || ctrl.text.isNotEmpty)
                    TextButton(
                      onPressed: () => Navigator.pop(ctx, ''),
                      child: Text(AppL10n.tr('clear_filter')),
                    ),
                  const SizedBox(width: 8),
                  FilledButton.icon(
                    onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
                    icon: const Icon(Icons.check_rounded, size: 18),
                    label: Text(AppL10n.tr('apply')),
                  ),
                ]),
              ]),
            ),
          ),
        );
      },
    ),
  );
  ctrl.dispose();
  return res;
}

Future<String?> _showCategoryPickerDialog(
  BuildContext context, {
  required String title,
  required List<String> cats,
  required String selected,
  VoidCallback? onManageHidden,
}) async {
  final ctrl = TextEditingController();
  var showPad = false;
  final res = await showDialog<String>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setLocal) {
        final q = ctrl.text.trim().toLowerCase();
        final filtered = q.isEmpty
            ? cats
            : [for (final c in cats) if (c.toLowerCase().contains(q)) c];
        final accent = Theme.of(ctx).colorScheme.primary;
        final mq = MediaQuery.of(ctx);
        final availH = (mq.size.height - mq.viewInsets.bottom - 48).clamp(240.0, 560.0);

        return Dialog(
          insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 18),
          backgroundColor: kPanel,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22), side: const BorderSide(color: kBorder)),
          child: SizedBox(
            width: 660,
            height: availH,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
              child: FocusTraversalGroup(
                policy: ReadingOrderTraversalPolicy(),
                child: Column(children: [
                  // Üst Başlık + Kumanda Dostu Arama Aç/Kapat + Gizle/Göster
                  Row(children: [
                    Icon(Icons.category_rounded, color: accent),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        '$title (${cats.length})',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                      ),
                    ),
                    // Kumanda ile odaklanılabilir "Kategori Ara" butonu (ham TextField tuzağı yok!)
                    StatefulBuilder(builder: (bCtx, setBtn) {
                      return InkWell(
                        borderRadius: BorderRadius.circular(18),
                        onFocusChange: (_) => setBtn(() {}),
                        onTap: () => setLocal(() => showPad = !showPad),
                        child: Builder(builder: (inner) {
                          final foc = Focus.of(inner).hasFocus;
                          return Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                            decoration: BoxDecoration(
                              color: foc ? Colors.white : (showPad || q.isNotEmpty ? accent.withValues(alpha: 0.22) : kSurface2),
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(color: foc ? accent : (showPad ? accent : kBorderSoft), width: foc ? 2.2 : 1),
                            ),
                            child: Row(mainAxisSize: MainAxisSize.min, children: [
                              Icon(Icons.search_rounded, size: 16, color: foc ? const Color(0xFF0A0F1D) : Colors.white),
                              const SizedBox(width: 6),
                              Text(
                                q.isEmpty ? (showPad ? AppL10n.tr('pad_hide') : AppL10n.tr('cat_search')) : '"${ctrl.text}"',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: foc ? const Color(0xFF0A0F1D) : Colors.white,
                                ),
                              ),
                            ]),
                          );
                        }),
                      );
                    }),
                    if (q.isNotEmpty) ...[
                      const SizedBox(width: 6),
                      IconButton(
                        tooltip: AppL10n.tr('clear_search'),
                        icon: const Icon(Icons.clear_rounded, size: 20, color: kLive),
                        onPressed: () {
                          ctrl.clear();
                          setLocal(() {});
                        },
                      ),
                    ],
                    if (onManageHidden != null) ...[
                      const SizedBox(width: 4),
                      IconButton(
                        tooltip: AppL10n.tr('cat_toggle_title'),
                        icon: const Icon(Icons.visibility_off_outlined, size: 20, color: kTextMuted),
                        onPressed: () {
                          Navigator.pop(ctx);
                          onManageHidden();
                        },
                      ),
                    ],
                  ]),
                  if (showPad) ...[
                    const SizedBox(height: 10),
                    TvSearchPad(
                      controller: ctrl,
                      onChanged: (_) => setLocal(() {}),
                      onSubmit: () => setLocal(() => showPad = false),
                    ),
                  ],
                  const SizedBox(height: 12),
                  // Kategori Izgarası: Net Beyaz Odak Çerçevesi + Seçili Öğeye Otomatik Odak
                  Expanded(
                    child: GridView.builder(
                      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 3,
                        mainAxisExtent: 48,
                        crossAxisSpacing: 10,
                        mainAxisSpacing: 10,
                      ),
                      itemCount: filtered.length + 1,
                      itemBuilder: (_, i) {
                        final id = i == 0 ? '' : filtered[i - 1];
                        final label = i == 0 ? AppL10n.tr('all') : id;
                        final sel = id == selected;
                        final shouldAutoFocus = !showPad && (sel || (selected.isEmpty && i == 0));
                        return StatefulBuilder(builder: (itemCtx, setItem) {
                          return InkWell(
                            autofocus: shouldAutoFocus,
                            borderRadius: BorderRadius.circular(12),
                            onFocusChange: (_) => setItem(() {}),
                            onTap: () => Navigator.pop(ctx, id),
                            child: Builder(builder: (innerCtx) {
                              final focused = Focus.of(innerCtx).hasFocus;
                              return AnimatedScale(
                                duration: const Duration(milliseconds: 100),
                                scale: focused ? 1.03 : 1.0,
                                child: Container(
                                  alignment: Alignment.centerLeft,
                                  padding: const EdgeInsets.symmetric(horizontal: 12),
                                  decoration: BoxDecoration(
                                    color: focused
                                        ? Colors.white
                                        : sel
                                            ? accent.withValues(alpha: 0.25)
                                            : kSurface2,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: focused ? accent : (sel ? accent : kBorderSoft),
                                      width: focused ? 2.5 : (sel ? 1.8 : 1),
                                    ),
                                    boxShadow: focused
                                        ? [BoxShadow(color: accent.withValues(alpha: 0.5), blurRadius: 12)]
                                        : null,
                                  ),
                                  child: Row(children: [
                                    if (sel) ...[
                                      Icon(
                                        Icons.check_circle_rounded,
                                        size: 15,
                                        color: focused ? const Color(0xFF0A0F1D) : accent,
                                      ),
                                      const SizedBox(width: 6),
                                    ],
                                    Expanded(
                                      child: Text(
                                        label,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: (focused || sel) ? FontWeight.w800 : FontWeight.w600,
                                          color: focused
                                              ? const Color(0xFF0A0F1D)
                                              : (sel ? Colors.white : kTextSoft),
                                        ),
                                      ),
                                    ),
                                  ]),
                                ),
                              );
                            }),
                          );
                        });
                      },
                    ),
                  ),
                  const SizedBox(height: 6),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('Kapat'),
                    ),
                  ),
                ]),
              ),
            ),
          ),
        );
      },
    ),
  );
  ctrl.dispose();
  return res;
}

Future<void> _showCategoryManagerDialog(BuildContext context, AppState s, String prefix, List<String> allCats) async {
  await showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setLocal) => AlertDialog(
        title: Text(AppL10n.tr('cat_manage_title')),
        content: SizedBox(
          width: 420,
          height: 400,
          child: Column(children: [
            Row(children: [
              OutlinedButton(
                onPressed: () async {
                  await s.setHiddenCatsBulk([for (final c in allCats) '$prefix|$c'], false);
                  setLocal(() {});
                },
                child: Text(AppL10n.tr('open_all')),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                onPressed: () async {
                  await s.setHiddenCatsBulk([for (final c in allCats) '$prefix|$c'], true);
                  setLocal(() {});
                },
                child: Text(AppL10n.tr('close_all')),
              ),
            ]),
            const SizedBox(height: 8),
            const Divider(height: 1),
            Expanded(
              child: ListView.builder(
                itemCount: allCats.length,
                itemBuilder: (_, i) {
                  final c = allCats[i];
                  final k = '$prefix|$c';
                  final visible = !s.hiddenCats.contains(k);
                  return CheckboxListTile(
                    dense: true,
                    value: visible,
                    title: Text(c, maxLines: 1, overflow: TextOverflow.ellipsis),
                    onChanged: (_) async {
                      await s.toggleHiddenCat(k);
                      setLocal(() {});
                    },
                  );
                },
              ),
            ),
          ]),
        ),
        actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child: Text(AppL10n.tr('ok')))],
      ),
    ),
  );
}

// ===================== Canlı Kanallar / Mobil Rehber / Favoriler =====================
class ChannelsView extends StatefulWidget {
  final AppState state;
  final ViewMode mode;
  final ValueChanged<int>? onNavigateTab;
  final bool active;
  const ChannelsView(this.state, {required this.mode, this.onNavigateTab, this.active = true, super.key});
  @override
  State<ChannelsView> createState() => _ChannelsViewState();
}

class _ChannelsViewState extends State<ChannelsView> with WidgetsBindingObserver {
  final scroll = ScrollController();
  final List<Channel> items = [];
  int _rawOffset = 0;
  List<({String name, int count})> groupCounts = [];
  Map<String, int> smartCounts = {};
  List<CustomGroup> customGroups = [];
  Map<String, List<Channel>> _startRows = {};
  bool _showStartCards = false;
  String query = '', group = '', smartGroup = '', customGroupId = '';
  bool more = true, busy = false, _mobileShowChannels = false;
  Channel? _focusedChannel;
  Channel? _previewChannel;
  int _previewIndex = -1;
  Player? _previewPlayer;
  VideoController? _previewCtrl;
  bool _previewLoading = false;
  int _previewGen = 0;
  int gen = 0, ver = -1, favVer = -1;
  Timer? deb;

  static List<(String, String)> get _smartDefs => [
    ('spor', AppL10n.tr('smart_sport')),
    ('sinema', AppL10n.tr('smart_movies')),
    ('belgesel', AppL10n.tr('smart_docs')),
    ('cocuk', AppL10n.tr('smart_kids')),
    ('haber', AppL10n.tr('smart_news')),
    ('muzik', AppL10n.tr('smart_music')),
  ];

  AppState get s => widget.state;
  bool _reloading = true;
  bool get favOnly => widget.mode == ViewMode.favorites || smartGroup == 'fav';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    s.addListener(_onState);
    scroll.addListener(() {
      if (scroll.hasClients && scroll.position.pixels > scroll.position.maxScrollExtent - 600) _more();
    });
    _reload();
  }

  @override
  void didUpdateWidget(covariant ChannelsView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active && !widget.active && _previewPlayer != null) {
      _stopPreview();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!TickerMode.of(context) && _previewPlayer != null) {
      _stopPreview();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed && _previewPlayer != null) {
      _stopPreview();
      if (mounted) setState(() {});
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stopPreview();
    s.removeListener(_onState);
    deb?.cancel();
    scroll.dispose();
    super.dispose();
  }

  Future<void> _startPreview(Channel c, int idx) async {
    final myGen = ++_previewGen;
    setState(() {
      _previewChannel = c;
      _previewIndex = idx;
      _focusedChannel = c;
      _previewLoading = true;
    });
    try {
      if (_previewPlayer == null) {
        final p = Player();
        final native = p.platform;
        if (native is NativePlayer) {
          await native.setProperty('user-agent', s.active?.effectiveUa ?? kUa);
          await native.setProperty('ytdl', 'no');
          await native.setProperty('load-unsafe-playlists', 'yes');
          await native.setProperty('tls-verify', 'no');
          await native.setProperty('demuxer-lavf-o', 'reconnect=1,reconnect_streamed=1,reconnect_delay_max=5');
        }
        final vc = VideoController(p);
        if (!mounted || myGen != _previewGen) {
          p.dispose();
          return;
        }
        _previewPlayer = p;
        _previewCtrl = vc;
      }
      if (mounted && myGen == _previewGen) setState(() {});
      await _previewPlayer!.open(Media(c.url));
    } catch (_) {
      // ignore preview errors; user can still open fullscreen
    } finally {
      if (mounted && myGen == _previewGen) {
        setState(() => _previewLoading = false);
      }
    }
  }

  void _stopPreview() {
    _previewGen++;
    final p = _previewPlayer;
    _previewPlayer = null;
    _previewCtrl = null;
    _previewChannel = null;
    _previewIndex = -1;
    _previewLoading = false;
    if (p != null) {
      p.stop().whenComplete(p.dispose);
    }
  }

  void _onState() {
    if (ver != s.dataVersion || favVer != s.favVersion) _reload();
  }

  Future<void> _reload() async {
    ver = s.dataVersion;
    favVer = s.favVersion;
    gen++;
    items.clear();
    _rawOffset = 0;
    more = true;
    busy = false;
    _reloading = true;
    if (mounted) setState(() {});
    final src = s.active?.id;
    if (src == null) {
      groupCounts = [];
      smartCounts = {};
      customGroups = [];
      _reloading = false;
      if (mounted) setState(() {});
      return;
    }
    final gc = await Db.groupsWithCounts(src, profile: s.profile.id, kids: s.profile.kids);
    final sc = await Db.smartGroupCounts(src, profile: s.profile.id, kids: s.profile.kids);
    final cg = await Db.customGroups(s.profile.id);
    if (!mounted) return;
    groupCounts = gc;
    smartCounts = sc;
    customGroups = cg;
    final visible = [for (final g in groupCounts) if (!s.hiddenCats.contains('live|${g.name}')) g];
    if (group.isNotEmpty && !visible.any((x) => x.name == group)) group = '';
    if (customGroupId.isNotEmpty && !customGroups.any((x) => x.id == customGroupId)) customGroupId = '';
    // Canlı TV'de ilk açılışta "Tümü" yerine ilk kategori seçili gelsin (IPVIO tarzı)
    if (widget.mode == ViewMode.live && group.isEmpty && smartGroup.isEmpty && customGroupId.isEmpty && visible.isNotEmpty) {
      group = visible.first.name;
    }
    await _more();
    _reloading = false;
    if (mounted) setState(() {});
  }

  Future<void> _more() async {
    final src = s.active?.id;
    if (src == null || busy || !more) return;
    busy = true;
    final myGen = gen;
    final raw = await Db.channels(
      src: src,
      profile: s.profile.id,
      kids: s.profile.kids,
      group: (smartGroup.isNotEmpty || query.trim().isNotEmpty) ? '' : group,
      smartGroup: (smartGroup == 'all' || smartGroup == 'fav' || query.trim().isNotEmpty) ? '' : smartGroup,
      customGroupId: query.trim().isNotEmpty ? '' : customGroupId,
      q: query,
      favOnly: favOnly,
      withEpg: widget.mode == ViewMode.guide,
      offset: _rawOffset,
    );
    if (myGen != gen) return;
    busy = false;
    if (!mounted) return;
    _rawOffset += raw.length;
    final processed = s.groupVariants && widget.mode == ViewMode.live ? Db.groupVariants(raw) : raw;
    items.addAll(processed);
    if (_focusedChannel == null && items.isNotEmpty) _focusedChannel = items.first;
    more = raw.length >= Db.pageSize;
    setState(() {});
  }

  void _filterChanged() {
    gen++;
    items.clear();
    _rawOffset = 0;
    _focusedChannel = null;
    more = true;
    busy = false;
    if (scroll.hasClients) scroll.jumpTo(0);
    _more();
  }

  String get _currentCategoryLabel {
    if (smartGroup == 'fav' || widget.mode == ViewMode.favorites) return AppL10n.tr('favorites');
    if (smartGroup == 'all') return AppL10n.tr('all_channels');
    for (final d in _smartDefs) {
      if (smartGroup == d.$1) return d.$2;
    }
    if (customGroupId.isNotEmpty) {
      return customGroups.where((x) => x.id == customGroupId).firstOrNull?.name ?? AppL10n.tr('custom_group');
    }
    return group.isEmpty ? AppL10n.tr('all_channels') : group;
  }

  void _open(Channel c, int idx) {
    if (widget.mode == ViewMode.guide) {
      Navigator.push(context, MaterialPageRoute(builder: (_) => ProgrammesScreen(s, c)));
      return;
    }
    final w = MediaQuery.of(context).size.width;
    final usePreview = widget.mode == ViewMode.live && w >= 760;
    if (usePreview) {
      if (_previewChannel?.url == c.url) {
        _openFullscreen(c, idx);
      } else {
        _startPreview(c, idx);
      }
      return;
    }
    _openFullscreen(c, idx);
  }

  void _openFullscreen(Channel c, int idx) {
    if (_previewPlayer != null) {
      _stopPreview();
      if (mounted) setState(() {});
    }
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => PlayerScreen(s, channelItem(c, ua: s.active?.effectiveUa ?? kUa, zapList: items, zapIndex: idx))),
    );
  }

  Future<void> _createCustomGroup() async {
    final ctrl = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(AppL10n.tr('new_custom_group')),
        content: TextField(controller: ctrl, autofocus: true, decoration: InputDecoration(labelText: AppL10n.tr('group_name'))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(AppL10n.tr('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text.trim()), child: Text(AppL10n.tr('create'))),
        ],
      ),
    );
    ctrl.dispose();
    if (name != null && name.isNotEmpty) {
      await Db.createCustomGroup(s.profile.id, name);
      s.bumpData();
    }
  }

  Future<void> _channelActions(Channel c) async {
    final myGroups = await Db.customGroups(s.profile.id);
    final memberOf = await Db.channelGroupIds(c.url);
    if (!mounted) return;
    showModalBottomSheet(
      context: context,
      builder: (ctx) => ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.only(bottom: 20),
        children: [
          ListTile(
            leading: ChannelLogo(c.logo),
            title: Text(c.displayName, style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text(c.group),
          ),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.edit_outlined, color: kCyan),
            title: Text(AppL10n.tr('rename_channel')),
            onTap: () async {
              Navigator.pop(ctx);
              final ctrl = TextEditingController(text: c.displayName);
              final val = await showDialog<String>(
                context: context,
                builder: (dctx) => AlertDialog(
                  title: Text(AppL10n.tr('rename')),
                  content: TextField(controller: ctrl, autofocus: true),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(dctx), child: Text(AppL10n.tr('cancel'))),
                    FilledButton(onPressed: () => Navigator.pop(dctx, ctrl.text.trim()), child: Text(AppL10n.tr('save'))),
                  ],
                ),
              );
              ctrl.dispose();
              if (val != null) {
                await Db.setChannelOverride(s.profile.id, c.url, customName: val);
                s.bumpData();
              }
            },
          ),
          ListTile(
            leading: const Icon(Icons.visibility_off_outlined, color: kLive),
            title: Text(AppL10n.tr('hide_channel')),
            onTap: () async {
              Navigator.pop(ctx);
              await Db.setChannelOverride(s.profile.id, c.url, hidden: true);
              s.bumpData();
            },
          ),
          ListTile(
            leading: const Icon(Icons.event_note_rounded, color: kCyan),
            title: Text(AppL10n.tr('map_epg_manual')),
            subtitle: Text(c.epgId.isEmpty ? AppL10n.tr('unmapped') : AppL10n.tr('current_val', {'v': c.epgId})),
            onTap: () async {
              Navigator.pop(ctx);
              final srcId = s.active?.id;
              if (srcId == null) return;
              final ids = await Db.epgChannelIds(srcId);
              if (!mounted) return;
              if (ids.isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(AppL10n.tr('no_epg_for_src'))));
                return;
              }
              final ctrl = TextEditingController();
              var filtered = ids;
              final picked = await showDialog<String>(
                context: context,
                builder: (dctx) => StatefulBuilder(
                  builder: (dctx, setLocal) => AlertDialog(
                    title: Text(AppL10n.tr('select_epg_chan')),
                    content: SizedBox(
                      width: 380,
                      height: 360,
                      child: Column(children: [
                        TextField(
                          controller: ctrl,
                          decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: AppL10n.tr('search_epg_hint')),
                          onChanged: (v) async {
                            final r = await Db.epgChannelIds(srcId, q: v);
                            if (dctx.mounted) setLocal(() => filtered = r);
                          },
                        ),
                        const SizedBox(height: 8),
                        Expanded(
                          child: ListView.builder(
                            itemCount: filtered.length,
                            itemBuilder: (_, idx) => ListTile(
                              dense: true,
                              title: Text(filtered[idx], maxLines: 1, overflow: TextOverflow.ellipsis),
                              onTap: () => Navigator.pop(dctx, filtered[idx]),
                            ),
                          ),
                        ),
                      ]),
                    ),
                    actions: [TextButton(onPressed: () => Navigator.pop(dctx), child: Text(AppL10n.tr('cancel')))],
                  ),
                ),
              );
              ctrl.dispose();
              if (picked != null && picked.isNotEmpty) {
                await Db.setChannelEpgId(srcId, c.url, picked);
                s.bumpData();
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(AppL10n.tr('epg_mapped', {'id': picked}))));
                }
              }
            },
          ),
          ListTile(
            leading: const Icon(Icons.fiber_manual_record, color: kLive),
            title: Text(AppL10n.tr('rec_live_stream')),
            onTap: () {
              Navigator.pop(ctx);
              s.media.startRecording(
                channelName: c.displayName,
                url: c.url,
                title: c.nowTitle.isNotEmpty ? '${c.displayName} - ${c.nowTitle}' : c.displayName,
                userAgent: s.active?.effectiveUa ?? kUa,
              );
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(AppL10n.tr('rec_started', {'name': c.displayName}))));
            },
          ),
          if (myGroups.isNotEmpty) ...[
            const Divider(),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Text(AppL10n.tr('my_custom_groups'), style: const TextStyle(color: kTextMuted, fontSize: 11, fontWeight: FontWeight.w700)),
            ),
            for (final g in myGroups)
              CheckboxListTile(
                title: Text(g.name),
                value: memberOf.contains(g.id),
                onChanged: (_) async {
                  await Db.toggleChannelInGroup(g.id, c.url);
                  if (ctx.mounted) Navigator.pop(ctx);
                  s.bumpData();
                },
              ),
          ],
        ],
      ),
    );
  }

  Widget _catRow({
    IconData? icon,
    Color? iconColor,
    required String label,
    int? count,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final accent = Theme.of(context).colorScheme.primary;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 0.5),
      child: StatefulBuilder(builder: (ctx, setLocal) {
        return InkWell(
          borderRadius: BorderRadius.circular(8),
          focusColor: accent.withValues(alpha: 0.22),
          onFocusChange: (_) => setLocal(() {}),
          onTap: onTap,
          child: Builder(builder: (innerCtx) {
            final focused = Focus.of(innerCtx).hasFocus;
            return Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4.5),
              decoration: BoxDecoration(
                color: focused
                    ? accent.withValues(alpha: 0.24)
                    : selected
                        ? Colors.white.withValues(alpha: 0.14)
                        : Colors.transparent,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: focused ? accent : Colors.transparent,
                  width: focused ? 1.6 : 1,
                ),
              ),
              child: Row(children: [
                if (icon != null) ...[
                  Icon(icon, size: 14, color: iconColor ?? (selected ? kText : kTextMuted)),
                  const SizedBox(width: 7),
                ],
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      height: 1.15,
                      color: (selected || focused) ? kText : kTextSoft,
                      fontWeight: (selected || focused) ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                ),
                if (count != null) ...[
                  const SizedBox(width: 4),
                  Text('$count', style: TextStyle(fontSize: 10.5, color: selected ? kTextSoft : kTextMuted)),
                ],
              ]),
            );
          }),
        );
      }),
    );
  }

  Widget _buildCategoryColumn(List<({String name, int count})> visibleGroups, bool isMobile) {
    final allNames = [for (final g in groupCounts) g.name];
    return Column(children: [
      if (isMobile)
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
          child: Row(children: [
            Expanded(
              child: TextField(
                decoration: searchDecoration(AppL10n.tr('search_all_chans')),
                onChanged: (v) {
                  deb?.cancel();
                  deb = Timer(const Duration(milliseconds: 250), () {
                    query = v;
                    if (v.trim().isNotEmpty) _mobileShowChannels = true;
                    _filterChanged();
                  });
                },
              ),
            ),
            IconButton(
              tooltip: AppL10n.tr('cat_toggle_title'),
              icon: const Icon(Icons.visibility_off_outlined, size: 20, color: kTextMuted),
              onPressed: allNames.isEmpty ? null : () => _showCategoryManagerDialog(context, s, 'live', allNames),
            ),
          ]),
        ),
      Expanded(
        child: ListView(
          padding: const EdgeInsets.symmetric(vertical: 6),
          children: [
            if (widget.mode == ViewMode.live) ...[
              _catRow(
                icon: Icons.sensors_rounded,
                iconColor: Theme.of(context).colorScheme.primary,
                label: AppL10n.tr('home_cards'),
                selected: _showStartCards,
                onTap: () async {
                  setState(() {
                    _showStartCards = true;
                    smartGroup = '';
                    group = '';
                    customGroupId = '';
                    _mobileShowChannels = true;
                  });
                  await _loadStartRows();
                },
              ),
              if (widget.onNavigateTab != null) ...[
                _catRow(
                  icon: Icons.calendar_view_day_rounded,
                  iconColor: kTextSoft,
                  label: AppL10n.tr('guide'),
                  selected: false,
                  onTap: () => widget.onNavigateTab!(3),
                ),
                _catRow(
                  icon: Icons.search_rounded,
                  iconColor: kTextSoft,
                  label: AppL10n.tr('search_channel'),
                  selected: false,
                  onTap: () => widget.onNavigateTab!(1),
                ),
              ],
              _catRow(
                icon: Icons.grid_view_rounded,
                iconColor: kGold,
                label: AppL10n.tr('multiview'),
                selected: false,
                onTap: () {
                  if (_previewPlayer != null) {
                    _stopPreview();
                    setState(() {});
                  }
                  Navigator.push(context, MaterialPageRoute(builder: (_) => MultiviewScreen(s)));
                },
              ),
            ],
            _catRow(
              icon: Icons.star_rounded,
              iconColor: kGold,
              label: AppL10n.tr('favorites'),
              count: smartCounts['fav'] ?? 0,
              selected: !_showStartCards && smartGroup == 'fav',
              onTap: () {
                _showStartCards = false;
                smartGroup = 'fav';
                group = '';
                customGroupId = '';
                _mobileShowChannels = true;
                _filterChanged();
              },
            ),
            if (widget.mode == ViewMode.live)
              _catRow(
                icon: Icons.add_rounded,
                iconColor: kTextSoft,
                label: AppL10n.tr('new_chan_list'),
                selected: false,
                onTap: _createCustomGroup,
              ),
            for (final cg in customGroups)
              _catRow(
                icon: Icons.folder_special_rounded,
                iconColor: kGold,
                label: cg.name,
                count: cg.count,
                selected: !_showStartCards && customGroupId == cg.id,
                onTap: () {
                  _showStartCards = false;
                  customGroupId = cg.id;
                  smartGroup = '';
                  group = '';
                  _mobileShowChannels = true;
                  _filterChanged();
                },
              ),
            const SizedBox(height: 6),
            _catRow(
              label: AppL10n.tr('all_channels'),
              count: smartCounts['all'] ?? 0,
              selected: !_showStartCards && smartGroup == 'all',
              onTap: () {
                _showStartCards = false;
                smartGroup = 'all';
                group = '';
                customGroupId = '';
                _mobileShowChannels = true;
                _filterChanged();
              },
            ),
            for (final d in _smartDefs)
              if ((smartCounts[d.$1] ?? 0) > 0)
                _catRow(
                  icon: Icons.sensors_rounded,
                  label: d.$2,
                  count: smartCounts[d.$1],
                  selected: !_showStartCards && smartGroup == d.$1,
                  onTap: () {
                    _showStartCards = false;
                    smartGroup = d.$1;
                    group = '';
                    customGroupId = '';
                    _mobileShowChannels = true;
                    _filterChanged();
                  },
                ),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Divider(height: 1),
            ),
            for (final g in visibleGroups)
              _catRow(
                label: g.name,
                count: g.count,
                selected: !_showStartCards && smartGroup.isEmpty && customGroupId.isEmpty && group == g.name,
                onTap: () {
                  _showStartCards = false;
                  group = g.name;
                  smartGroup = '';
                  customGroupId = '';
                  _mobileShowChannels = true;
                  _filterChanged();
                },
              ),
          ],
        ),
      ),
    ]);
  }

  Widget _buildChannelCard(Channel c, int i) {
    final accent = Theme.of(context).colorScheme.primary;
    final panelBg = Theme.of(context).colorScheme.surface;
    final isLiveCompact = widget.mode == ViewMode.live;
    final isPreviewing = isLiveCompact && _previewChannel?.url == c.url;

    Widget smallActionBtn({
      required IconData icon,
      required Color color,
      required VoidCallback onTap,
    }) {
      return StatefulBuilder(builder: (bCtx, setBtn) {
        return InkWell(
          borderRadius: BorderRadius.circular(7),
          onFocusChange: (_) => setBtn(() {}),
          onTap: onTap,
          child: Builder(builder: (bInner) {
            final bf = Focus.of(bInner).hasPrimaryFocus;
            return Container(
              width: isLiveCompact ? 26 : 34,
              height: isLiveCompact ? 26 : 34,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: bf ? Colors.white : Colors.white.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(7),
                border: Border.all(
                  color: bf ? accent : Colors.white.withValues(alpha: 0.10),
                  width: bf ? 1.8 : 0.8,
                ),
              ),
              child: Icon(icon, size: isLiveCompact ? 13 : 17, color: bf ? const Color(0xFF0A0F1D) : color),
            );
          }),
        );
      });
    }

    return Padding(
      padding: EdgeInsets.symmetric(horizontal: isLiveCompact ? 6 : 10, vertical: isLiveCompact ? 1.5 : 4),
      child: Row(
        children: [
          Expanded(
            child: StatefulBuilder(builder: (ctx, setLocal) {
              return InkWell(
                borderRadius: BorderRadius.circular(isLiveCompact ? 8 : 14),
                focusColor: accent.withValues(alpha: 0.22),
                onFocusChange: (f) {
                  setLocal(() {});
                  if (f && _focusedChannel?.url != c.url && mounted) {
                    setState(() => _focusedChannel = c);
                  }
                },
                onTap: () => _open(c, i),
                onLongPress: isLiveCompact ? () => _channelActions(c) : null,
                child: Builder(builder: (innerCtx) {
                  final focused = Focus.of(innerCtx).hasPrimaryFocus;
                  final isLiquid = isLiquidGlassTheme(s.themeId);
                  return Container(
                    padding: EdgeInsets.symmetric(horizontal: isLiveCompact ? 6 : 12, vertical: isLiveCompact ? 3 : 10),
                    decoration: isLiquid
                        ? liquidGlassBox(radius: isLiveCompact ? 8 : 14, focused: focused, accent: accent, fillAlpha: focused ? 0.68 : 0.44)
                        : BoxDecoration(
                            color: focused
                                ? accent.withValues(alpha: 0.28)
                                : (isPreviewing ? accent.withValues(alpha: 0.14) : panelBg),
                            borderRadius: BorderRadius.circular(isLiveCompact ? 8 : 14),
                            border: Border.all(
                              color: focused ? Colors.white : (isPreviewing ? accent : kBorderSoft),
                              width: focused ? 2.0 : (isPreviewing ? 1.2 : 0.8),
                            ),
                            boxShadow: focused ? [BoxShadow(color: accent.withValues(alpha: 0.4), blurRadius: 6)] : null,
                          ),
                    child: Row(children: [
                      ChannelLogo(
                        c.logo,
                        name: c.displayName,
                        width: isLiveCompact ? 24 : 50,
                        height: isLiveCompact ? 18 : 38,
                      ),
                      SizedBox(width: isLiveCompact ? 6 : 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                          Row(children: [
                            if (isPreviewing) ...[
                              Icon(Icons.play_arrow_rounded, size: 12, color: accent),
                              const SizedBox(width: 2),
                            ],
                            Flexible(
                              child: Text(
                                c.displayName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: isLiveCompact ? 11 : 14.5,
                                  fontWeight: FontWeight.w700,
                                  color: kText,
                                  height: 1.1,
                                ),
                              ),
                            ),
                            if (c.qualityTag.isNotEmpty) ...[
                              const SizedBox(width: 4),
                              TagPill(c.qualityTag, color: accent.withValues(alpha: 0.18), textColor: accent),
                            ] else if (c.variants.length > 1) ...[
                              const SizedBox(width: 4),
                              TagPill(AppL10n.tr('sources_count', {'n': '${c.variants.length}'}), color: accent.withValues(alpha: 0.18), textColor: accent),
                            ],
                          ]),
                          if (c.nowTitle.isNotEmpty || !isLiveCompact) ...[
                            SizedBox(height: isLiveCompact ? 1 : 3),
                            Text(
                              c.nowTitle.isNotEmpty ? c.nowTitle : c.group,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: kTextMuted, fontSize: isLiveCompact ? 9.2 : 12, height: 1.1),
                            ),
                          ],
                        ]),
                      ),
                    ]),
                  );
                }),
              );
            }),
          ),
          const SizedBox(width: 4),
          smallActionBtn(
            icon: c.fav ? Icons.favorite : Icons.favorite_border,
            color: c.fav ? accent : kTextMuted,
            onTap: () {
              setState(() => c.fav = !c.fav);
              s.toggleFav(c.url);
            },
          ),
          if (isLiveCompact) ...[
            const SizedBox(width: 3),
            smallActionBtn(
              icon: Icons.more_vert,
              color: kTextMuted,
              onTap: () => _channelActions(c),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildRightInfoPanel(Channel? c) {
    final displayChan = _previewChannel ?? c;
    if (displayChan == null) return const SizedBox.shrink();
    final accent = Theme.of(context).colorScheme.primary;
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final prog = displayChan.nowStop > displayChan.nowStart
        ? ((now - displayChan.nowStart) / (displayChan.nowStop - displayChan.nowStart)).clamp(0.0, 1.0).toDouble()
        : 0.0;
    final hasPreview = _previewCtrl != null && _previewChannel != null;
    final previewIdx = _previewIndex >= 0 ? _previewIndex : items.indexWhere((x) => x.url == displayChan.url);

    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 8, 16, 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        AspectRatio(
          aspectRatio: 16 / 9,
          child: StatefulBuilder(builder: (ctx, setLocal) {
            return InkWell(
              borderRadius: BorderRadius.circular(14),
              onFocusChange: (_) => setLocal(() {}),
              onTap: () {
                if (hasPreview) {
                  _openFullscreen(_previewChannel!, previewIdx >= 0 ? previewIdx : 0);
                } else {
                  _startPreview(displayChan, previewIdx >= 0 ? previewIdx : 0);
                }
              },
              child: Builder(builder: (innerCtx) {
                final focused = Focus.of(innerCtx).hasFocus;
                return Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFF070A12),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: focused ? Colors.white : (hasPreview ? accent.withValues(alpha: 0.7) : kBorderSoft),
                      width: focused ? 2.2 : 1.2,
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Stack(fit: StackFit.expand, children: [
                    if (hasPreview)
                      Video(controller: _previewCtrl!, controls: NoVideoControls, fit: BoxFit.contain)
                    else
                      Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        ChannelLogo(displayChan.logo, name: displayChan.displayName, width: 64, height: 48),
                        const SizedBox(height: 10),
                        Icon(Icons.play_circle_outline_rounded, color: accent, size: 34),
                        const SizedBox(height: 4),
                        Text(
                          displayChan.displayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w700),
                        ),
                      ]),
                    if (_previewLoading)
                      Container(
                        color: Colors.black54,
                        child: Center(child: CircularProgressIndicator(color: accent, strokeWidth: 2.5)),
                      ),
                    Positioned(
                      left: 8,
                      top: 8,
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        const LiveBadge(),
                        if (hasPreview) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.65), borderRadius: BorderRadius.circular(6)),
                            child: const Text('Tam ekran: OK', style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700)),
                          ),
                        ],
                      ]),
                    ),
                    if (hasPreview)
                      Positioned(
                        right: 8,
                        bottom: 8,
                        child: Container(
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.65), borderRadius: BorderRadius.circular(6)),
                          child: const Icon(Icons.fullscreen_rounded, color: Colors.white, size: 16),
                        ),
                      ),
                  ]),
                );
              }),
            );
          }),
        ),
        const SizedBox(height: 8),
        Text(
          displayChan.displayName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: kText, letterSpacing: -0.2),
        ),
        const SizedBox(height: 4),
        if (displayChan.nowTitle.isNotEmpty) ...[
          Text(
            '${hm(displayChan.nowStart)} · ${displayChan.nowTitle}',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: kTextSoft, fontSize: 11.5, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 5),
          LinearProgressIndicator(value: prog, minHeight: 3, color: accent, borderRadius: BorderRadius.circular(2)),
          if (displayChan.nextTitle.isNotEmpty) ...[
            const SizedBox(height: 5),
            Text(
              AppL10n.tr('next_prog', {'title': displayChan.nextTitle}),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: kTextMuted, fontSize: 10.5),
            ),
          ],
        ] else
          Text(AppL10n.tr('no_epg_for_chan'), style: const TextStyle(color: kTextMuted, fontSize: 11)),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (s.sources.isEmpty) return Center(child: Text(AppL10n.tr('add_playlist_hint')));
    final w = MediaQuery.of(context).size.width;
    final wide = w >= 760 && widget.mode == ViewMode.live;
    final showRightInfo = w >= 760 && widget.mode == ViewMode.live;
    final visibleGroups = [for (final g in groupCounts) if (!s.hiddenCats.contains('live|${g.name}')) g];
    final accent = Theme.of(context).colorScheme.primary;

    final compactRightTools = Row(mainAxisSize: MainAxisSize.min, children: [
      if (query.trim().isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(right: 6),
          child: InputChip(
            visualDensity: VisualDensity.compact,
            label: Text(query, style: const TextStyle(fontSize: 11.5)),
            onDeleted: () {
              query = '';
              _filterChanged();
            },
          ),
        ),
      StatefulBuilder(builder: (ctx, setLocal) {
        return InkWell(
          borderRadius: BorderRadius.circular(18),
          onFocusChange: (_) => setLocal(() {}),
          onTap: _showChannelSearchDialog,
          child: Builder(builder: (innerCtx) {
            final focused = Focus.of(innerCtx).hasFocus;
            return Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                color: focused ? Colors.white : Colors.white.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: focused ? accent : Colors.white.withValues(alpha: 0.18), width: focused ? 2.2 : 1),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.search_rounded, size: 15, color: focused ? const Color(0xFF0A0F1D) : Colors.white),
                const SizedBox(width: 6),
                Text(
                  AppL10n.tr('search_channel'),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: focused ? const Color(0xFF0A0F1D) : Colors.white,
                  ),
                ),
              ]),
            );
          }),
        );
      }),
      if (widget.mode == ViewMode.live) ...[
        const SizedBox(width: 6),
        IconButton(
          tooltip: AppL10n.tr('multiview'),
          icon: Icon(Icons.view_quilt_rounded, color: accent, size: 20),
          onPressed: () {
            if (_previewPlayer != null) {
              _stopPreview();
              setState(() {});
            }
            Navigator.push(context, MaterialPageRoute(builder: (_) => MultiviewScreen(s)));
          },
        ),
      ],
    ]);

    final channelListCol = Column(children: [
      if (s.error != null)
        Padding(
          padding: const EdgeInsets.all(10),
          child: Text(s.error!, style: const TextStyle(color: kLive)),
        ),
      Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 12, 6),
        child: Row(children: [
          if (!wide && widget.mode == ViewMode.live)
            IconButton(
              icon: const Icon(Icons.arrow_back_rounded),
              tooltip: AppL10n.tr('back_to_cats'),
              onPressed: () => setState(() {
                _mobileShowChannels = false;
                query = '';
              }),
            ),
          Expanded(
            child: ExcludeFocus(
              child: Text(
                '$_currentCategoryLabel · ${items.length}${more ? '+' : ''}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Colors.white),
              ),
            ),
          ),
          if (!showRightInfo || !wide) compactRightTools,
        ]),
      ),
      Expanded(
        child: (busy || _reloading) && items.isEmpty
            ? Center(child: CircularProgressIndicator(color: accent))
            : items.isEmpty
                ? Center(child: Text(AppL10n.tr('no_chans_in_cat')))
                : ListView.builder(
                controller: scroll,
                addAutomaticKeepAlives: false,
                padding: const EdgeInsets.only(bottom: 16),
                itemCount: items.length + (more ? 1 : 0),
                itemBuilder: (context, i) {
                  if (i >= items.length) {
                    return Padding(padding: const EdgeInsets.all(16), child: Center(child: CircularProgressIndicator(color: accent)));
                  }
                  return _buildChannelCard(items[i], i);
                },
              ),
      ),
    ]);

    if (!wide) {
      // Mobil (< 760dp): Önce Kategori Listesi, seçilince Kanal Kartları
      if (widget.mode == ViewMode.live && !_mobileShowChannels && query.trim().isEmpty) {
        return _buildCategoryColumn(visibleGroups, true);
      }
      return channelListCol;
    }

    // TV / Windows (>= 760dp): Dar 140dp kategori menüsü + Başlangıç kartları veya 3 sütunlu Canlı TV (Büyük Mini Önizleme)
    return Row(children: [
      SizedBox(
        width: 140,
        child: FocusTraversalGroup(child: _buildCategoryColumn(visibleGroups, false)),
      ),
      if (_showStartCards && widget.mode == ViewMode.live)
        Expanded(
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Row(children: [
                const Spacer(),
                compactRightTools,
              ]),
            ),
            Expanded(child: FocusTraversalGroup(child: _buildStartCardsView(accent))),
          ]),
        )
      else ...[
        if (showRightInfo) ...[
          SizedBox(
            width: 268,
            child: FocusTraversalGroup(child: channelListCol),
          ),
          Expanded(
            child: FocusTraversalGroup(
              child: Column(children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 6, 14, 0),
                  child: Row(children: [
                    const Spacer(),
                    compactRightTools,
                  ]),
                ),
                Expanded(child: _buildRightInfoPanel(_focusedChannel ?? (items.isNotEmpty ? items.first : null))),
              ]),
            ),
          ),
        ] else
          Expanded(
            child: FocusTraversalGroup(child: channelListCol),
          ),
      ],
    ]);
  }

  Future<void> _showChannelSearchDialog() async {
    final res = await showTvSearchDialog(
      context,
      title: AppL10n.tr('search_channel'),
      initialQuery: query,
      hint: AppL10n.tr('type_chan_name'),
    );
    if (res != null && mounted) {
      _showStartCards = false;
      query = res.trim();
      _mobileShowChannels = true;
      _filterChanged();
    }
  }

  Future<void> _loadStartRows() async {
    final src = s.active?.id;
    if (src == null) return;
    final out = <String, List<Channel>>{};
    for (final d in _smartDefs) {
      final list = await Db.channels(
        src: src,
        profile: s.profile.id,
        kids: s.profile.kids,
        smartGroup: d.$1,
        limit: 12,
      );
      if (list.isNotEmpty) out[d.$2] = list;
    }
    if (mounted) setState(() => _startRows = out);
  }

  Widget _buildStartCardsView(Color accent) {
    if (_startRows.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    const cardGradients = [
      [Color(0xFF0F766E), Color(0xFF134E4A)],
      [Color(0xFF1D4ED8), Color(0xFF1E3A8A)],
      [Color(0xFF9333EA), Color(0xFF581C87)],
      [Color(0xFFBE123C), Color(0xFF881337)],
      [Color(0xFFB45309), Color(0xFF78350F)],
    ];
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        for (final entry in _startRows.entries)
          FocusTraversalGroup(
            policy: ReadingOrderTraversalPolicy(),
            child: Padding(
              padding: const EdgeInsets.only(bottom: 18),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(entry.key, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                SizedBox(
                  height: 134,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
                    itemCount: entry.value.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 12),
                    itemBuilder: (_, i) {
                      final c = entry.value[i];
                      final grad = cardGradients[i % cardGradients.length];
                      return SizedBox(
                        width: 210,
                        child: StatefulBuilder(builder: (ctx, setLocal) {
                          return InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onFocusChange: (_) => setLocal(() {}),
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => PlayerScreen(
                                  s,
                                  channelItem(c, ua: s.active?.effectiveUa ?? kUa, zapList: entry.value, zapIndex: i),
                                ),
                              ),
                            ),
                            onLongPress: () => _channelActions(c),
                            child: Builder(builder: (innerCtx) {
                              final focused = Focus.of(innerCtx).hasFocus;
                              final isLiquid = isLiquidGlassTheme(s.themeId);
                              return AnimatedScale(
                                scale: focused ? 1.04 : 1.0,
                                duration: const Duration(milliseconds: 110),
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: isLiquid ? const Color(0x88142038) : kSurface,
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: focused ? Colors.white : (isLiquid ? Colors.white.withValues(alpha: 0.24) : kBorder),
                                      width: focused ? 2.5 : 1,
                                    ),
                                    boxShadow: focused
                                        ? [BoxShadow(color: accent.withValues(alpha: isLiquid ? 0.6 : 0.5), blurRadius: isLiquid ? 16 : 12)]
                                        : null,
                                  ),
                                  clipBehavior: Clip.antiAlias,
                                  child: Column(children: [
                                    Expanded(
                                      child: Container(
                                        width: double.infinity,
                                        decoration: BoxDecoration(
                                          gradient: LinearGradient(colors: grad, begin: Alignment.topLeft, end: Alignment.bottomRight),
                                        ),
                                        child: Stack(children: [
                                          Center(
                                            child: Padding(
                                              padding: const EdgeInsets.all(10),
                                              child: ChannelLogo(c.logo, name: c.displayName),
                                            ),
                                          ),
                                          Positioned(
                                            top: 6,
                                            left: 8,
                                            child: Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                              decoration: BoxDecoration(color: kLive, borderRadius: BorderRadius.circular(5)),
                                              child: Text(AppL10n.tr('live_badge'), style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: Colors.white)),
                                            ),
                                          ),
                                          if (c.qualityTag.isNotEmpty)
                                            Positioned(
                                              top: 6,
                                              right: 8,
                                              child: Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(5)),
                                                child: Text(c.qualityTag, style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: Colors.white)),
                                              ),
                                            ),
                                        ]),
                                      ),
                                    ),
                                    Container(
                                      width: double.infinity,
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                                      color: kPanel,
                                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                        Text(c.displayName, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                                        Text(c.group.isEmpty ? entry.key : c.group,
                                            maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10, color: kTextMuted)),
                                      ]),
                                    ),
                                  ]),
                                ),
                              );
                            }),
                          );
                        }),
                      );
                    },
                  ),
                ),
              ]),
            ),
          ),
      ],
    );
  }
}

class ProgrammesScreen extends StatefulWidget {
  final AppState state;
  final Channel channel;
  const ProgrammesScreen(this.state, this.channel, {super.key});
  @override
  State<ProgrammesScreen> createState() => _ProgrammesScreenState();
}

class _ProgrammesScreenState extends State<ProgrammesScreen> {
  List<Programme>? list;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    Db.programmes(widget.channel.sourceId, widget.channel.epgId, now - 2 * 86400, now + 7 * 86400).then((r) {
      if (mounted) setState(() => list = r);
    });
  }

  void _play() => Navigator.push(
      context, MaterialPageRoute(builder: (_) => PlayerScreen(widget.state, channelItem(widget.channel, ua: widget.state.active?.effectiveUa ?? kUa))));

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final l = list;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.channel.displayName),
        actions: [IconButton(icon: const Icon(Icons.play_circle_fill, color: kCyan), onPressed: _play)],
      ),
      body: l == null
          ? const Center(child: CircularProgressIndicator(color: kCyan))
          : l.isEmpty
              ? Center(child: Text(AppL10n.tr('no_prog_now')))
              : ListView.builder(
                  itemCount: l.length,
                  itemBuilder: (context, i) {
                    final p = l[i];
                    final isNow = p.start <= now && p.stop > now;
                    final isPast = p.stop <= now;
                    final isFuture = p.start > now;
                    final newDay = i == 0 || dayLabel(l[i - 1].start) != dayLabel(p.start);
                    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      if (newDay)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                          child: Text(dayLabel(p.start), style: Theme.of(context).textTheme.titleSmall?.copyWith(color: kCyan)),
                        ),
                      ListTile(
                        leading: Text(hm(p.start), style: const TextStyle(fontWeight: FontWeight.bold)),
                        title: Text(p.title, style: TextStyle(color: isNow ? kCyan : null)),
                        subtitle: p.desc.isEmpty ? null : Text(p.desc, maxLines: 2, overflow: TextOverflow.ellipsis),
                        trailing: isNow
                            ? const Icon(Icons.play_arrow_rounded, color: kCyan)
                            : isFuture
                                ? IconButton(
                                    icon: const Icon(Icons.notifications_none_rounded, color: kGold),
                                    tooltip: AppL10n.tr('add_reminder'),
                                    onPressed: () async {
                                      await Db.addReminder(widget.state.profile.id, widget.channel.displayName, widget.channel.url, p);
                                      if (context.mounted) {
                                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(AppL10n.tr('reminder_added', {'title': p.title}))));
                                      }
                                    },
                                  )
                                : isPast && widget.channel.streamId.isNotEmpty
                                    ? IconButton(
                                        icon: const Icon(Icons.history_rounded, color: kTextSoft),
                                        tooltip: AppL10n.tr('watch_catchup'),
                                        onPressed: () {
                                          final src = widget.state.active;
                                          if (src == null) return;
                                          final u = xtreamCatchupUrl(src, widget.channel, p);
                                          if (u == null) return;
                                          Navigator.push(
                                            context,
                                            MaterialPageRoute(
                                              builder: (_) => PlayerScreen(
                                                widget.state,
                                                PlayItem(title: p.title, url: u, kind: 'catchup', userAgent: src.effectiveUa),
                                              ),
                                            ),
                                          );
                                        },
                                      )
                                    : null,
                        onTap: isNow ? _play : null,
                      ),
                    ]);
                  },
                ),
    );
  }
}

// ===================== Film / Dizi Duvarı =====================
class VodView extends StatefulWidget {
  final AppState state;
  final String? kind; // 'movie' | 'series' | null
  final bool watchOnly;
  const VodView(this.state, {this.kind, this.watchOnly = false, super.key});
  @override
  State<VodView> createState() => _VodViewState();
}

class _VodViewState extends State<VodView> {
  final scroll = ScrollController();
  final List<MediaItem> items = [];
  int _rawOffset = 0;
  List<String> cats = [];
  List<MediaItem> _recentItems = [];
  List<({String title, List<MediaItem> items})> _catRows = [];
  MediaItem? _focusedItem;
  final Map<String, VodDetail> _detailCache = {};
  Timer? _detailDeb;
  int _totalCount = 0;
  bool _rowsLoading = false;
  bool _rowMode = true;
  String query = '', cat = '', sort = 'default';
  String _filterYear = '', _filterTag = '';
  double _filterMinRating = 0;
  bool more = true, busy = false;
  int gen = 0, ver = -1, vVer = -1, wVer = -1;
  Timer? deb;

  AppState get s => widget.state;
  String? get _vodSrc => s.mergeVodSources ? '*' : s.active?.id;
  bool get _hasAdvFilter => _filterYear.isNotEmpty || _filterTag.isNotEmpty || _filterMinRating > 0;
  bool get _showRows => !widget.watchOnly && _rowMode && cat.isEmpty && query.trim().isEmpty && sort == 'default' && !_hasAdvFilter;

  @override
  void initState() {
    super.initState();
    s.addListener(_onState);
    scroll.addListener(() {
      if (scroll.hasClients && scroll.position.pixels > scroll.position.maxScrollExtent - 600) _more();
    });
    _reload();
  }

  @override
  void dispose() {
    s.removeListener(_onState);
    deb?.cancel();
    _detailDeb?.cancel();
    scroll.dispose();
    super.dispose();
  }

  void _onState() {
    if (ver != s.dataVersion || vVer != s.vodVersion || (widget.watchOnly && wVer != s.watchVersion)) _reload();
  }

  Future<void> _reload() async {
    ver = s.dataVersion;
    vVer = s.vodVersion;
    wVer = s.watchVersion;
    gen++;
    items.clear();
    _rawOffset = 0;
    _recentItems = [];
    _catRows = [];
    more = true;
    busy = false;
    final src = _vodSrc;
    if (src == null || src.isEmpty) {
      cats = [];
      if (mounted) setState(() {});
      return;
    }
    if (!widget.watchOnly) {
      final c = await Db.cats(src, widget.kind, kids: s.profile.kids);
      if (!mounted) return;
      cats = c;
      if (!cats.contains(cat)) cat = '';
    }
    if (_showRows) {
      await _loadRows();
    } else {
      await _more();
    }
  }

  Future<void> _loadRows() async {
    final src = _vodSrc;
    if (src == null || src.isEmpty) return;
    final myGen = gen;
    if (mounted) setState(() => _rowsLoading = true);
    final catPrefix = widget.kind ?? 'vod';
    final visibleCats = [for (final c in cats) if (!s.hiddenCats.contains('$catPrefix|$c')) c];
    final recent = await Db.items(
      src: src,
      profile: s.profile.id,
      kind: widget.kind,
      kids: s.profile.kids,
      sort: 'recent',
      limit: 16,
    );
    if (myGen != gen || !mounted) return;
    final rows = <({String title, List<MediaItem> items})>[];
    for (final c in visibleCats.take(12)) {
      final list = await Db.items(
        src: src,
        profile: s.profile.id,
        kind: widget.kind,
        cat: c,
        kids: s.profile.kids,
        limit: 14,
      );
      if (myGen != gen || !mounted) return;
      if (list.isNotEmpty) rows.add((title: c, items: list));
    }
    if (myGen != gen || !mounted) return;
    final total = widget.kind != null ? await Db.countItems(src, widget.kind!) : recent.length;
    if (myGen != gen || !mounted) return;
    setState(() {
      _recentItems = recent;
      _catRows = rows;
      _totalCount = total;
      _rowsLoading = false;
      if (_focusedItem == null && recent.isNotEmpty) {
        _focusedItem = recent.first;
        _scheduleDetailFetch(recent.first);
      }
    });
  }

  void _scheduleDetailFetch(MediaItem it) {
    if (_detailCache.containsKey(it.key)) return;
    _detailDeb?.cancel();
    _detailDeb = Timer(const Duration(milliseconds: 240), () async {
      final src = s.sources.where((x) => x.id == it.sourceId).firstOrNull ?? s.active;
      if (src == null) return;
      try {
        final d = await fetchVodDetail(src, it, tmdbApiKey: s.tmdbApiKey);
        if (mounted) {
          setState(() => _detailCache[it.key] = d);
        }
      } catch (_) {}
    });
  }

  Future<void> _more() async {
    final src = _vodSrc;
    if (src == null || src.isEmpty || busy || !more) return;
    busy = true;
    final myGen = gen;
    final effectiveQ = [
      if (query.trim().isNotEmpty) query.trim(),
      if (_filterYear.isNotEmpty) _filterYear,
      if (_filterTag.isNotEmpty) _filterTag,
    ].join(' ');
    final r = await Db.items(
      src: src,
      profile: s.profile.id,
      kind: widget.kind,
      cat: cat,
      q: effectiveQ,
      watchOnly: widget.watchOnly,
      kids: s.profile.kids,
      sort: sort,
      offset: _rawOffset,
    );
    if (myGen != gen) return;
    busy = false;
    if (!mounted) return;
    _rawOffset += r.length;
    final filtered = _filterMinRating > 0
        ? r.where((it) => (double.tryParse(it.rating) ?? 0) >= _filterMinRating).toList()
        : r;
    items.addAll(filtered);
    more = r.length >= Db.pageSize;
    setState(() {});
  }

  Future<void> _showAdvancedFilterDialog() async {
    var y = _filterYear;
    var tag = _filterTag;
    var minR = _filterMinRating;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(AppL10n.tr('adv_filters')),
          content: SizedBox(
            width: 460,
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(AppL10n.tr('year_lbl'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
              const SizedBox(height: 6),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final yr in ['', '2026', '2025', '2024', '2023', '2022', '2021', '2020'])
                  ChoiceChip(
                    label: Text(yr.isEmpty ? AppL10n.tr('all') : yr),
                    selected: y == yr,
                    onSelected: (_) => setLocal(() => y = yr),
                  ),
              ]),
              const SizedBox(height: 14),
              Text(AppL10n.tr('min_rating_lbl'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
              const SizedBox(height: 6),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final rt in [0.0, 6.0, 7.0, 8.0])
                  ChoiceChip(
                    label: Text(rt == 0 ? AppL10n.tr('all') : '★ ${rt.toInt()}+'),
                    selected: minR == rt,
                    onSelected: (_) => setLocal(() => minR = rt),
                  ),
              ]),
              const SizedBox(height: 14),
              Text(AppL10n.tr('tag_lbl'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
              const SizedBox(height: 6),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final tg in [('', AppL10n.tr('all')), ('TR', 'TR'), ('EN', AppL10n.tr('lang_en')), ('4K', '4K UHD')])
                  ChoiceChip(
                    label: Text(tg.$2),
                    selected: tag == tg.$1,
                    onSelected: (_) => setLocal(() => tag = tg.$1),
                  ),
              ]),
            ]),
          ),
          actions: [
            TextButton(
              onPressed: () {
                y = '';
                tag = '';
                minR = 0;
                Navigator.pop(ctx, true);
              },
              child: Text(AppL10n.tr('clear_btn')),
            ),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(AppL10n.tr('apply'))),
          ],
        ),
      ),
    );
    if (ok == true && mounted) {
      _filterYear = y;
      _filterTag = tag;
      _filterMinRating = minR;
      _filterChanged();
    }
  }

  void _filterChanged() {
    gen++;
    items.clear();
    _rawOffset = 0;
    more = true;
    busy = false;
    if (scroll.hasClients) scroll.jumpTo(0);
    if (_showRows) {
      _loadRows();
    } else {
      _more();
    }
  }

  void _open(MediaItem it) {
    final Widget page = it.kind == 'series' ? SeriesScreen(s, it) : MovieDetailScreen(s, it);
    Navigator.push(context, MaterialPageRoute(builder: (_) => page));
  }

  void _toggleQuickWatch(MediaItem it) {
    setState(() => it.watch = !it.watch);
    s.toggleWatch(it.key);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 2),
        content: Text(AppL10n.tr(it.watch ? 'fav_added' : 'fav_removed', {'name': it.name})),
      ),
    );
  }

  Widget _tile(MediaItem it) {
    final accent = Theme.of(context).colorScheme.primary;
    final watched = s.watchedKeys.contains(it.key);
    final qTag = extractQualityTag(it.name);
    final is4k = qTag == '4K';
    final yearMatch = RegExp(r'\b(19\d{2}|20\d{2})\b').firstMatch(it.name);
    final yearStr = yearMatch?.group(1) ?? AppL10n.tr(it.kind == 'series' ? 'series_singular' : 'movie_singular');
    return StatefulBuilder(builder: (ctx, setLocal) {
      return InkWell(
        borderRadius: BorderRadius.circular(14),
        focusColor: accent.withValues(alpha: 0.24),
        onFocusChange: (has) {
          setLocal(() {});
          if (has && _focusedItem?.key != it.key) {
            setState(() => _focusedItem = it);
            _scheduleDetailFetch(it);
          }
        },
        onTap: () => _open(it),
        onLongPress: () => _toggleQuickWatch(it),
        child: Builder(builder: (innerCtx) {
          final focused = Focus.of(innerCtx).hasFocus;
          final isLiquid = isLiquidGlassTheme(s.themeId);
          return AnimatedScale(
            scale: focused ? 1.05 : 1.0,
            duration: const Duration(milliseconds: 120),
            curve: Curves.easeOutCubic,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: focused
                          ? (isLiquid ? Colors.white : accent)
                          : (isLiquid ? Colors.white.withValues(alpha: 0.22) : kBorderSoft),
                      width: focused ? 3.0 : 1,
                    ),
                    boxShadow: (!Platform.isWindows && focused)
                        ? [BoxShadow(color: accent.withValues(alpha: 0.6), blurRadius: 16, spreadRadius: 1)]
                        : null,
                  ),
                  clipBehavior: Platform.isWindows ? Clip.hardEdge : Clip.antiAlias,
                  child: Stack(fit: StackFit.expand, children: [
                    it.poster.isEmpty
                        ? Container(color: kSurface2, child: const Icon(Icons.movie_outlined, size: 36, color: kTextMuted))
                        : Image.network(
                            it.poster,
                            fit: BoxFit.cover,
                            cacheWidth: Platform.isWindows ? 180 : 260,
                            filterQuality: FilterQuality.low,
                            errorBuilder: (_, __, ___) => Container(color: kSurface2, child: const Icon(Icons.movie_outlined, size: 36)),
                          ),
                    Positioned(
                      top: 7,
                      left: 7,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.72), borderRadius: BorderRadius.circular(5)),
                        child: Text(
                          AppL10n.tr(it.kind == 'series' ? 'series_badge' : 'movie_badge'),
                          style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: Colors.white, letterSpacing: 0.4),
                        ),
                      ),
                    ),
                    if (is4k)
                      Positioned(
                        top: 7,
                        right: 7,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(color: const Color(0xFFFACC15), borderRadius: BorderRadius.circular(5)),
                          child: const Text('4K', style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w900, color: Colors.black)),
                        ),
                      )
                    else if (it.watch || watched)
                      Positioned(
                        top: 6,
                        right: 6,
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          if (watched)
                            Container(
                              padding: const EdgeInsets.all(3),
                              margin: const EdgeInsets.only(right: 3),
                              decoration: BoxDecoration(color: Colors.black87, borderRadius: BorderRadius.circular(6)),
                              child: Icon(Icons.check_circle_rounded, size: 13, color: accent),
                            ),
                          if (it.watch)
                            Container(
                              padding: const EdgeInsets.all(3),
                              decoration: BoxDecoration(color: Colors.black87, borderRadius: BorderRadius.circular(6)),
                              child: const Icon(Icons.favorite_rounded, size: 13, color: kLive),
                            ),
                        ]),
                      ),
                    Positioned(right: 6, bottom: 6, child: RatingBadge(it.rating)),
                  ]),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                it.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  color: focused ? Colors.white : kText,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                yearStr,
                maxLines: 1,
                style: const TextStyle(fontSize: 10.5, color: kTextMuted),
              ),
            ]),
          );
        }),
      );
    });
  }

  Future<void> _showSearchDialog() async {
    final res = await showTvSearchDialog(
      context,
      title: AppL10n.tr(widget.kind == 'series' ? 'search_series' : 'search_movie'),
      initialQuery: query,
      hint: AppL10n.tr(widget.kind == 'series' ? 'type_series_name' : 'type_movie_name'),
    );
    if (res != null && mounted) {
      query = res.trim();
      _filterChanged();
    }
  }

  Widget _filterTile({
    required IconData icon,
    required String value,
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final accent = Theme.of(context).colorScheme.primary;
    return StatefulBuilder(builder: (ctx, setLocal) {
      return InkWell(
        borderRadius: BorderRadius.circular(10),
        onFocusChange: (_) => setLocal(() {}),
        onTap: onTap,
        child: Builder(builder: (innerCtx) {
          final focused = Focus.of(innerCtx).hasFocus;
          final isBright = selected || focused;
          return AnimatedContainer(
            duration: const Duration(milliseconds: 110),
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
            decoration: BoxDecoration(
              color: selected ? Colors.white : (focused ? Colors.white.withValues(alpha: 0.22) : const Color(0xAA161B28)),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: focused ? Colors.white : (selected ? Colors.white : Colors.white12),
                width: focused ? 2.0 : 1,
              ),
              boxShadow: focused ? [BoxShadow(color: accent.withValues(alpha: 0.45), blurRadius: 8)] : null,
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(icon, size: 14, color: selected ? const Color(0xFF0B0E17) : (isBright ? Colors.white : kTextSoft)),
              const SizedBox(width: 6),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 116),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Text(
                    value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      height: 1.15,
                      fontWeight: FontWeight.w800,
                      color: selected ? const Color(0xFF0B0E17) : Colors.white,
                    ),
                  ),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 9.5,
                      height: 1.15,
                      fontWeight: FontWeight.w600,
                      color: selected ? const Color(0xFF334155) : kTextMuted,
                    ),
                  ),
                ]),
              ),
            ]),
          );
        }),
      );
    });
  }

  Widget _cinemaHeroHeader(
    MediaItem hero,
    Color accent,
    List<String> visibleCats,
    String catPrefix, {
    bool inScrollList = false,
  }) {
    final d = _detailCache[hero.key];
    final rating = (d?.rating.isNotEmpty == true) ? d!.rating : hero.rating;
    final genres = (d?.genres.isNotEmpty == true) ? d!.genres : hero.cat;
    final yearMatch = RegExp(r'\b(19\d{2}|20\d{2})\b').firstMatch(hero.name);
    final yearStr = (d?.releaseDate.isNotEmpty == true)
        ? d!.releaseDate.split('-').first
        : (yearMatch?.group(1) ?? '');
    final duration = d?.duration ?? '';
    final overview = d?.overview ?? '';
    final isSeries = hero.kind == 'series';

    return Padding(
      padding: EdgeInsets.fromLTRB(inScrollList ? 0 : 20, inScrollList ? 8 : 14, inScrollList ? 0 : 20, 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(color: const Color(0xFFFACC15), borderRadius: BorderRadius.circular(5)),
          child: Text(
            AppL10n.tr(isSeries ? 'series_badge' : 'movie_badge'),
            style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: Colors.black, letterSpacing: 0.6),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          hero.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w900, color: Colors.white, letterSpacing: -0.6, height: 1.1),
        ),
        const SizedBox(height: 6),
        Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          if (yearStr.isNotEmpty) Text(yearStr, style: const TextStyle(fontSize: 12.5, color: kTextSoft, fontWeight: FontWeight.w600)),
          if (yearStr.isNotEmpty && genres.isNotEmpty) const Text('|', style: TextStyle(color: Colors.white24)),
          if (genres.isNotEmpty) Text(genres, style: const TextStyle(fontSize: 12.5, color: kTextSoft, fontWeight: FontWeight.w600)),
          if (duration.isNotEmpty) ...[
            const Text('|', style: TextStyle(color: Colors.white24)),
            Text(duration, style: const TextStyle(fontSize: 12.5, color: kTextSoft, fontWeight: FontWeight.w600)),
          ],
          if (rating.isNotEmpty && rating != '0') ...[
            const Text('|', style: TextStyle(color: Colors.white24)),
            Icon(Icons.star_rounded, size: 15, color: accent),
            Text(rating, style: TextStyle(fontSize: 12.5, color: accent, fontWeight: FontWeight.w800)),
          ],
        ]),
        if (overview.isNotEmpty) ...[
          const SizedBox(height: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: Text(
              overview,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12.5, color: Color(0xFFD1D5DB), height: 1.38),
            ),
          ),
        ],
        const SizedBox(height: 12),
        Wrap(spacing: 10, runSpacing: 8, children: [
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xCC1E2436),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: () => _open(hero),
            icon: const Icon(Icons.info_outline_rounded, size: 17),
            label: Text(AppL10n.tr('details'), style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: hero.watch ? accent : const Color(0xCC1E2436),
              foregroundColor: hero.watch ? Colors.black : Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: () => _toggleQuickWatch(hero),
            icon: Icon(hero.watch ? Icons.check_rounded : Icons.add_rounded, size: 18),
            label: Text(AppL10n.tr(hero.watch ? 'in_watchlist' : 'watchlist'), style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
        ]),
        const SizedBox(height: 10),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: [
            _filterTile(
              icon: Icons.apps_rounded,
              value: _totalCount > 0 ? '$_totalCount' : AppL10n.tr('all'),
              label: AppL10n.tr(widget.kind == 'series' ? 'all_series' : 'all_movies'),
              selected: cat.isEmpty && sort == 'default' && query.isEmpty && !_hasAdvFilter && _rowMode,
              onTap: () {
                cat = '';
                sort = 'default';
                query = '';
                _filterYear = '';
                _filterTag = '';
                _filterMinRating = 0;
                _rowMode = true;
                _filterChanged();
              },
            ),
            const SizedBox(width: 6),
            _filterTile(
              icon: Icons.tune_rounded,
              value: AppL10n.tr(_hasAdvFilter ? 'filter_active' : 'filter_btn'),
              label: _hasAdvFilter
                  ? [if (_filterYear.isNotEmpty) _filterYear, if (_filterMinRating > 0) '★${_filterMinRating.toInt()}+', if (_filterTag.isNotEmpty) _filterTag].join(' · ')
                  : AppL10n.tr('filter_sub'),
              selected: _hasAdvFilter,
              onTap: _showAdvancedFilterDialog,
            ),
            const SizedBox(width: 6),
            _filterTile(
              icon: Icons.grid_view_rounded,
              value: '${visibleCats.length}',
              label: cat.isEmpty ? AppL10n.tr('categories') : cat,
              selected: cat.isNotEmpty,
              onTap: () async {
                final picked = await _showCategoryPickerDialog(
                  context,
                  title: AppL10n.tr(widget.kind == 'series' ? 'series_cats' : 'movie_cats'),
                  cats: visibleCats,
                  selected: cat,
                  onManageHidden: cats.isEmpty ? null : () => _showCategoryManagerDialog(context, s, catPrefix, cats),
                );
                if (picked != null && mounted) {
                  cat = picked;
                  _filterChanged();
                }
              },
            ),
            const SizedBox(width: 6),
            _filterTile(
              icon: Icons.star_rounded,
              value: AppL10n.tr('sort_rating'),
              label: AppL10n.tr('sort_top'),
              selected: sort == 'rating',
              onTap: () {
                sort = sort == 'rating' ? 'default' : 'rating';
                _filterChanged();
              },
            ),
            const SizedBox(width: 6),
            _filterTile(
              icon: Icons.sort_by_alpha_rounded,
              value: AppL10n.tr('sort_az'),
              label: AppL10n.tr('sort_lbl'),
              selected: sort == 'az',
              onTap: () {
                sort = sort == 'az' ? 'default' : 'az';
                _filterChanged();
              },
            ),
            const SizedBox(width: 6),
            _filterTile(
              icon: _rowMode ? Icons.view_carousel_rounded : Icons.apps_outlined,
              value: AppL10n.tr(_rowMode ? 'view_cinema' : 'view_grid'),
              label: AppL10n.tr('view_lbl'),
              selected: !_rowMode,
              onTap: () {
                _rowMode = !_rowMode;
                _filterChanged();
              },
            ),
            const SizedBox(width: 6),
            _filterTile(
              icon: Icons.search_rounded,
              value: query.isEmpty ? AppL10n.tr('search') : query,
              label: AppL10n.tr(widget.kind == 'series' ? 'search_series' : 'search_movie'),
              selected: query.isNotEmpty,
              onTap: _showSearchDialog,
            ),
          ]),
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (s.sources.isEmpty) return const Center(child: Text('Ayarlar sekmesinden bir playlist ekleyin.'));
    final catPrefix = widget.kind ?? 'vod';
    final visibleCats = [for (final c in cats) if (!s.hiddenCats.contains('$catPrefix|$c')) c];
    final accent = Theme.of(context).colorScheme.primary;
    final hero = _focusedItem ?? (_recentItems.isNotEmpty ? _recentItems.first : (items.isNotEmpty ? items.first : null));
    final heroDetail = hero != null ? _detailCache[hero.key] : null;
    final heroBg = (heroDetail?.backdropUrl.isNotEmpty == true)
        ? heroDetail!.backdropUrl
        : (hero?.poster ?? '');

    return Stack(fit: StackFit.expand, children: [
      if (heroBg.isNotEmpty && !widget.watchOnly)
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: 300,
          child: Stack(fit: StackFit.expand, children: [
            Image.network(
              heroBg,
              fit: BoxFit.cover,
              alignment: Alignment.topCenter,
              cacheWidth: Platform.isWindows ? 640 : 960,
              color: Colors.white.withValues(alpha: 0.48),
              colorBlendMode: BlendMode.modulate,
              filterQuality: FilterQuality.low,
              errorBuilder: (_, __, ___) => const SizedBox.shrink(),
            ),
            Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                  colors: [
                    Theme.of(context).scaffoldBackgroundColor.withValues(alpha: 0.94),
                    Theme.of(context).scaffoldBackgroundColor.withValues(alpha: 0.55),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
            Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.transparent,
                    Theme.of(context).scaffoldBackgroundColor.withValues(alpha: 0.55),
                    Theme.of(context).scaffoldBackgroundColor,
                  ],
                  stops: const [0.0, 0.65, 1.0],
                ),
              ),
            ),
          ]),
        ),
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (s.vodStatus.isNotEmpty)
          Padding(padding: const EdgeInsets.only(top: 6, left: 22), child: Text(s.vodStatus, style: Theme.of(context).textTheme.bodySmall)),
        if (!widget.watchOnly && !_showRows && hero != null)
          _cinemaHeroHeader(hero, accent, visibleCats, catPrefix),
        Expanded(
          child: _showRows
              ? _buildNetflixRows(accent, hero: hero, visibleCats: visibleCats, catPrefix: catPrefix)
              : (items.isEmpty && !busy
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(AppL10n.tr(widget.watchOnly ? 'empty_watchlist' : 'empty_vod')),
                      ),
                    )
                  : LayoutBuilder(builder: (_, c) {
                      final cols = c.maxWidth >= 900 ? s.gridColumns.clamp(5, 8) : (c.maxWidth >= 560 ? 4 : 3);
                      return GridView.builder(
                        controller: scroll,
                        padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: cols,
                          childAspectRatio: 0.64,
                          crossAxisSpacing: 12,
                          mainAxisSpacing: 12,
                        ),
                        itemCount: items.length,
                        itemBuilder: (_, i) => _tile(items[i]),
                      );
                    })),
        ),
      ]),
    ]);
  }

  Widget _buildNetflixRows(
    Color accent, {
    MediaItem? hero,
    List<String> visibleCats = const [],
    String catPrefix = 'vod',
  }) {
    if (_rowsLoading && _recentItems.isEmpty && _catRows.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_recentItems.isEmpty && _catRows.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(AppL10n.tr('empty_vod')),
        ),
      );
    }
    final sections = <Widget>[
      if (!widget.watchOnly && hero != null)
        _cinemaHeroHeader(hero, accent, visibleCats, catPrefix, inScrollList: true),
      if (_recentItems.isNotEmpty)
        _posterRowSection(
          title: AppL10n.tr('recently_added'),
          list: _recentItems,
          accent: accent,
          onSeeAll: () {
            _rowMode = false;
            _filterChanged();
          },
        ),
      for (final row in _catRows)
        _posterRowSection(
          title: row.title,
          list: row.items,
          accent: accent,
          onSeeAll: () {
            cat = row.title;
            _filterChanged();
          },
        ),
    ];
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      addAutomaticKeepAlives: false,
      cacheExtent: Platform.isWindows ? 220 : null,
      itemCount: sections.length,
      itemBuilder: (_, i) => sections[i],
    );
  }

  Widget _posterRowSection({
    required String title,
    required List<MediaItem> list,
    required Color accent,
    required VoidCallback onSeeAll,
  }) {
    final (cardW, rowH) = switch (s.cardSize) {
      'small' => (108.0, 196.0),
      'large' => (144.0, 252.0),
      _ => (124.0, 222.0),
    };
    return FocusTraversalGroup(
      policy: ReadingOrderTraversalPolicy(),
      child: Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
              child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800)),
            ),
            TextButton.icon(
              onPressed: onSeeAll,
              icon: const Icon(Icons.chevron_right_rounded, size: 18),
              iconAlignment: IconAlignment.end,
              label: Text(AppL10n.tr('show_all'), style: TextStyle(fontSize: 12.5, color: accent, fontWeight: FontWeight.w600)),
            ),
          ]),
          const SizedBox(height: 6),
          SizedBox(
            height: rowH,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              addAutomaticKeepAlives: false,
              cacheExtent: Platform.isWindows ? 180 : null,
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
              itemCount: list.length,
              separatorBuilder: (_, __) => const SizedBox(width: 14),
              itemBuilder: (_, i) => SizedBox(width: cardW, child: _tile(list[i])),
            ),
          ),
        ]),
      ),
    );
  }
}

// ===================== Film Detay & Fragman Ekranı =====================
class MovieDetailScreen extends StatefulWidget {
  final AppState state;
  final MediaItem item;
  const MovieDetailScreen(this.state, this.item, {super.key});
  @override
  State<MovieDetailScreen> createState() => _MovieDetailScreenState();
}

class _MovieDetailScreenState extends State<MovieDetailScreen> {
  VodDetail? _detail;
  HistoryEntry? _hist;
  bool _loading = true;
  bool _trailerBusy = false;
  bool _trailerOpen = false;
  VideoPlayerController? _trailerExo;
  Player? _trailerMpv;
  VideoController? _trailerMpvCtrl;

  AppState get s => widget.state;
  MediaItem get it => widget.item;

  @override
  void initState() {
    super.initState();
    _loadDetail();
    _loadProgress();
  }

  Future<void> _loadProgress() async {
    final h = await Db.progress(s.profile.id, it.key);
    if (mounted) setState(() => _hist = h);
  }

  @override
  void dispose() {
    _stopTrailer(updateUi: false);
    super.dispose();
  }

  Future<void> _stopTrailer({bool updateUi = true}) async {
    final exo = _trailerExo;
    _trailerExo = null;
    if (exo != null) {
      try {
        await exo.pause();
        await exo.dispose();
      } catch (_) {}
    }
    final mpv = _trailerMpv;
    _trailerMpv = null;
    _trailerMpvCtrl = null;
    if (mpv != null) {
      try {
        await mpv.dispose();
      } catch (_) {}
    }
    if (updateUi && mounted) {
      setState(() {
        _trailerOpen = false;
        _trailerBusy = false;
      });
    }
  }

  Future<void> _loadDetail() async {
    final src = s.sources.where((x) => x.id == it.sourceId).firstOrNull ?? s.active;
    if (src == null) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    final d = await fetchVodDetail(src, it, tmdbApiKey: s.tmdbApiKey);
    if (mounted) {
      setState(() {
        _detail = d;
        _loading = false;
      });
    }
  }

  Future<void> _play({int? startOverrideSec}) async {
    _stopTrailer();
    final src = s.sources.where((x) => x.id == it.sourceId).firstOrNull ?? s.active;
    if (src == null) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PlayerScreen(
          s,
          PlayItem(
            title: it.name,
            url: movieUrl(src, it),
            key: it.key,
            kind: 'movie',
            poster: it.poster,
            userAgent: src.effectiveUa,
            startOverrideSec: startOverrideSec,
          ),
        ),
      ),
    );
    _loadProgress();
  }

  String _extractYoutubeId(String raw) {
    final u = raw.trim();
    if (u.isEmpty) return '';
    final m1 = RegExp(r'(?:v=|youtu\.be/|embed/|shorts/)([A-Za-z0-9_-]{11})').firstMatch(u);
    if (m1 != null) return m1.group(1)!;
    if (RegExp(r'^[A-Za-z0-9_-]{11}$').hasMatch(u)) return u;
    return '';
  }

  Future<String?> _resolveTrailerStreamUrl() async {
    final direct = _detail?.trailerUrl.trim() ?? '';
    if (direct.isNotEmpty && RegExp(r'\.(mp4|m3u8|webm)(\?.*)?$', caseSensitive: false).hasMatch(direct)) {
      return direct;
    }
    var ytId = _extractYoutubeId(direct);
    const pipedHosts = [
      'https://pipedapi.kavin.rocks',
      'https://api.piped.private.coffee',
      'https://pipedapi.adminforge.de',
    ];
    if (ytId.isEmpty) {
      final cleanName = it.name.replaceAll(RegExp(r'\[.*?\]|\(.*?\)'), '').trim();
      final q = Uri.encodeQueryComponent('$cleanName official trailer');
      for (final host in pipedHosts) {
        try {
          final r = await http.get(Uri.parse('$host/search?q=$q&filter=videos')).timeout(const Duration(seconds: 4));
          if (r.statusCode == 200) {
            final j = jsonDecode(r.body);
            final list = j is Map ? (j['items'] as List? ?? const []) : const [];
            for (final item in list) {
              if (item is Map) {
                final id = _extractYoutubeId('${item['url'] ?? ''}');
                if (id.isNotEmpty) {
                  ytId = id;
                  break;
                }
              }
            }
          }
          if (ytId.isNotEmpty) break;
        } catch (_) {}
      }
    }
    if (ytId.isEmpty) return null;
    for (final host in pipedHosts) {
      try {
        final r = await http.get(Uri.parse('$host/streams/$ytId')).timeout(const Duration(seconds: 5));
        if (r.statusCode != 200) continue;
        final j = jsonDecode(r.body);
        if (j is! Map) continue;
        final hls = '${j['hls'] ?? ''}'.trim();
        if (hls.startsWith('http')) return hls;
        final vs = j['videoStreams'] as List? ?? const [];
        for (final v in vs) {
          if (v is Map && v['videoOnly'] == false && '${v['url'] ?? ''}'.startsWith('http')) {
            return '${v['url']}';
          }
        }
      } catch (_) {}
    }
    return null;
  }

  Future<void> _openYoutubeExternal() async {
    final direct = _detail?.trailerUrl.trim() ?? '';
    final cleanName = it.name.replaceAll(RegExp(r'\[.*?\]'), '').trim();
    final url = direct.isNotEmpty
        ? direct
        : 'https://www.youtube.com/results?search_query=${Uri.encodeComponent('$cleanName fragman')}';
    final uri = Uri.parse(url);
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppL10n.tr('trailer_err'))),
      );
    }
  }

  Future<void> _watchTrailer() async {
    if (_trailerOpen) {
      await _stopTrailer();
      return;
    }
    setState(() => _trailerBusy = true);
    final streamUrl = await _resolveTrailerStreamUrl();
    if (!mounted) return;
    if (streamUrl == null) {
      setState(() => _trailerBusy = false);
      await _openYoutubeExternal();
      return;
    }
    try {
      if (Platform.isAndroid || Platform.isIOS) {
        final c = VideoPlayerController.networkUrl(Uri.parse(streamUrl));
        await c.initialize().timeout(const Duration(seconds: 10));
        if (!mounted) {
          await c.dispose();
          return;
        }
        await c.play();
        setState(() {
          _trailerExo = c;
          _trailerOpen = true;
          _trailerBusy = false;
        });
      } else {
        final p = Player();
        final vc = VideoController(p);
        await p.open(Media(streamUrl), play: true);
        if (!mounted) {
          await p.dispose();
          return;
        }
        setState(() {
          _trailerMpv = p;
          _trailerMpvCtrl = vc;
          _trailerOpen = true;
          _trailerBusy = false;
        });
      }
    } catch (_) {
      await _stopTrailer();
      if (mounted) await _openYoutubeExternal();
    }
  }

  void _download() {
    final src = s.sources.where((x) => x.id == it.sourceId).firstOrNull ?? s.active;
    if (src == null) return;
    s.media.startDownload(
      PlayItem(
        title: it.name,
        url: movieUrl(src, it),
        key: it.key,
        kind: 'movie',
        poster: it.poster,
        userAgent: src.effectiveUa,
      ),
    );
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(AppL10n.tr('dl_started', {'name': it.name}))));
  }

  @override
  Widget build(BuildContext context) {
    final d = _detail;
    final bgUrl = (d?.backdropUrl.isNotEmpty == true) ? d!.backdropUrl : it.poster;
    final rating = (d?.rating.isNotEmpty == true) ? d!.rating : it.rating;
    final genres = (d?.genres.isNotEmpty == true) ? d!.genres : it.cat;
    final hasDirectTrailer = d?.trailerUrl.isNotEmpty == true;
    final wide = MediaQuery.of(context).size.width >= 720;

    final posterBox = ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: SizedBox(
        width: wide ? 220 : 170,
        child: AspectRatio(
          aspectRatio: 2 / 3,
          child: it.poster.isEmpty
              ? Container(color: kSurface2, child: const Icon(Icons.movie_outlined, size: 56, color: kTextMuted))
              : Image.network(
                  it.poster,
                  fit: BoxFit.cover,
                  cacheWidth: 420,
                  filterQuality: FilterQuality.low,
                  errorBuilder: (_, __, ___) => Container(color: kSurface2, child: const Icon(Icons.movie_outlined, size: 56, color: kTextMuted)),
                ),
        ),
      ),
    );

    final infoCol = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(it.name, style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          RatingBadge(rating),
          if (genres.isNotEmpty) TagPill(genres, color: kCyan.withValues(alpha: 0.16), textColor: kCyan),
          if (d?.releaseDate.isNotEmpty == true) TagPill(d!.releaseDate),
          if (d?.duration.isNotEmpty == true) TagPill(d!.duration, color: kGold.withValues(alpha: 0.16), textColor: kGold),
          if (d != null)
            for (final tb in d.techBadges)
              TagPill(tb, color: kSurface2, textColor: kText),
        ]),
        const SizedBox(height: 20),
        Wrap(spacing: 12, runSpacing: 10, children: [
          Builder(builder: (_) {
            final h = _hist;
            final canResume = h != null && h.pos > 10 && (h.dur == 0 || h.pos < h.dur * 0.95);
            return FilledButton.icon(
              autofocus: true,
              onPressed: () => _play(startOverrideSec: canResume ? h.pos : null),
              icon: const Icon(Icons.play_arrow_rounded),
              label: Text(
                canResume ? AppL10n.tr('resume_ep', {'ep': formatDuration(h.pos)}) : AppL10n.tr('watch_now'),
              ),
              style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14)),
            );
          }),
          if (_hist != null && _hist!.pos > 10 && (_hist!.dur == 0 || _hist!.pos < _hist!.dur * 0.95))
            OutlinedButton.icon(
              onPressed: () => _play(startOverrideSec: 0),
              icon: const Icon(Icons.replay_rounded, color: kCyan),
              label: Text(AppL10n.tr('start_over')),
              style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14)),
            ),
          OutlinedButton.icon(
            onPressed: _trailerBusy ? null : _watchTrailer,
            icon: _trailerBusy
                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                : Icon(_trailerOpen ? Icons.stop_circle_outlined : Icons.ondemand_video_rounded,
                    color: _trailerOpen ? kLive : (hasDirectTrailer ? kGold : kCyan)),
            label: Text(_trailerOpen
                ? AppL10n.tr('trailer_close')
                : (_trailerBusy ? AppL10n.tr('trailer_loading') : AppL10n.tr('trailer_inapp'))),
            style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14)),
          ),
          OutlinedButton.icon(
            onPressed: () {
              setState(() => it.watch = !it.watch);
              s.toggleWatch(it.key);
            },
            icon: Icon(it.watch ? Icons.favorite_rounded : Icons.favorite_border_rounded, color: it.watch ? kLive : kCyan),
            label: Text(AppL10n.tr(it.watch ? 'in_watchlist' : 'add_watchlist')),
            style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14)),
          ),
          OutlinedButton.icon(
            onPressed: () async {
              await s.toggleWatched(it.key);
              if (mounted) setState(() {});
            },
            icon: Icon(
              s.watchedKeys.contains(it.key) ? Icons.check_circle_rounded : Icons.check_circle_outline_rounded,
              color: s.watchedKeys.contains(it.key) ? kOk : kTextSoft,
            ),
            label: Text(AppL10n.tr(s.watchedKeys.contains(it.key) ? 'watched_done' : 'mark_watched')),
            style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14)),
          ),
          OutlinedButton.icon(
            onPressed: () async {
              final src = s.sources.where((x) => x.id == it.sourceId).firstOrNull ?? s.active;
              if (src == null) return;
              await launchUrl(Uri.parse(movieUrl(src, it)), mode: LaunchMode.externalApplication);
            },
            icon: const Icon(Icons.open_in_new_rounded, color: kCyan),
            label: Text(AppL10n.tr('ext_player')),
            style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14)),
          ),
          OutlinedButton.icon(
            onPressed: _download,
            icon: const Icon(Icons.download_rounded, color: kGold),
            label: Text(AppL10n.tr('download')),
            style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14)),
          ),
        ]),
        const SizedBox(height: 18),
        if (_trailerOpen && (_trailerExo != null || _trailerMpvCtrl != null)) ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Container(
              decoration: BoxDecoration(color: Colors.black, border: Border.all(color: kCyan.withValues(alpha: 0.5))),
              child: Column(children: [
                AspectRatio(
                  aspectRatio: 16 / 9,
                  child: _trailerExo != null
                      ? VideoPlayer(_trailerExo!)
                      : Video(controller: _trailerMpvCtrl!, controls: AdaptiveVideoControls),
                ),
                Container(
                  color: const Color(0xFF101522),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  child: Row(children: [
                    const Icon(Icons.ondemand_video_rounded, size: 16, color: kGold),
                    const SizedBox(width: 8),
                    Expanded(child: Text(AppL10n.tr('embedded_trailer'), style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600))),
                    TextButton.icon(
                      onPressed: _openYoutubeExternal,
                      icon: const Icon(Icons.open_in_new_rounded, size: 15),
                      label: const Text('YouTube'),
                    ),
                    TextButton.icon(
                      onPressed: _stopTrailer,
                      icon: const Icon(Icons.close_rounded, size: 16, color: kLive),
                      label: Text(AppL10n.tr('close'), style: const TextStyle(color: kLive)),
                    ),
                  ]),
                ),
              ]),
            ),
          ),
          const SizedBox(height: 18),
        ],
        if (_loading)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(children: [
              const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: kCyan)),
              const SizedBox(width: 10),
              Text(AppL10n.tr('checking_movie_info'), style: const TextStyle(color: kTextMuted, fontSize: 13)),
            ]),
          )
        else ...[
          if (d?.overview.isNotEmpty == true) ...[
            Text(AppL10n.tr('plot_summary'), style: const TextStyle(color: kCyan, fontSize: 11.5, fontWeight: FontWeight.w700, letterSpacing: 1)),
            const SizedBox(height: 6),
            Text(d!.overview, style: const TextStyle(color: kTextSoft, fontSize: 14, height: 1.55)),
          ] else
            Text(
              AppL10n.tr('epg_no_desc'),
              style: const TextStyle(color: kTextMuted, fontSize: 13, height: 1.45),
            ),
          if (d?.director.isNotEmpty == true) ...[
            const SizedBox(height: 16),
            Text(AppL10n.tr('director_lbl', {'name': d!.director}), style: const TextStyle(color: kText, fontSize: 13.5, fontWeight: FontWeight.w600)),
          ],
          if (d?.cast.isNotEmpty == true) ...[
            const SizedBox(height: 8),
            Text(d!.cast, style: const TextStyle(color: kTextSoft, fontSize: 13, height: 1.45)),
          ],
        ],
      ],
    );

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Text(it.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
      body: Stack(fit: StackFit.expand, children: [
        if (bgUrl.isNotEmpty)
          Opacity(
            opacity: 0.25,
            child: Image.network(
              bgUrl,
              fit: BoxFit.cover,
              cacheWidth: 800,
              filterQuality: FilterQuality.low,
              errorBuilder: (_, __, ___) => const SizedBox.shrink(),
            ),
          ),
        Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xAA05060B), Color(0xEE070910), kBg],
            ),
          ),
        ),
        SafeArea(
          child: SingleChildScrollView(
            padding: EdgeInsets.symmetric(horizontal: wide ? 36 : 20, vertical: 20),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1060),
                child: wide
                    ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        posterBox,
                        const SizedBox(width: 28),
                        Expanded(child: infoCol),
                      ])
                    : Column(crossAxisAlignment: CrossAxisAlignment.center, children: [
                        posterBox,
                        const SizedBox(height: 20),
                        infoCol,
                      ]),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

class SeriesScreen extends StatefulWidget {
  final AppState state;
  final MediaItem series;
  const SeriesScreen(this.state, this.series, {super.key});
  @override
  State<SeriesScreen> createState() => _SeriesScreenState();
}

class _SeriesScreenState extends State<SeriesScreen> {
  late final Future<Map<int, List<Episode>>> future;
  late Future<Map<String, HistoryEntry>> _progFuture;
  int? _selectedSeason;
  bool _seasonAutoPicked = false;

  @override
  void initState() {
    super.initState();
    final src = widget.state.sources.where((x) => x.id == widget.series.sourceId).firstOrNull ?? widget.state.active;
    future = src == null ? Future.value(<int, List<Episode>>{}) : fetchEpisodes(src, widget.series);
    _progFuture = Db.seriesProgress(widget.state.profile.id, widget.series.key);
  }

  void _reloadProgress() {
    if (!mounted) return;
    setState(() {
      _progFuture = Db.seriesProgress(widget.state.profile.id, widget.series.key);
    });
  }

  ({int season, int epIdx, String btnLabel, String subLabel, bool isNext})? _resolveResumeTarget(
    Map<int, List<Episode>> data,
    Map<String, HistoryEntry> prog,
  ) {
    if (prog.isEmpty || data.isEmpty) return null;
    final it = widget.series;
    final seasons = data.keys.toList()..sort();
    for (final entry in prog.values) {
      for (var sIdx = 0; sIdx < seasons.length; sIdx++) {
        final sn = seasons[sIdx];
        final list = data[sn] ?? const [];
        for (var eIdx = 0; eIdx < list.length; eIdx++) {
          final e = list[eIdx];
          if ('${it.key}|$sn|${e.number}' != entry.key) continue;
          final finished = widget.state.watchedKeys.contains(entry.key) ||
              (entry.dur > 0 && entry.pos >= entry.dur * 0.90);
          final code = 'S${sn.toString().padLeft(2, '0')}E${e.number.toString().padLeft(2, '0')}';
          if (!finished && entry.pos > 5) {
            final durStr = entry.dur > 0 ? ' / ${formatDuration(entry.dur)}' : '';
            return (
              season: sn,
              epIdx: eIdx,
              btnLabel: AppL10n.tr('resume_ep', {'ep': code}),
              subLabel: '$code · ${formatDuration(entry.pos)}$durStr · ${e.title}',
              isNext: false,
            );
          }
          if (finished) {
            int? nSn;
            int? nIdx;
            if (eIdx + 1 < list.length) {
              nSn = sn;
              nIdx = eIdx + 1;
            } else {
              for (var ns = sIdx + 1; ns < seasons.length; ns++) {
                final nl = data[seasons[ns]] ?? const [];
                if (nl.isNotEmpty) {
                  nSn = seasons[ns];
                  nIdx = 0;
                  break;
                }
              }
            }
            if (nSn != null && nIdx != null) {
              final nextEp = data[nSn]![nIdx];
              final nCode = 'S${nSn.toString().padLeft(2, '0')}E${nextEp.number.toString().padLeft(2, '0')}';
              return (
                season: nSn,
                epIdx: nIdx,
                btnLabel: '${AppL10n.tr('next_episode')}: $nCode',
                subLabel: '$nCode · ${nextEp.title}',
                isNext: true,
              );
            }
            return (
              season: sn,
              epIdx: eIdx,
              btnLabel: AppL10n.tr('resume_ep', {'ep': code}),
              subLabel: '$code · ${AppL10n.tr('watched_done')} · ${e.title}',
              isNext: false,
            );
          }
        }
      }
    }
    return null;
  }

  Future<void> _playEpisode(BuildContext context, Map<int, List<Episode>> data, int season, int epIdx) async {
    final it = widget.series;
    final ua = widget.state.active?.effectiveUa ?? kUa;
    final allSeasons = data.keys.toList()..sort();
    final flat = <PlayItem>[];
    var targetIdx = 0;
    for (final sn in allSeasons) {
      final list = data[sn] ?? const [];
      for (var i = 0; i < list.length; i++) {
        final e = list[i];
        if (sn == season && i == epIdx) targetIdx = flat.length;
        flat.add(PlayItem(
          title: '${it.name}  S${sn.toString().padLeft(2, '0')}E${e.number.toString().padLeft(2, '0')}',
          url: e.url,
          key: '${it.key}|$sn|${e.number}',
          kind: 'series',
          poster: e.thumb.isNotEmpty ? e.thumb : it.poster,
          subtitle: e.title,
          userAgent: ua,
        ));
      }
    }
    if (flat.isEmpty) return;
    final cur = flat[targetIdx];
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PlayerScreen(
          widget.state,
          PlayItem(
            title: cur.title,
            url: cur.url,
            key: cur.key,
            kind: cur.kind,
            poster: cur.poster,
            subtitle: cur.subtitle,
            userAgent: cur.userAgent,
            playlist: flat,
            playlistIndex: targetIdx,
          ),
        ),
      ),
    );
    _reloadProgress();
  }

  @override
  Widget build(BuildContext context) {
    final it = widget.series;
    final ua = widget.state.active?.effectiveUa ?? kUa;
    final accent = Theme.of(context).colorScheme.primary;
    final wide = MediaQuery.of(context).size.width >= 720;
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: Text(it.name, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            tooltip: AppL10n.tr(it.watch ? 'remove_watchlist' : 'add_watchlist'),
            icon: Icon(it.watch ? Icons.favorite_rounded : Icons.favorite_border_rounded, color: it.watch ? kLive : Colors.white),
            onPressed: () {
              setState(() => it.watch = !it.watch);
              widget.state.toggleWatch(it.key);
            },
          ),
        ],
      ),
      body: Stack(fit: StackFit.expand, children: [
        if (it.poster.isNotEmpty)
          Opacity(
            opacity: 0.22,
            child: Image.network(
              it.poster,
              fit: BoxFit.cover,
              cacheWidth: widget.state.lowRamMode ? 540 : 900,
              filterQuality: FilterQuality.low,
              errorBuilder: (_, __, ___) => const SizedBox.shrink(),
            ),
          ),
        Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Theme.of(context).scaffoldBackgroundColor.withValues(alpha: 0.7),
                Theme.of(context).scaffoldBackgroundColor.withValues(alpha: 0.96),
              ],
            ),
          ),
        ),
        SafeArea(
          child: FutureBuilder<(Map<int, List<Episode>>, Map<String, HistoryEntry>)>(
            future: Future.wait([future, _progFuture]).then((r) => (r[0] as Map<int, List<Episode>>, r[1] as Map<String, HistoryEntry>)),
            builder: (context, snap) {
              if (snap.connectionState != ConnectionState.done) return Center(child: CircularProgressIndicator(color: accent));
              final data = snap.data?.$1 ?? {};
              final prog = snap.data?.$2 ?? const <String, HistoryEntry>{};
              if (snap.hasError || data.isEmpty) return Center(child: Text(AppL10n.tr('episodes_load_err')));
              final seasons = data.keys.toList()..sort();
              final resumeTarget = _resolveResumeTarget(data, prog);
              if (!_seasonAutoPicked && _selectedSeason == null && resumeTarget != null && data.containsKey(resumeTarget.season)) {
                _seasonAutoPicked = true;
                _selectedSeason = resumeTarget.season;
              } else {
                _seasonAutoPicked = true;
              }
              final activeSeason = (_selectedSeason != null && data.containsKey(_selectedSeason)) ? _selectedSeason! : seasons.first;
              final eps = data[activeSeason] ?? const <Episode>[];

              Widget seasonList = ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 12, 12, 24),
                itemCount: seasons.length,
                separatorBuilder: (_, __) => const SizedBox(height: 8),
                itemBuilder: (_, i) {
                  final sn = seasons[i];
                  final sel = sn == activeSeason;
                  final count = (data[sn] ?? const []).length;
                  return StatefulBuilder(builder: (ctx, setLocal) {
                    return InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onFocusChange: (_) => setLocal(() {}),
                      onTap: () => setState(() => _selectedSeason = sn),
                      child: Builder(builder: (innerCtx) {
                        final focused = Focus.of(innerCtx).hasFocus;
                        return Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          decoration: BoxDecoration(
                            color: sel ? Colors.white : Colors.white.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: focused ? accent : Colors.white.withValues(alpha: 0.12),
                              width: focused ? 2.4 : 1,
                            ),
                          ),
                          child: Row(children: [
                            Expanded(
                              child: Text(
                                AppL10n.tr('season_lbl', {'n': '$sn'}),
                                style: TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w800,
                                  color: sel ? const Color(0xFF0A0F1D) : Colors.white,
                                ),
                              ),
                            ),
                            Text(
                              AppL10n.tr('episodes_count', {'n': '$count'}),
                              style: TextStyle(fontSize: 11.5, color: sel ? const Color(0xFF334155) : kTextMuted),
                            ),
                          ]),
                        );
                      }),
                    );
                  });
                },
              );

              Widget episodeList = ListView.separated(
                padding: const EdgeInsets.fromLTRB(12, 12, 20, 24),
                addAutomaticKeepAlives: false,
                itemCount: eps.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (_, i) {
                  final e = eps[i];
                  final epKey = '${it.key}|$activeSeason|${e.number}';
                  final hist = prog[epKey];
                  final watched = widget.state.watchedKeys.contains(epKey) ||
                      (hist != null && hist.dur > 0 && hist.pos >= hist.dur * 0.90);
                  final progRatio = (hist != null && hist.dur > 0 && hist.pos > 5)
                      ? (hist.pos / hist.dur).clamp(0.0, 1.0)
                      : 0.0;
                  final img = e.thumb.isNotEmpty ? e.thumb : it.poster;
                  return RepaintBoundary(
                    child: Row(
                      children: [
                        Expanded(
                          child: StatefulBuilder(builder: (ctx, setLocal) {
                            return InkWell(
                              borderRadius: BorderRadius.circular(16),
                              onFocusChange: (_) => setLocal(() {}),
                              onTap: () => _playEpisode(context, data, activeSeason, i),
                              child: Builder(builder: (innerCtx) {
                                final focused = Focus.of(innerCtx).hasPrimaryFocus;
                                return AnimatedScale(
                                  duration: const Duration(milliseconds: 110),
                                  scale: focused ? 1.02 : 1.0,
                                  child: Container(
                                    padding: const EdgeInsets.all(10),
                                    decoration: BoxDecoration(
                                      color: focused ? Colors.white.withValues(alpha: 0.14) : Colors.white.withValues(alpha: 0.06),
                                      borderRadius: BorderRadius.circular(16),
                                      border: Border.all(
                                        color: focused ? Colors.white : Colors.white.withValues(alpha: 0.12),
                                        width: focused ? 2.4 : 1,
                                      ),
                                    ),
                                    child: Row(children: [
                                      ClipRRect(
                                        borderRadius: BorderRadius.circular(10),
                                        child: SizedBox(
                                          width: wide ? 156 : 112,
                                          height: wide ? 88 : 66,
                                          child: Stack(fit: StackFit.expand, children: [
                                            img.isEmpty
                                                ? Container(color: kSurface2, child: const Icon(Icons.tv_rounded, color: kTextMuted))
                                                : Image.network(
                                                    img,
                                                    fit: BoxFit.cover,
                                                    cacheWidth: widget.state.lowRamMode ? 220 : 320,
                                                    filterQuality: FilterQuality.low,
                                                    errorBuilder: (_, __, ___) => Container(color: kSurface2, child: const Icon(Icons.tv_rounded)),
                                                  ),
                                            Center(
                                              child: CircleAvatar(
                                                radius: 16,
                                                backgroundColor: Colors.black.withValues(alpha: 0.6),
                                                child: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 20),
                                              ),
                                            ),
                                            Positioned(
                                              left: 6,
                                              top: 6,
                                              child: Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.75), borderRadius: BorderRadius.circular(5)),
                                                child: Text('B${e.number}', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Colors.white)),
                                              ),
                                            ),
                                            if (progRatio > 0)
                                              Positioned(
                                                left: 0,
                                                right: 0,
                                                bottom: 0,
                                                child: Container(
                                                  height: 3.5,
                                                  color: Colors.black54,
                                                  alignment: Alignment.centerLeft,
                                                  child: FractionallySizedBox(
                                                    widthFactor: progRatio,
                                                    child: Container(color: watched ? kOk : kCyan),
                                                  ),
                                                ),
                                              ),
                                          ]),
                                        ),
                                      ),
                                      const SizedBox(width: 14),
                                      Expanded(
                                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                          Row(children: [
                                            Expanded(
                                              child: Text(
                                                e.title,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: Colors.white),
                                              ),
                                            ),
                                            if (watched) const Icon(Icons.check_circle_rounded, size: 16, color: kOk),
                                          ]),
                                          const SizedBox(height: 4),
                                          Wrap(spacing: 8, children: [
                                            if (e.duration.isNotEmpty) Text(e.duration, style: const TextStyle(fontSize: 11.5, color: kTextMuted)),
                                            if (hist != null && hist.pos > 5)
                                              Text(
                                                hist.dur > 0 ? '${formatDuration(hist.pos)} / ${formatDuration(hist.dur)}' : formatDuration(hist.pos),
                                                style: TextStyle(fontSize: 11.5, color: watched ? kOk : kCyan, fontWeight: FontWeight.w700),
                                              ),
                                            if (e.rating.isNotEmpty) Text('★ ${e.rating}', style: const TextStyle(fontSize: 11.5, color: kGold, fontWeight: FontWeight.w700)),
                                          ]),
                                          if (e.plot.isNotEmpty) ...[
                                            const SizedBox(height: 4),
                                            Text(e.plot, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: kTextSoft, height: 1.35)),
                                          ],
                                        ]),
                                      ),
                                    ]),
                                  ),
                                );
                              }),
                            );
                          }),
                        ),
                        const SizedBox(width: 8),
                        Tooltip(
                          message: AppL10n.tr('download_episode'),
                          child: StatefulBuilder(builder: (dlCtx, setDlLocal) {
                            return InkWell(
                              borderRadius: BorderRadius.circular(12),
                              onFocusChange: (_) => setDlLocal(() {}),
                              onTap: () {
                                widget.state.media.startDownload(PlayItem(
                                  title: '${it.name} S${activeSeason.toString().padLeft(2, '0')}E${e.number.toString().padLeft(2, '0')}',
                                  url: e.url,
                                  key: epKey,
                                  kind: 'series',
                                  poster: it.poster,
                                  userAgent: ua,
                                ));
                                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(AppL10n.tr('downloading_item', {'name': e.title}))));
                              },
                              child: Builder(builder: (dlInnerCtx) {
                                final dlFocused = Focus.of(dlInnerCtx).hasPrimaryFocus;
                                return AnimatedContainer(
                                  duration: const Duration(milliseconds: 110),
                                  width: 48,
                                  height: 48,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: dlFocused ? kGold : Colors.white.withValues(alpha: 0.06),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: dlFocused ? Colors.white : Colors.white.withValues(alpha: 0.12),
                                      width: dlFocused ? 2 : 1,
                                    ),
                                  ),
                                  child: Icon(
                                    Icons.download_outlined,
                                    color: dlFocused ? Colors.black : kGold,
                                    size: 20,
                                  ),
                                );
                              }),
                            );
                          }),
                        ),
                      ],
                    ),
                  );
                },
              );

              if (!wide) {
                return Column(children: [
                  if (resumeTarget != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 2),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => _playEpisode(context, data, resumeTarget.season, resumeTarget.epIdx),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          decoration: BoxDecoration(
                            color: accent.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: accent.withValues(alpha: 0.55)),
                          ),
                          child: Row(children: [
                            Icon(resumeTarget.isNext ? Icons.skip_next_rounded : Icons.play_arrow_rounded, color: accent),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text(AppL10n.tr('last_watched'), style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: kTextMuted)),
                                Text(resumeTarget.subLabel, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
                              ]),
                            ),
                            Text(resumeTarget.btnLabel, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: accent)),
                          ]),
                        ),
                      ),
                    ),
                  SizedBox(height: 60, child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8), children: [
                    for (final sn in seasons)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(AppL10n.tr('season_lbl', {'n': '$sn'})),
                          selected: sn == activeSeason,
                          onSelected: (_) => setState(() => _selectedSeason = sn),
                        ),
                      ),
                  ])),
                  Expanded(child: episodeList),
                ]);
              }

              return Row(children: [
                SizedBox(
                  width: 240,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 12, 8),
                      child: FilledButton.icon(
                        autofocus: true,
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: const Color(0xFF0A0F1D),
                          minimumSize: const Size.fromHeight(44),
                        ),
                        onPressed: resumeTarget != null
                            ? () => _playEpisode(context, data, resumeTarget.season, resumeTarget.epIdx)
                            : (eps.isEmpty ? null : () => _playEpisode(context, data, activeSeason, 0)),
                        icon: Icon(resumeTarget?.isNext == true ? Icons.skip_next_rounded : Icons.play_arrow_rounded),
                        label: Text(
                          resumeTarget != null ? resumeTarget.btnLabel : AppL10n.tr('watch_s_e1', {'s': '$activeSeason'}),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                    ),
                    if (resumeTarget != null)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 12, 8),
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          decoration: BoxDecoration(
                            color: accent.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: accent.withValues(alpha: 0.45)),
                          ),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(AppL10n.tr('last_watched'), style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: kTextMuted)),
                            const SizedBox(height: 2),
                            Text(resumeTarget.subLabel, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
                          ]),
                        ),
                      ),
                    Expanded(child: FocusTraversalGroup(child: seasonList)),
                  ]),
                ),
                const VerticalDivider(width: 1),
                Expanded(child: FocusTraversalGroup(child: episodeList)),
              ]);
            },
          ),
        ),
      ]),
    );
  }
}

// ===================== Birleşik Favoriler (Canlı TV + Film + Dizi) =====================
class FavoritesView extends StatefulWidget {
  final AppState s;
  final void Function(int tab)? onNavigateTab;
  const FavoritesView(this.s, {this.onNavigateTab, super.key});
  @override
  State<FavoritesView> createState() => _FavoritesViewState();
}

class _FavoritesViewState extends State<FavoritesView> {
  int _tab = 0;
  bool _autoSelected = false;
  int _liveCount = 0;
  int _movieCount = 0;
  int _seriesCount = 0;
  int _dv = -1, _fv = -1, _wv = -1, _vv = -1;

  AppState get s => widget.s;

  @override
  void initState() {
    super.initState();
    s.addListener(_onState);
    _loadCounts();
  }

  @override
  void dispose() {
    s.removeListener(_onState);
    super.dispose();
  }

  void _onState() {
    if (_dv != s.dataVersion || _fv != s.favVersion || _wv != s.watchVersion || _vv != s.vodVersion) {
      _loadCounts();
    }
  }

  Future<void> _loadCounts() async {
    _dv = s.dataVersion;
    _fv = s.favVersion;
    _wv = s.watchVersion;
    _vv = s.vodVersion;
    final src = s.active?.id;
    final vodSrc = s.mergeVodSources ? '*' : src;
    final live = src == null ? 0 : await Db.countFavChannels(src, profile: s.profile.id, kids: s.profile.kids);
    final movies = (vodSrc == null || vodSrc.isEmpty)
        ? 0
        : await Db.countWatchByKind(vodSrc, profile: s.profile.id, kind: 'movie', kids: s.profile.kids);
    final series = (vodSrc == null || vodSrc.isEmpty)
        ? 0
        : await Db.countWatchByKind(vodSrc, profile: s.profile.id, kind: 'series', kids: s.profile.kids);
    if (!mounted) return;
    setState(() {
      _liveCount = live;
      _movieCount = movies;
      _seriesCount = series;
      if (!_autoSelected) {
        _autoSelected = true;
        if (live == 0 && movies > 0) {
          _tab = 1;
        } else if (live == 0 && series > 0) {
          _tab = 2;
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final tabs = [
      (Icons.live_tv_rounded, '${AppL10n.tr('live_short')} ($_liveCount)'),
      (Icons.movie_outlined, '${AppL10n.tr('movies')} ($_movieCount)'),
      (Icons.tv_outlined, '${AppL10n.tr('series')} ($_seriesCount)'),
    ];
    return Column(children: [
      Container(
        height: 52,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: [
            for (var i = 0; i < tabs.length; i++) ...[
              if (i > 0) const SizedBox(width: 8),
              StatefulBuilder(builder: (ctx, setLocal) {
                return InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onFocusChange: (_) => setLocal(() {}),
                  onTap: () => setState(() => _tab = i),
                  child: Builder(builder: (innerCtx) {
                    final focused = Focus.of(innerCtx).hasFocus;
                    final sel = _tab == i;
                    return Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      decoration: BoxDecoration(
                        color: focused
                            ? Colors.white
                            : sel
                                ? kCyan.withValues(alpha: 0.22)
                                : Colors.white.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: focused ? Colors.white : (sel ? kCyan : Colors.white.withValues(alpha: 0.14)),
                          width: focused ? 2.5 : 1.2,
                        ),
                      ),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Icon(
                          tabs[i].$1,
                          size: 16,
                          color: focused ? const Color(0xFF0B0E17) : (sel ? kCyan : kTextSoft),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          tabs[i].$2,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: (focused || sel) ? FontWeight.w800 : FontWeight.w600,
                            color: focused ? const Color(0xFF0B0E17) : (sel ? kCyan : kTextSoft),
                          ),
                        ),
                      ]),
                    );
                  }),
                );
              }),
            ],
          ]),
        ),
      ),
      Expanded(
        child: IndexedStack(index: _tab, children: [
          ChannelsView(s, mode: ViewMode.favorites, onNavigateTab: widget.onNavigateTab),
          VodView(s, kind: 'movie', watchOnly: true),
          VodView(s, kind: 'series', watchOnly: true),
        ]),
      ),
    ]);
  }
}

// ===================== Kitaplık (Devam Et, İzleme Listesi, Favoriler, İndirilenler, Kayıtlar) =====================
class LibraryView extends StatefulWidget {
  final AppState s;
  const LibraryView(this.s, {super.key});
  @override
  State<LibraryView> createState() => _LibraryViewState();
}

class _LibraryViewState extends State<LibraryView> {
  int _tab = 0;
  static List<(IconData, String)> get _tabs => [
    (Icons.play_circle_outline_rounded, AppL10n.tr('lib_continue')),
    (Icons.bookmark_outline_rounded, AppL10n.tr('lib_watchlist')),
    (Icons.favorite_outline_rounded, AppL10n.tr('lib_favorites')),
    (Icons.download_done_rounded, AppL10n.tr('lib_downloads')),
    (Icons.fiber_manual_record_outlined, AppL10n.tr('lib_recordings')),
  ];

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    return Column(children: [
      Container(
        height: 52,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: [
            for (var i = 0; i < _tabs.length; i++) ...[
              if (i > 0) const SizedBox(width: 8),
              StatefulBuilder(builder: (ctx, setLocal) {
                return InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onFocusChange: (_) => setLocal(() {}),
                  onTap: () => setState(() => _tab = i),
                  child: Builder(builder: (innerCtx) {
                    final focused = Focus.of(innerCtx).hasFocus;
                    final sel = _tab == i;
                    return Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      decoration: BoxDecoration(
                        color: focused
                            ? Colors.white
                            : sel
                                ? kCyan.withValues(alpha: 0.22)
                                : Colors.white.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: focused ? Colors.white : (sel ? kCyan : Colors.white.withValues(alpha: 0.14)),
                          width: focused ? 2.5 : 1.2,
                        ),
                      ),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Icon(
                          _tabs[i].$1,
                          size: 16,
                          color: focused ? const Color(0xFF0B0E17) : (sel ? kCyan : kTextSoft),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          _tabs[i].$2,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: (focused || sel) ? FontWeight.w800 : FontWeight.w600,
                            color: focused ? const Color(0xFF0B0E17) : (sel ? kCyan : kTextSoft),
                          ),
                        ),
                      ]),
                    );
                  }),
                );
              }),
            ],
          ]),
        ),
      ),
      Expanded(
        child: IndexedStack(index: _tab, children: [
          _ContinueList(s),
          VodView(s, watchOnly: true),
          ChannelsView(s, mode: ViewMode.favorites),
          _DownloadsTab(s),
          _RecordingsTab(s),
        ]),
      ),
    ]);
  }
}

class _ContinueList extends StatefulWidget {
  final AppState s;
  const _ContinueList(this.s);
  @override
  State<_ContinueList> createState() => _ContinueListState();
}

class _ContinueListState extends State<_ContinueList> {
  List<HistoryEntry> list = [];
  int hv = -1, dv = -1;
  AppState get s => widget.s;

  @override
  void initState() {
    super.initState();
    s.addListener(_onState);
    _load();
  }

  @override
  void dispose() {
    s.removeListener(_onState);
    super.dispose();
  }

  void _onState() {
    if (hv != s.histVersion || dv != s.dataVersion) _load();
  }

  Future<void> _load() async {
    hv = s.histVersion;
    dv = s.dataVersion;
    final r = await Db.continueWatching(s.profile.id);
    if (mounted) setState(() => list = r);
  }

  @override
  Widget build(BuildContext context) {
    if (list.isEmpty) return Center(child: Text(AppL10n.tr('empty_continue')));
    final accent = Theme.of(context).colorScheme.primary;
    return LayoutBuilder(builder: (_, c) {
      final cols = c.maxWidth >= 820 ? 2 : 1;
      return GridView.builder(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: cols,
          mainAxisExtent: 86,
          crossAxisSpacing: 12,
          mainAxisSpacing: 10,
        ),
        itemCount: list.length,
        itemBuilder: (_, i) {
          final h = list[i];
          final prog = h.dur > 0 ? (h.pos / h.dur).clamp(0.0, 1.0).toDouble() : 0.0;
          final pct = h.dur > 0 ? '%${(prog * 100).round()}' : '';
          final timeLabel = h.dur > 0
              ? '${formatDuration(h.pos)} / ${formatDuration(h.dur)}  •  $pct'
              : formatDuration(h.pos);
          return StatefulBuilder(builder: (ctx, setLocal) {
            return InkWell(
              borderRadius: BorderRadius.circular(12),
              onFocusChange: (_) => setLocal(() {}),
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => PlayerScreen(s, h.toPlay()))),
              child: Builder(builder: (innerCtx) {
                final focused = Focus.of(innerCtx).hasFocus;
                return AnimatedContainer(
                  duration: const Duration(milliseconds: 110),
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: focused ? Colors.white.withValues(alpha: 0.12) : Theme.of(context).colorScheme.surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: focused ? Colors.white : kBorderSoft,
                      width: focused ? 2.0 : 1.0,
                    ),
                  ),
                  child: Row(children: [
                    Container(
                      width: 52,
                      height: 70,
                      decoration: BoxDecoration(
                        color: kSurface2,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: h.poster.isEmpty
                          ? Icon(h.kind == 'series' ? Icons.tv_rounded : Icons.movie_outlined, color: accent, size: 24)
                          : Image.network(
                              h.poster,
                              fit: BoxFit.cover,
                              cacheWidth: 140,
                              filterQuality: FilterQuality.low,
                              errorBuilder: (_, __, ___) =>
                                  Icon(h.kind == 'series' ? Icons.tv_rounded : Icons.movie_outlined, color: accent, size: 24),
                            ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            h.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            timeLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 11.5, color: kTextSoft, fontWeight: FontWeight.w500),
                          ),
                          const SizedBox(height: 7),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(3),
                            child: LinearProgressIndicator(
                              value: prog,
                              minHeight: 4,
                              color: kCyan,
                              backgroundColor: Colors.white.withValues(alpha: 0.12),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: focused ? kCyan : kCyan.withValues(alpha: 0.16),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.play_arrow_rounded,
                        size: 20,
                        color: focused ? const Color(0xFF0A0F1D) : kCyan,
                      ),
                    ),
                  ]),
                );
              }),
            );
          });
        },
      );
    });
  }
}

class _DownloadsTab extends StatefulWidget {
  final AppState s;
  const _DownloadsTab(this.s);
  @override
  State<_DownloadsTab> createState() => _DownloadsTabState();
}

class _DownloadsTabState extends State<_DownloadsTab> {
  List<DownloadItem> list = [];
  int mv = -1;
  AppState get s => widget.s;

  @override
  void initState() {
    super.initState();
    s.addListener(_onState);
    _load();
  }

  @override
  void dispose() {
    s.removeListener(_onState);
    super.dispose();
  }

  void _onState() {
    if (mv != s.mediaVersion) _load();
  }

  Future<void> _load() async {
    mv = s.mediaVersion;
    final r = await Db.downloads();
    if (mounted) setState(() => list = r);
  }

  @override
  Widget build(BuildContext context) {
    final active = s.media.activeDownloads.values.toList();
    if (active.isEmpty && list.isEmpty) {
      return Center(child: Text(AppL10n.tr('empty_downloads')));
    }
    return ListView(padding: const EdgeInsets.all(12), children: [
      for (final a in active)
        Card(
          child: ListTile(
            leading: const Icon(Icons.downloading_rounded, color: kCyan),
            title: Text(a.title, maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const SizedBox(height: 6),
              LinearProgressIndicator(value: a.progress, color: kCyan),
              const SizedBox(height: 4),
              Text('${formatBytes(a.receivedBytes)}${a.totalBytes > 0 ? ' / ${formatBytes(a.totalBytes)}' : ''}'),
            ]),
            trailing: IconButton(icon: const Icon(Icons.close, color: kLive), onPressed: a.cancel),
          ),
        ),
      for (final d in list)
        ListTile(
          leading: const Icon(Icons.offline_pin_rounded, color: kOk),
          title: Text(d.title, maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: Text(formatBytes(d.sizeBytes)),
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
            IconButton(
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                final f = File(d.filePath);
                if (await f.exists()) await f.delete();
                await Db.deleteDownload(d.key);
                _load();
              },
            ),
            const Icon(Icons.play_arrow_rounded, color: kCyan),
          ]),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => PlayerScreen(s, PlayItem(title: d.title, url: d.filePath, key: d.key, kind: 'offline'))),
          ),
        ),
    ]);
  }
}

class _RecordingsTab extends StatefulWidget {
  final AppState s;
  const _RecordingsTab(this.s);
  @override
  State<_RecordingsTab> createState() => _RecordingsTabState();
}

class _RecordingsTabState extends State<_RecordingsTab> {
  List<RecordingItem> list = [];
  int mv = -1;
  AppState get s => widget.s;

  @override
  void initState() {
    super.initState();
    s.addListener(_onState);
    _load();
  }

  @override
  void dispose() {
    s.removeListener(_onState);
    super.dispose();
  }

  void _onState() {
    if (mv != s.mediaVersion) _load();
  }

  Future<void> _load() async {
    mv = s.mediaVersion;
    final r = await Db.recordings();
    if (mounted) setState(() => list = r);
  }

  @override
  Widget build(BuildContext context) {
    final active = s.media.activeRecordings.values.toList();
    if (active.isEmpty && list.isEmpty) {
      return Center(child: Text(AppL10n.tr('empty_recordings')));
    }
    return ListView(padding: const EdgeInsets.all(12), children: [
      for (final a in active)
        Card(
          child: ListTile(
            leading: const Icon(Icons.fiber_manual_record, color: kLive),
            title: Text(a.title, maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: Text('${a.channelName} · ${formatDuration(a.elapsedSec)} · ${formatBytes(a.bytesWritten)}'),
            trailing: FilledButton(
              style: FilledButton.styleFrom(backgroundColor: kLive, foregroundColor: Colors.white),
              onPressed: () => s.media.stopRecording(a.id),
              child: Text(AppL10n.tr('stop')),
            ),
          ),
        ),
      for (final r in list)
        ListTile(
          leading: const Icon(Icons.video_file_rounded, color: kGold),
          title: Text(r.title, maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: Text('${r.channelName} · ${formatDuration(r.durationSec)} · ${formatBytes(r.sizeBytes)}'),
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
            IconButton(
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                final f = File(r.filePath);
                if (await f.exists()) await f.delete();
                await Db.deleteRecording(r.id);
                _load();
              },
            ),
            const Icon(Icons.play_arrow_rounded, color: kCyan),
          ]),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => PlayerScreen(s, PlayItem(title: r.title, url: r.filePath, key: r.id, kind: 'recording'))),
          ),
        ),
    ]);
  }
}

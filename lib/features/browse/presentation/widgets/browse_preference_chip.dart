import 'package:device/device.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../domain/entities/browse_catalog.dart';

class BrowsePreferenceChip extends StatefulWidget {
  final String label;
  final IconData? icon;
  final bool isSelected;
  final VoidCallback onTap;

  const BrowsePreferenceChip({
    super.key,
    required this.label,
    required this.isSelected,
    required this.onTap,
    this.icon,
  });

  @override
  State<BrowsePreferenceChip> createState() => _BrowsePreferenceChipState();
}

class _BrowsePreferenceChipState extends State<BrowsePreferenceChip> {
  bool _focused = false;
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final showFocus = Device.isTv && _focused;
    final active = showFocus || _hovered;

    return Focus(
      canRequestFocus: Device.isTv,
      skipTraversal: !Device.isTv,
      onFocusChange: (val) {
        final next = Device.isTv && val;
        if (_focused != next) setState(() => _focused = next);
        if (next) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              Scrollable.ensureVisible(
                context,
                alignment: 0.45,
                duration: const Duration(milliseconds: 180),
              );
            }
          });
        }
      },
      onKeyEvent: (node, event) {
        if (event is KeyDownEvent) {
          if (event.logicalKey == LogicalKeyboardKey.select ||
              event.logicalKey == LogicalKeyboardKey.enter ||
              event.logicalKey == LogicalKeyboardKey.numpadEnter ||
              event.logicalKey == LogicalKeyboardKey.space ||
              event.logicalKey == LogicalKeyboardKey.gameButtonA) {
            widget.onTap();
            return KeyEventResult.handled;
          }
        }
        return KeyEventResult.ignored;
      },
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: widget.onTap,
          behavior: HitTestBehavior.opaque,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6.5),
            decoration: BoxDecoration(
              color: widget.isSelected
                  ? theme.colorScheme.primary
                  : (active
                      ? theme.colorScheme.surfaceContainerHighest
                      : theme.colorScheme.surface),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: showFocus
                    ? theme.colorScheme.primary
                    : (widget.isSelected
                        ? theme.colorScheme.primary
                        : theme.colorScheme.outline.withValues(alpha: 0.85)),
                width: showFocus ? 2.0 : 1.0,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (widget.icon != null) ...[
                  Icon(
                    widget.icon,
                    size: 13.5,
                    color: widget.isSelected
                        ? theme.colorScheme.onPrimary
                        : theme.colorScheme.secondary,
                  ),
                  const SizedBox(width: 5),
                ],
                Text(
                  widget.label,
                  style: GoogleFonts.inter(
                    fontSize: 11.5,
                    fontWeight: widget.isSelected || showFocus
                        ? FontWeight.w700
                        : FontWeight.w600,
                    color: widget.isSelected
                        ? theme.colorScheme.onPrimary
                        : theme.colorScheme.onSurface,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class BrowseFavoritesResult {
  final List<String> favoriteRegions;
  final List<String> favoriteLanguages;

  const BrowseFavoritesResult({
    required this.favoriteRegions,
    required this.favoriteLanguages,
  });
}

class BrowseFavoritesDialog extends StatefulWidget {
  final List<String> initialRegions;
  final List<String> initialLanguages;

  const BrowseFavoritesDialog({
    super.key,
    required this.initialRegions,
    required this.initialLanguages,
  });

  @override
  State<BrowseFavoritesDialog> createState() => _BrowseFavoritesDialogState();
}

class _BrowseFavoritesDialogState extends State<BrowseFavoritesDialog> {
  late List<String> _regions;
  late List<String> _languages;

  @override
  void initState() {
    super.initState();
    _regions = List<String>.from(widget.initialRegions);
    _languages = List<String>.from(widget.initialLanguages);
  }

  void _toggleRegion(String code) {
    setState(() {
      if (_regions.contains(code)) {
        _regions.remove(code);
      } else {
        _regions.add(code);
      }
    });
  }

  void _toggleLanguage(String code) {
    setState(() {
      if (_languages.contains(code)) {
        _languages.remove(code);
      } else {
        _languages.add(code);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
      backgroundColor: theme.colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: theme.colorScheme.outline),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 580, maxHeight: 540),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'FAVOURITE REGIONS & LANGUAGES',
                          style: GoogleFonts.outfit(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Pin regions & languages to filter Releases, OTT, In Theaters & Coming Soon.',
                          style: theme.textTheme.bodyMedium?.copyWith(fontSize: 11.5),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  BrowsePreferenceChip(
                    label: 'Clear',
                    isSelected: false,
                    onTap: () => setState(() {
                      _regions.clear();
                      _languages.clear();
                    }),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _sectionHeader(theme, 'REGIONS'),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final c in BrowseCatalog.countries)
                            BrowsePreferenceChip(
                              label: c.label,
                              isSelected: _regions.contains(c.value),
                              onTap: () => _toggleRegion(c.value),
                            ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      _sectionHeader(theme, 'LANGUAGES'),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final l in BrowseCatalog.languages)
                            BrowsePreferenceChip(
                              label: l.label,
                              isSelected: _languages.contains(l.value),
                              onTap: () => _toggleLanguage(l.value),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Align(
                alignment: Alignment.centerRight,
                child: Wrap(
                  alignment: WrapAlignment.end,
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    BrowsePreferenceChip(
                      label: 'Cancel',
                      isSelected: false,
                      onTap: () => Navigator.of(context).pop(),
                    ),
                    BrowsePreferenceChip(
                      label: 'Save Favourites',
                      icon: Icons.check_rounded,
                      isSelected: true,
                      onTap: () => Navigator.of(context).pop(
                        BrowseFavoritesResult(
                          favoriteRegions: List.unmodifiable(_regions),
                          favoriteLanguages: List.unmodifiable(_languages),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sectionHeader(ThemeData theme, String label) {
    return Text(
      label,
      style: GoogleFonts.inter(
        fontSize: 10.5,
        fontWeight: FontWeight.w800,
        letterSpacing: 1.3,
        color: theme.colorScheme.secondary,
      ),
    );
  }
}

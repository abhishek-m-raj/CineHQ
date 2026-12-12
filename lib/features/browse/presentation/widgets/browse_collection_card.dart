import 'package:cached_network_image/cached_network_image.dart';
import 'package:device/device.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../domain/entities/browse_collection.dart';

enum BrowseCollectionCardStyle {
  hero,
  platform,
  category,
}

class BrowseCollectionCard extends StatefulWidget {
  final BrowseCollectionConfig collection;
  final VoidCallback onTap;
  final BrowseCollectionCardStyle style;
  final FocusNode? focusNode;
  final bool autofocus;
  final VoidCallback? onFocused;
  final BuildContext? shelfContext;

  const BrowseCollectionCard({
    super.key,
    required this.collection,
    required this.onTap,
    this.style = BrowseCollectionCardStyle.category,
    this.focusNode,
    this.autofocus = false,
    this.onFocused,
    this.shelfContext,
  });

  @override
  State<BrowseCollectionCard> createState() => _BrowseCollectionCardState();
}

class _BrowseCollectionCardState extends State<BrowseCollectionCard> {
  late FocusNode _focusNode;
  bool _isInternalFocusNode = false;
  bool _isFocused = false;
  bool _isHovered = false;

  @override
  void initState() {
    super.initState();
    _initFocusNode();
  }

  void _initFocusNode() {
    if (widget.focusNode != null) {
      _focusNode = widget.focusNode!;
      _isInternalFocusNode = false;
    } else {
      _focusNode = FocusNode(debugLabel: 'CollectionCard_${widget.collection.id}');
      _isInternalFocusNode = true;
    }
  }

  @override
  void didUpdateWidget(covariant BrowseCollectionCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.focusNode != oldWidget.focusNode) {
      if (_isInternalFocusNode) {
        _focusNode.dispose();
      }
      _initFocusNode();
    }
  }

  @override
  void dispose() {
    if (_isInternalFocusNode) {
      _focusNode.dispose();
    }
    super.dispose();
  }

  void _onFocusChanged(bool hasFocus) {
    if (!Device.isTv) {
      if (_isFocused) setState(() => _isFocused = false);
      return;
    }
    if (_isFocused != hasFocus) {
      setState(() => _isFocused = hasFocus);
    }
    if (hasFocus) {
      widget.onFocused?.call();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_focusNode.hasFocus) return;
        Scrollable.ensureVisible(
          context,
          alignment: 0.45,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
        );
        final shelfCtx = widget.shelfContext;
        if (shelfCtx != null && shelfCtx.mounted) {
          Scrollable.ensureVisible(
            shelfCtx,
            alignment: 0.42,
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOutCubic,
          );
        }
      });
    }
  }

  bool get _hasBackdrop {
    final bp = widget.collection.backdropPath;
    return bp != null && bp.isNotEmpty;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final showFocus = Device.isTv && _isFocused;
    final isActive = showFocus || _isHovered;
    final radius = widget.style == BrowseCollectionCardStyle.hero ? 14.0 : 12.0;
    final hasPhoto = _hasBackdrop;
    final brandAccent = widget.collection.accentColor;
    final isImdbTop250 = widget.collection.id == 'imdb_top_250';

    final Color focusBorderColor =
        widget.style == BrowseCollectionCardStyle.platform || isImdbTop250
            ? Color.lerp(Colors.white, brandAccent, 0.45)!
            : theme.colorScheme.primary;

    final Color idleBorderColor = isImdbTop250
        ? brandAccent.withValues(alpha: 0.42)
        : (hasPhoto
            ? Colors.white.withValues(alpha: 0.14)
            : theme.colorScheme.outline.withValues(alpha: isDark ? 0.8 : 0.9));

    final Color baseSurface = hasPhoto
        ? const Color(0xFF0E0E11)
        : (isDark
            ? const Color(0xFF121215)
            : theme.colorScheme.surfaceContainerHighest);

    return Focus(
      focusNode: _focusNode,
      autofocus: Device.isTv && widget.autofocus,
      canRequestFocus: Device.isTv,
      skipTraversal: !Device.isTv,
      onFocusChange: _onFocusChanged,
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
        onEnter: (_) {
          setState(() => _isHovered = true);
          if (!Device.isTv) {
            widget.onFocused?.call();
          }
        },
        onExit: (_) => setState(() => _isHovered = false),
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: () {
            if (Device.isTv) {
              _focusNode.requestFocus();
            }
            widget.onTap();
          },
          behavior: HitTestBehavior.opaque,
          child: AnimatedScale(
            scale: showFocus ? 1.045 : (_isHovered ? 1.02 : 1.0),
            duration: const Duration(milliseconds: 170),
            curve: Curves.easeOutCubic,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 170),
              curve: Curves.easeOutCubic,
              decoration: BoxDecoration(
                color: baseSurface,
                borderRadius: BorderRadius.circular(radius),
                border: Border.all(
                  color: showFocus
                      ? focusBorderColor
                      : (_isHovered
                          ? (hasPhoto
                              ? Colors.white.withValues(alpha: 0.45)
                              : theme.colorScheme.primary.withValues(alpha: 0.45))
                          : idleBorderColor),
                  width: showFocus ? 2.5 : 1.0,
                ),
                boxShadow: showFocus
                    ? [
                        BoxShadow(
                          color: (widget.style == BrowseCollectionCardStyle.platform ||
                                      isImdbTop250
                                  ? brandAccent
                                  : theme.colorScheme.primary)
                              .withValues(alpha: 0.30),
                          blurRadius: 18,
                          spreadRadius: 1,
                        ),
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.55),
                          blurRadius: 14,
                          offset: const Offset(0, 6),
                        ),
                      ]
                    : [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.08),
                          blurRadius: 8,
                          offset: const Offset(0, 3),
                        ),
                      ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(radius - 1),
                child: _buildStyleContent(context, isActive, isDark),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStyleContent(BuildContext context, bool isActive, bool isDark) {
    switch (widget.style) {
      case BrowseCollectionCardStyle.hero:
        return _buildHeroCard(context, isActive, isDark);
      case BrowseCollectionCardStyle.platform:
        return _buildPlatformCard(context, isActive, isDark);
      case BrowseCollectionCardStyle.category:
        return _buildCategoryCard(context, isActive, isDark);
    }
  }

  Widget _buildBackdropLayer({
    required bool isActive,
    String size = 'w780',
    double dimAlpha = 0.26,
  }) {
    final backdropPath = widget.collection.backdropPath;
    if (backdropPath == null || backdropPath.isEmpty) {
      return const SizedBox.shrink();
    }
    return AnimatedScale(
      scale: isActive ? 1.04 : 1.0,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
      child: CachedNetworkImage(
        imageUrl: 'https://image.tmdb.org/t/p/$size$backdropPath',
        fit: BoxFit.cover,
        color: Colors.black.withValues(alpha: isActive ? dimAlpha * 0.65 : dimAlpha),
        colorBlendMode: BlendMode.darken,
        placeholder: (_, _) => const SizedBox.shrink(),
        errorWidget: (_, _, _) => const SizedBox.shrink(),
      ),
    );
  }

  Widget _buildHeroCard(BuildContext context, bool isActive, bool isDark) {
    final hasPhoto = _hasBackdrop;
    final posters = widget.collection.previewPosters;
    final rating = widget.collection.featuredRating;
    final subtitleText = widget.collection.featuredTitle != null
        ? 'Featuring ${widget.collection.featuredTitle}'
        : widget.collection.subtitle;

    return Stack(
      fit: StackFit.expand,
      children: [
        if (hasPhoto) _buildBackdropLayer(isActive: isActive, dimAlpha: 0.22),
        Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.bottomLeft,
              end: Alignment.topRight,
              colors: hasPhoto
                  ? [
                      const Color(0xFF08080A).withValues(alpha: 0.96),
                      const Color(0xFF08080A).withValues(alpha: 0.70),
                      const Color(0xFF08080A).withValues(alpha: 0.14),
                    ]
                  : [
                      isDark ? const Color(0xFF141418) : const Color(0xFFEAEAEF),
                      isDark ? const Color(0xFF1C1C22) : const Color(0xFFF6F6FA),
                    ],
              stops: hasPhoto ? const [0.0, 0.56, 1.0] : const [0.0, 1.0],
            ),
          ),
        ),
        if (posters.isNotEmpty)
          Positioned(
            right: 14,
            bottom: 14,
            child: _MiniPosterFrame(
              posterPath: posters.first,
              width: 54,
              height: 80,
            ),
          ),
        Padding(
          padding: EdgeInsets.fromLTRB(
            18,
            15,
            posters.isNotEmpty ? 80 : 18,
            15,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
                    decoration: BoxDecoration(
                      color: hasPhoto
                          ? Colors.black.withValues(alpha: 0.52)
                          : (isDark
                              ? Colors.white.withValues(alpha: 0.08)
                              : Colors.black.withValues(alpha: 0.06)),
                      borderRadius: BorderRadius.circular(5),
                      border: Border.all(
                        color: hasPhoto
                            ? Colors.white.withValues(alpha: 0.18)
                            : Colors.transparent,
                      ),
                    ),
                    child: Text(
                      (widget.collection.badge ?? 'CURATED').toUpperCase(),
                      style: GoogleFonts.inter(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.4,
                        color: hasPhoto
                            ? Colors.white.withValues(alpha: 0.92)
                            : Theme.of(context).colorScheme.secondary,
                      ),
                    ),
                  ),
                  if (rating != null && rating > 0)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.58),
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.star_rounded,
                            size: 13,
                            color: Color(0xFFFFB800),
                          ),
                          const SizedBox(width: 3),
                          Text(
                            rating.toStringAsFixed(1),
                            style: GoogleFonts.inter(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.collection.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.outfit(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.4,
                      color: hasPhoto
                          ? Colors.white
                          : Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitleText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.inter(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                      color: hasPhoto
                          ? Colors.white.withValues(alpha: 0.76)
                          : Theme.of(context).colorScheme.secondary,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildPlatformCard(BuildContext context, bool isActive, bool isDark) {
    final hasPhoto = _hasBackdrop;
    final brand = widget.collection.accentColor;
    final posters = widget.collection.previewPosters;
    final subtitleText = widget.collection.featuredTitle != null
        ? widget.collection.featuredTitle!
        : widget.collection.subtitle;

    return Stack(
      fit: StackFit.expand,
      children: [
        if (hasPhoto) _buildBackdropLayer(isActive: isActive, size: 'w500', dimAlpha: 0.34),
        Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.bottomLeft,
              end: Alignment.topRight,
              colors: hasPhoto
                  ? [
                      const Color(0xFF09090C).withValues(alpha: 0.95),
                      Color.lerp(const Color(0xFF0C0C10), brand, 0.24)!
                          .withValues(alpha: 0.80),
                      Color.lerp(const Color(0xFF0C0C10), brand, 0.38)!
                          .withValues(alpha: 0.45),
                    ]
                  : [
                      isDark
                          ? Color.lerp(const Color(0xFF111114), brand, 0.14)!
                          : Color.lerp(const Color(0xFFF3F3F7), brand, 0.12)!,
                      isDark
                          ? Color.lerp(const Color(0xFF17171B), brand, 0.24)!
                          : Color.lerp(const Color(0xFFFFFFFF), brand, 0.18)!,
                    ],
            ),
          ),
        ),
        Positioned(
          left: 0,
          top: 14,
          bottom: 14,
          child: Container(
            width: 3,
            decoration: BoxDecoration(
              color: brand.withValues(alpha: isActive ? 1.0 : 0.72),
              borderRadius: const BorderRadius.horizontal(right: Radius.circular(2)),
            ),
          ),
        ),
        if (posters.isNotEmpty)
          Positioned(
            right: 11,
            top: 10,
            child: _StackedMiniPosters(
              posters: posters.take(2).toList(),
              width: 28,
              height: 40,
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                decoration: BoxDecoration(
                  color: brand.withValues(alpha: hasPhoto ? 0.24 : 0.16),
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(
                    color: brand.withValues(alpha: 0.5),
                    width: 0.8,
                  ),
                ),
                child: Text(
                  widget.collection.badge ?? 'OTT',
                  style: GoogleFonts.inter(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.1,
                    color: hasPhoto || isDark
                        ? Colors.white
                        : Theme.of(context).colorScheme.onSurface,
                  ),
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.collection.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.outfit(
                      fontSize: 16.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.3,
                      color: hasPhoto || isDark
                          ? Colors.white
                          : Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitleText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.inter(
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      color: hasPhoto || isDark
                          ? Colors.white.withValues(alpha: 0.68)
                          : Theme.of(context).colorScheme.secondary,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildCategoryCard(BuildContext context, bool isActive, bool isDark) {
    final hasPhoto = _hasBackdrop;
    final posters = widget.collection.previewPosters;
    final kind = widget.collection.kind;
    final isImdbTop250 = widget.collection.id == 'imdb_top_250';

    final String? watermarkText = switch (kind) {
      BrowseCollectionKind.language =>
        widget.collection.nativeLabel ?? widget.collection.badge,
      BrowseCollectionKind.country => widget.collection.badge,
      BrowseCollectionKind.era => isImdbTop250 ? null : widget.collection.badge,
      _ => null,
    };

    final String subtitleText = widget.collection.featuredTitle != null
        ? widget.collection.featuredTitle!
        : widget.collection.subtitle;

    final Color textColor =
        hasPhoto || isDark ? Colors.white : Theme.of(context).colorScheme.onSurface;
    final Color mutedColor = hasPhoto || isDark
        ? Colors.white.withValues(alpha: 0.72)
        : Theme.of(context).colorScheme.secondary;

    return Stack(
      fit: StackFit.expand,
      children: [
        if (hasPhoto) _buildBackdropLayer(isActive: isActive, size: 'w780', dimAlpha: 0.28),
        Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.bottomLeft,
              end: Alignment.topRight,
              colors: hasPhoto
                  ? [
                      const Color(0xFF09090C).withValues(alpha: 0.96),
                      const Color(0xFF09090C).withValues(alpha: 0.70),
                      const Color(0xFF09090C).withValues(alpha: 0.16),
                    ]
                  : [
                      isDark ? const Color(0xFF111114) : const Color(0xFFEBEBF0),
                      isDark ? const Color(0xFF1A1A1F) : const Color(0xFFF7F7FA),
                    ],
              stops: hasPhoto ? const [0.0, 0.58, 1.0] : const [0.0, 1.0],
            ),
          ),
        ),
        if (isImdbTop250) ...[
          Positioned(
            left: 14,
            top: 12,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: const Color(0xFFF5C518),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                'IMDb 250',
                style: GoogleFonts.inter(
                  fontSize: 10,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0.5,
                  color: Colors.black,
                ),
              ),
            ),
          ),
          if (posters.isNotEmpty)
            Positioned(
              right: 12,
              top: 12,
              child: _StackedMiniPosters(
                posters: posters.take(2).toList(),
                width: 36,
                height: 52,
              ),
            ),
        ] else if (kind == BrowseCollectionKind.genre && posters.isNotEmpty)
          Positioned(
            right: 12,
            top: 12,
            child: _StackedMiniPosters(
              posters: posters.take(2).toList(),
              width: 36,
              height: 52,
            ),
          )
        else if (watermarkText != null && watermarkText.isNotEmpty)
          Positioned(
            right: 13,
            top: 10,
            child: Text(
              watermarkText,
              maxLines: 1,
              style: GoogleFonts.outfit(
                fontSize: kind == BrowseCollectionKind.language ? 23 : 24,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.5,
                color: (hasPhoto || isDark ? Colors.white : Colors.black).withValues(
                  alpha: isActive ? 0.38 : 0.22,
                ),
              ),
            ),
          )
        else if (!hasPhoto)
          Positioned(
            right: 14,
            top: 14,
            child: Icon(
              widget.collection.icon,
              size: 22,
              color: (isDark ? Colors.white : Colors.black).withValues(
                alpha: isActive ? 0.5 : 0.25,
              ),
            ),
          ),
        Padding(
          padding: EdgeInsets.fromLTRB(
            15,
            14,
            ((kind == BrowseCollectionKind.genre || isImdbTop250) &&
                    posters.isNotEmpty)
                ? 72
                : 15,
            14,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Text(
                widget.collection.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.outfit(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.3,
                  color: textColor,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitleText,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.inter(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w500,
                  color: mutedColor,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _MiniPosterFrame extends StatelessWidget {
  final String posterPath;
  final double width;
  final double height;

  const _MiniPosterFrame({
    required this.posterPath,
    required this.width,
    required this.height,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: Colors.white.withValues(alpha: 0.25), width: 0.8),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.65),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(5),
        child: CachedNetworkImage(
          imageUrl: 'https://image.tmdb.org/t/p/w185$posterPath',
          fit: BoxFit.cover,
          errorWidget: (_, _, _) => Container(color: const Color(0xFF1F1F24)),
        ),
      ),
    );
  }
}

class _StackedMiniPosters extends StatelessWidget {
  final List<String> posters;
  final double width;
  final double height;

  const _StackedMiniPosters({
    required this.posters,
    required this.width,
    required this.height,
  });

  @override
  Widget build(BuildContext context) {
    if (posters.isEmpty) return const SizedBox.shrink();
    if (posters.length == 1) {
      return Transform.rotate(
        angle: 0.06,
        child: _MiniPosterFrame(
          posterPath: posters.first,
          width: width,
          height: height,
        ),
      );
    }
    return SizedBox(
      width: width + 18,
      height: height + 6,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: 0,
            top: 4,
            child: Transform.rotate(
              angle: -0.09,
              child: Opacity(
                opacity: 0.84,
                child: _MiniPosterFrame(
                  posterPath: posters[1],
                  width: width,
                  height: height,
                ),
              ),
            ),
          ),
          Positioned(
            right: 0,
            top: 0,
            child: Transform.rotate(
              angle: 0.07,
              child: _MiniPosterFrame(
                posterPath: posters[0],
                width: width,
                height: height,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

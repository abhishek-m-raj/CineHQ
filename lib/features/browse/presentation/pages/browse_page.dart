import 'package:cached_network_image/cached_network_image.dart';
import 'package:device/device.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/di/service_locator.dart';
import '../../../../core/widgets/media_type_switcher.dart';
import '../../../movies/domain/entities/genre.dart';
import '../../domain/entities/browse_catalog.dart';
import '../../domain/entities/browse_collection.dart';
import '../../domain/entities/browse_filter.dart';
import '../../domain/repositories/browse_repository.dart';
import '../utils/browse_artwork_cache.dart';
import '../widgets/browse_collection_card.dart';

class BrowsePage extends StatefulWidget {
  final BrowseMediaType initialMediaType;

  const BrowsePage({
    super.key,
    this.initialMediaType = BrowseMediaType.movies,
  });

  @override
  State<BrowsePage> createState() => _BrowsePageState();
}

class _BrowsePageState extends State<BrowsePage> {
  late BrowseMediaType _mediaType;
  late final BrowseArtworkCache _artworkCache;
  List<Genre> _movieGenres = BrowseCatalog.defaultMovieGenres;
  List<Genre> _tvGenres = BrowseCatalog.defaultTvGenres;

  BrowseCollectionConfig? _focusedCollection;

  @override
  void initState() {
    super.initState();
    _mediaType = widget.initialMediaType;
    _artworkCache = sl<BrowseArtworkCache>();
    _loadData(_mediaType);
  }

  Future<void> _loadData(BrowseMediaType mediaType) async {
    // Load genres and artwork concurrently in one wave so tests & initial paint settle fast.
    final genresFuture = _fetchGenres();
    final genres = mediaType == BrowseMediaType.movies ? _movieGenres : _tvGenres;
    final artworkFuture = _artworkCache.loadForMediaType(mediaType, genres: genres);

    final results = await Future.wait([genresFuture, artworkFuture]);
    if (!mounted) return;
    if (results.any((updated) => updated)) {
      setState(() {});
    }
  }

  Future<bool> _fetchGenres() async {
    try {
      final repo = sl<BrowseRepository>();
      final results = await Future.wait([
        repo.getGenres(BrowseMediaType.movies),
        repo.getGenres(BrowseMediaType.tvShows),
      ]);
      if (mounted) {
        _movieGenres = results[0];
        _tvGenres = results[1];
        return true;
      }
    } catch (_) {
      // Keeps curated default genres on failure.
    }
    return false;
  }

  void _openCollection(BrowseCollectionConfig collection) {
    context.push(collection.toRouteLocation());
  }

  List<BrowseCollectionConfig> _enrichAll(List<BrowseCollectionConfig> items) {
    return items.map((c) => _artworkCache.enrich(c, _mediaType)).toList();
  }

  void _onSwitchMediaType(bool moviesActive) {
    final nextType =
        moviesActive ? BrowseMediaType.movies : BrowseMediaType.tvShows;
    if (_mediaType == nextType) return;
    setState(() {
      _mediaType = nextType;
      _focusedCollection = null;
    });
    _loadData(nextType);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final screenWidth = MediaQuery.sizeOf(context).width;
    final isTvOrDesktop = Device.isTv || screenWidth > 900;
    final isMovies = _mediaType == BrowseMediaType.movies;

    final releases = _enrichAll(BrowseCollectionConfig.releaseCollections(_mediaType));
    final genres = _enrichAll(
      BrowseCollectionConfig.genreCollections(
        _mediaType,
        genres: isMovies ? _movieGenres : _tvGenres,
      ),
    );
    final languages = _enrichAll(BrowseCollectionConfig.languageCollections(_mediaType));
    final countries = _enrichAll(BrowseCollectionConfig.countryCollections(_mediaType));
    final eras = _enrichAll(BrowseCollectionConfig.eraAndRatingCollections(_mediaType));

    final spotlightCollection = _focusedCollection != null
        ? _artworkCache.enrich(_focusedCollection!, _mediaType)
        : (releases.isNotEmpty ? releases.first : null);

    final horizontalPad = isTvOrDesktop ? 28.0 : 16.0;

    return Scaffold(
      appBar: isTvOrDesktop ? null : _buildMobileAppBar(theme, isMovies),
      body: SafeArea(
        bottom: false,
        child: CustomScrollView(
          physics: const BouncingScrollPhysics(),
          slivers: [
            if (isTvOrDesktop)
              SliverToBoxAdapter(
                child: _BrowseSpotlightStage(
                  theme: theme,
                  isMovies: isMovies,
                  spotlight: spotlightCollection,
                  onSwitchMediaType: _onSwitchMediaType,
                ),
              ),
            SliverToBoxAdapter(child: SizedBox(height: isTvOrDesktop ? 16 : 12)),
            SliverToBoxAdapter(
              child: _BrowseShelfSection(
                theme: theme,
                title: 'RELEASES',
                collections: releases,
                style: BrowseCollectionCardStyle.hero,
                cardWidth: isTvOrDesktop ? 360 : 304,
                cardHeight: isTvOrDesktop ? 196 : 172,
                horizontalPad: horizontalPad,
                isDesktopHover: !Device.isTv && isTvOrDesktop,
                onTapCollection: _openCollection,
                onFocusCollection: (item) {
                  if (_focusedCollection?.id != item.id) {
                    setState(() => _focusedCollection = item);
                  }
                },
              ),
            ),
            const SliverToBoxAdapter(child: SizedBox(height: 30)),
            if (isTvOrDesktop)
              SliverToBoxAdapter(
                child: _BrowseShelfSection(
                  theme: theme,
                  title: 'GENRES',
                  collections: genres,
                  style: BrowseCollectionCardStyle.category,
                  cardWidth: 236,
                  cardHeight: 136,
                  horizontalPad: horizontalPad,
                  isDesktopHover: !Device.isTv,
                  onTapCollection: _openCollection,
                  onFocusCollection: (item) {
                    if (_focusedCollection?.id != item.id) {
                      setState(() => _focusedCollection = item);
                    }
                  },
                ),
              )
            else ...[
              SliverToBoxAdapter(
                child: _BrowseSectionHeader(
                  theme: theme,
                  title: 'GENRES',
                  horizontalPad: horizontalPad,
                ),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 12)),
              SliverPadding(
                padding: EdgeInsets.symmetric(horizontal: horizontalPad),
                sliver: SliverGrid(
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: screenWidth > 600 ? 3 : 2,
                    childAspectRatio: 1.48,
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 12,
                  ),
                  delegate: SliverChildBuilderDelegate(
                    (context, index) => BrowseCollectionCard(
                      collection: genres[index],
                      style: BrowseCollectionCardStyle.category,
                      onTap: () => _openCollection(genres[index]),
                    ),
                    childCount: genres.length,
                  ),
                ),
              ),
            ],
            const SliverToBoxAdapter(child: SizedBox(height: 30)),
            SliverToBoxAdapter(
              child: _BrowseShelfSection(
                theme: theme,
                title: 'LANGUAGES',
                collections: languages,
                style: BrowseCollectionCardStyle.category,
                cardWidth: isTvOrDesktop ? 228 : 196,
                cardHeight: isTvOrDesktop ? 130 : 114,
                horizontalPad: horizontalPad,
                isDesktopHover: !Device.isTv && isTvOrDesktop,
                onTapCollection: _openCollection,
                onFocusCollection: (item) {
                  if (_focusedCollection?.id != item.id) {
                    setState(() => _focusedCollection = item);
                  }
                },
              ),
            ),
            const SliverToBoxAdapter(child: SizedBox(height: 30)),
            SliverToBoxAdapter(
              child: _BrowseShelfSection(
                theme: theme,
                title: 'COUNTRIES',
                collections: countries,
                style: BrowseCollectionCardStyle.category,
                cardWidth: isTvOrDesktop ? 228 : 196,
                cardHeight: isTvOrDesktop ? 130 : 114,
                horizontalPad: horizontalPad,
                isDesktopHover: !Device.isTv && isTvOrDesktop,
                onTapCollection: _openCollection,
                onFocusCollection: (item) {
                  if (_focusedCollection?.id != item.id) {
                    setState(() => _focusedCollection = item);
                  }
                },
              ),
            ),
            const SliverToBoxAdapter(child: SizedBox(height: 30)),
            SliverToBoxAdapter(
              child: _BrowseShelfSection(
                theme: theme,
                title: 'ERAS & RATINGS',
                collections: eras,
                style: BrowseCollectionCardStyle.category,
                cardWidth: isTvOrDesktop ? 228 : 196,
                cardHeight: isTvOrDesktop ? 130 : 114,
                horizontalPad: horizontalPad,
                isDesktopHover: !Device.isTv && isTvOrDesktop,
                onTapCollection: _openCollection,
                onFocusCollection: (item) {
                  if (_focusedCollection?.id != item.id) {
                    setState(() => _focusedCollection = item);
                  }
                },
              ),
            ),
            const SliverToBoxAdapter(child: SizedBox(height: 44)),
          ],
        ),
      ),
    );
  }

  PreferredSizeWidget _buildMobileAppBar(ThemeData theme, bool isMovies) {
    return AppBar(
      titleSpacing: 16,
      title: Text(
        'EXPLORE',
        style: theme.textTheme.headlineLarge?.copyWith(
          fontWeight: FontWeight.w900,
          fontSize: 20,
          letterSpacing: 1.4,
        ),
      ),
      actions: [
        Padding(
          padding: const EdgeInsets.only(right: 16.0),
          child: MediaTypeSwitcher(
            isMoviesActive: isMovies,
            onChanged: _onSwitchMediaType,
          ),
        ),
      ],
    );
  }
}

class _BrowseSpotlightStage extends StatefulWidget {
  final ThemeData theme;
  final bool isMovies;
  final BrowseCollectionConfig? spotlight;
  final ValueChanged<bool> onSwitchMediaType;

  const _BrowseSpotlightStage({
    required this.theme,
    required this.isMovies,
    required this.spotlight,
    required this.onSwitchMediaType,
  });

  @override
  State<_BrowseSpotlightStage> createState() => _BrowseSpotlightStageState();
}

class _BrowseSpotlightStageState extends State<_BrowseSpotlightStage> {
  final FocusNode _switcherFocusNode = FocusNode(debugLabel: 'BrowseMediaSwitcher');

  @override
  void initState() {
    super.initState();
    _switcherFocusNode.addListener(_onSwitcherFocus);
  }

  void _onSwitcherFocus() {
    if (_switcherFocusNode.hasFocus && mounted) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _switcherFocusNode.hasFocus) {
          Scrollable.ensureVisible(
            context,
            alignment: 0.0,
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
          );
        }
      });
    }
  }

  @override
  void dispose() {
    _switcherFocusNode.removeListener(_onSwitcherFocus);
    _switcherFocusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = widget.theme;
    final scaffoldBg = theme.scaffoldBackgroundColor;
    final spotlight = widget.spotlight;
    final backdropPath = spotlight?.backdropPath;
    final hasBackdrop = backdropPath != null && backdropPath.isNotEmpty;
    final featuredPoster =
        spotlight?.previewPosters.isNotEmpty == true ? spotlight!.previewPosters.first : null;
    final screenHeight = MediaQuery.sizeOf(context).height;
    final stageHeight = screenHeight < 760 ? 204.0 : 232.0;

    final eyebrow = spotlight != null
        ? '${spotlight.kind.name.toUpperCase()}  •  ${widget.isMovies ? 'MOVIES' : 'SERIES'}'
        : (widget.isMovies ? 'MOVIES' : 'SERIES');

    final featuredLine = [
      if (spotlight?.featuredTitle != null) 'Featuring ${spotlight!.featuredTitle}',
      if (spotlight?.featuredYear != null) spotlight!.featuredYear!,
      if (spotlight?.featuredRating != null && spotlight!.featuredRating! > 0)
        '★ ${spotlight.featuredRating!.toStringAsFixed(1)}',
    ].join('  •  ');

    return Container(
      height: stageHeight,
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: scaffoldBg,
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Ambient backdrop crossfading smoothly as TV focus moves
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 320),
            child: hasBackdrop
                ? Align(
                    key: ValueKey<String>(backdropPath),
                    alignment: Alignment.centerRight,
                    child: FractionallySizedBox(
                      widthFactor: 0.72,
                      heightFactor: 1.0,
                      child: CachedNetworkImage(
                        imageUrl: 'https://image.tmdb.org/t/p/w1280$backdropPath',
                        fit: BoxFit.cover,
                        alignment: Alignment.center,
                        errorWidget: (_, _, _) => const SizedBox.shrink(),
                      ),
                    ),
                  )
                : const SizedBox.shrink(key: ValueKey('no_backdrop')),
          ),
          // Left-to-right gradient fade into scaffold background
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: [
                  scaffoldBg,
                  scaffoldBg.withValues(alpha: 0.94),
                  scaffoldBg.withValues(alpha: 0.48),
                  scaffoldBg.withValues(alpha: 0.12),
                ],
                stops: const [0.0, 0.34, 0.65, 1.0],
              ),
            ),
          ),
          // Bottom-to-top gradient fade so the stage melts seamlessly into shelves
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.bottomCenter,
                end: Alignment.topCenter,
                colors: [
                  scaffoldBg,
                  scaffoldBg.withValues(alpha: 0.55),
                  Colors.transparent,
                ],
                stops: const [0.0, 0.32, 0.78],
              ),
            ),
          ),
          // Foreground header & spotlight details
          Padding(
            padding: const EdgeInsets.fromLTRB(28, 16, 28, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FocusTraversalGroup(
                  child: Row(
                    children: [
                      Container(
                        width: 4,
                        height: 22,
                        decoration: BoxDecoration(
                          color: theme.colorScheme.primary,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        'EXPLORE',
                        style: theme.textTheme.headlineLarge?.copyWith(
                          fontWeight: FontWeight.w900,
                          fontSize: 22,
                          letterSpacing: 1.4,
                        ),
                      ),
                      const Spacer(),
                      MediaTypeSwitcher(
                        focusNode: _switcherFocusNode,
                        isMoviesActive: widget.isMovies,
                        onChanged: widget.onSwitchMediaType,
                      ),
                    ],
                  ),
                ),
                const Spacer(),
                if (spotlight != null)
                  ExcludeFocus(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 220),
                            layoutBuilder: (currentChild, previousChildren) {
                              return Stack(
                                alignment: Alignment.bottomLeft,
                                children: [
                                  ...previousChildren,
                                  ?currentChild,
                                ],
                              );
                            },
                            child: Column(
                              key: ValueKey<String>(
                                '${spotlight.id}_${spotlight.featuredTitle ?? ''}',
                              ),
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  eyebrow,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: GoogleFonts.inter(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 1.5,
                                    color: theme.colorScheme.secondary,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  spotlight.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: GoogleFonts.outfit(
                                    fontSize: 28,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.6,
                                    height: 1.1,
                                    color: theme.colorScheme.onSurface,
                                  ),
                                ),
                                const SizedBox(height: 5),
                                Text(
                                  featuredLine.isNotEmpty
                                      ? featuredLine
                                      : spotlight.subtitle,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: GoogleFonts.inter(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: theme.colorScheme.onSurface.withValues(alpha: 0.88),
                                  ),
                                ),
                                if (spotlight.featuredOverview != null &&
                                    spotlight.featuredOverview!.isNotEmpty) ...[
                                  const SizedBox(height: 4),
                                  ConstrainedBox(
                                    constraints: const BoxConstraints(maxWidth: 520),
                                    child: Text(
                                      spotlight.featuredOverview!,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: GoogleFonts.inter(
                                        fontSize: 12,
                                        height: 1.35,
                                        color: theme.colorScheme.secondary,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                        if (featuredPoster != null) ...[
                          const SizedBox(width: 24),
                          Container(
                            width: 74,
                            height: 110,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.22),
                                width: 1,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.55),
                                  blurRadius: 16,
                                  offset: const Offset(0, 6),
                                ),
                              ],
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(7),
                              child: CachedNetworkImage(
                                imageUrl: 'https://image.tmdb.org/t/p/w342$featuredPoster',
                                fit: BoxFit.cover,
                                errorWidget: (_, _, _) => const SizedBox.shrink(),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _BrowseSectionHeader extends StatelessWidget {
  final ThemeData theme;
  final String title;
  final double horizontalPad;

  const _BrowseSectionHeader({
    required this.theme,
    required this.title,
    required this.horizontalPad,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: horizontalPad),
      child: Row(
        children: [
          Container(
            width: 4,
            height: 15,
            decoration: BoxDecoration(
              color: theme.colorScheme.primary,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            title,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w900,
              fontSize: 12.5,
              letterSpacing: 1.3,
            ),
          ),
        ],
      ),
    );
  }
}

class _BrowseShelfSection extends StatefulWidget {
  final ThemeData theme;
  final String title;
  final List<BrowseCollectionConfig> collections;
  final BrowseCollectionCardStyle style;
  final double cardWidth;
  final double cardHeight;
  final double horizontalPad;
  final bool isDesktopHover;
  final ValueChanged<BrowseCollectionConfig> onTapCollection;
  final ValueChanged<BrowseCollectionConfig>? onFocusCollection;

  const _BrowseShelfSection({
    required this.theme,
    required this.title,
    required this.collections,
    required this.style,
    required this.cardWidth,
    required this.cardHeight,
    required this.horizontalPad,
    required this.isDesktopHover,
    required this.onTapCollection,
    this.onFocusCollection,
  });

  @override
  State<_BrowseShelfSection> createState() => _BrowseShelfSectionState();
}

class _BrowseShelfSectionState extends State<_BrowseShelfSection> {
  final ScrollController _scrollController = ScrollController();
  bool _hoveringShelf = false;

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollBy(double delta) {
    if (!_scrollController.hasClients) return;
    final pos = _scrollController.position;
    final target = (pos.pixels + delta).clamp(0.0, pos.maxScrollExtent);
    _scrollController.animateTo(
      target,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Builder(
      builder: (shelfContext) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _BrowseSectionHeader(
              theme: widget.theme,
              title: widget.title,
              horizontalPad: widget.horizontalPad,
            ),
            const SizedBox(height: 12),
            MouseRegion(
              onEnter: widget.isDesktopHover
                  ? (_) => setState(() => _hoveringShelf = true)
                  : null,
              onExit: widget.isDesktopHover
                  ? (_) => setState(() => _hoveringShelf = false)
                  : null,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  FocusTraversalGroup(
                    child: SizedBox(
                      height: widget.cardHeight,
                      child: ListView.separated(
                        controller: _scrollController,
                        scrollDirection: Axis.horizontal,
                        clipBehavior: Clip.none,
                        padding: EdgeInsets.symmetric(horizontal: widget.horizontalPad),
                        physics: const BouncingScrollPhysics(),
                        itemCount: widget.collections.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 12),
                        itemBuilder: (context, index) {
                          final item = widget.collections[index];
                          return SizedBox(
                            width: widget.cardWidth,
                            child: BrowseCollectionCard(
                              collection: item,
                              style: widget.style,
                              shelfContext: shelfContext,
                              onFocused: () => widget.onFocusCollection?.call(item),
                              onTap: () => widget.onTapCollection(item),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  if (widget.isDesktopHover && _hoveringShelf) ...[
                    Positioned(
                      left: 6,
                      child: ExcludeFocus(
                        child: _ShelfArrowButton(
                          icon: Icons.chevron_left_rounded,
                          onTap: () => _scrollBy(-(widget.cardWidth * 2.2)),
                        ),
                      ),
                    ),
                    Positioned(
                      right: 6,
                      child: ExcludeFocus(
                        child: _ShelfArrowButton(
                          icon: Icons.chevron_right_rounded,
                          onTap: () => _scrollBy(widget.cardWidth * 2.2),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _ShelfArrowButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;

  const _ShelfArrowButton({
    required this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.black.withValues(alpha: 0.72),
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white.withValues(alpha: 0.24)),
          ),
          child: Icon(icon, color: Colors.white, size: 22),
        ),
      ),
    );
  }
}

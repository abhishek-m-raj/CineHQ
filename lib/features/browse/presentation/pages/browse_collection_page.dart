import 'package:cached_network_image/cached_network_image.dart';
import 'package:device/device.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/di/service_locator.dart';
import '../../../../core/storage/local_storage.dart';
import '../../../../core/widgets/focusable_glass_icon_button.dart';
import '../../../../core/widgets/media_type_switcher.dart';
import '../../../../core/widgets/shimmer_loading.dart';
import '../../../movies/domain/entities/movie.dart';
import '../../../movies/presentation/widgets/movie_card.dart';
import '../../../tv_shows/domain/entities/tv_show.dart';
import '../../../tv_shows/presentation/widgets/tv_show_card.dart';
import '../../domain/entities/browse_catalog.dart';
import '../../domain/entities/browse_collection.dart';
import '../../domain/entities/browse_filter.dart';
import '../cubits/browse_cubit.dart';
import '../cubits/browse_state.dart';
import '../widgets/browse_tv_preview_bar.dart';

class _CollectionTab {
  final String label;
  final BrowsePreset preset;
  final BrowseSortBy sortBy;

  const _CollectionTab({
    required this.label,
    required this.preset,
    required this.sortBy,
  });
}

class BrowseCollectionPage extends StatefulWidget {
  final BrowseCollectionConfig collection;

  const BrowseCollectionPage({
    super.key,
    required this.collection,
  });

  @override
  State<BrowseCollectionPage> createState() => _BrowseCollectionPageState();
}

class _BrowseCollectionPageState extends State<BrowseCollectionPage> {
  late final BrowseCubit _cubit;
  late final LocalStorage _localStorage;
  final ScrollController _scrollController = ScrollController();
  final FocusNode _firstGridFocusNode =
      FocusNode(debugLabel: 'browseFirstGridItem');
  final FocusNode _filterButtonFocusNode =
      FocusNode(debugLabel: 'browseFilterBtn');
  final List<FocusNode> _tabFocusNodes = [];
  int _selectedTabIndex = 0;
  int? _focusedItemIndex;
  bool _showBackToTop = false;
  bool _didInitialTvFocus = false;
  List<String> _favoriteRegions = const [];
  List<String> _favoriteLanguages = const [];

  @override
  void initState() {
    super.initState();
    _cubit = sl<BrowseCubit>();
    _localStorage = sl<LocalStorage>();
    _favoriteRegions = _localStorage.getFavoriteRegions();
    _favoriteLanguages = _localStorage.getFavoriteLanguages();
    final tabs = _tabsFor(widget.collection.baseFilter.mediaType);
    if (widget.collection.allowReleaseTabs) {
      if (widget.collection.baseFilter.preset == BrowsePreset.ott) {
        _selectedTabIndex = tabs.indexWhere((t) => t.preset == BrowsePreset.ott);
      } else if (widget.collection.baseFilter.preset == BrowsePreset.topRated) {
        _selectedTabIndex =
            tabs.indexWhere((t) => t.preset == BrowsePreset.topRated);
      }
      if (_selectedTabIndex < 0) _selectedTabIndex = 0;
    } else if (widget.collection.baseFilter.sortBy == BrowseSortBy.voteAverageDesc) {
      final topRatedIdx =
          tabs.indexWhere((t) => t.sortBy == BrowseSortBy.voteAverageDesc);
      if (topRatedIdx >= 0) _selectedTabIndex = topRatedIdx;
    }
    _cubit.init(initialFilter: widget.collection.baseFilter);
    _scrollController.addListener(_onScroll);
  }

  FocusNode _tabFocusNodeAt(int index) {
    while (_tabFocusNodes.length <= index) {
      _tabFocusNodes.add(
        FocusNode(debugLabel: 'browseTab_${_tabFocusNodes.length}'),
      );
    }
    return _tabFocusNodes[index];
  }

  void _focusSelectedTab() {
    if (!mounted || _tabFocusNodes.isEmpty) return;
    final idx = _selectedTabIndex.clamp(0, _tabFocusNodes.length - 1);
    final node = _tabFocusNodes[idx];
    if (node.context != null && node.canRequestFocus) {
      node.requestFocus();
    }
  }

  void _focusFirstGridItem() {
    if (!mounted) return;
    if (_firstGridFocusNode.context != null &&
        _firstGridFocusNode.canRequestFocus) {
      _firstGridFocusNode.requestFocus();
    }
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _firstGridFocusNode.dispose();
    _filterButtonFocusNode.dispose();
    for (final node in _tabFocusNodes) {
      node.dispose();
    }
    _cubit.close();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final pos = _scrollController.position;
    final shouldShowTop = pos.pixels > 420;
    if (shouldShowTop != _showBackToTop) {
      setState(() => _showBackToTop = shouldShowTop);
    }
    if (pos.pixels >= pos.maxScrollExtent - 450) {
      _cubit.loadMore();
    }
  }

  void _scrollToTop() {
    if (_scrollController.hasClients) {
      _scrollController.animateTo(
        0,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
      );
    }
    if (_focusedItemIndex != null) {
      setState(() => _focusedItemIndex = null);
    }
  }

  List<_CollectionTab> _tabsFor(BrowseMediaType mediaType) {
    final base = widget.collection.baseFilter;
    if (widget.collection.allowReleaseTabs) {
      return [
        const _CollectionTab(
          label: 'Popular',
          preset: BrowsePreset.explore,
          sortBy: BrowseSortBy.popularityDesc,
        ),
        const _CollectionTab(
          label: 'OTT Releases',
          preset: BrowsePreset.ott,
          sortBy: BrowseSortBy.popularityDesc,
        ),
        _CollectionTab(
          label: mediaType == BrowseMediaType.movies ? 'In Theaters' : 'On Air',
          preset: BrowsePreset.current,
          sortBy: BrowseSortBy.popularityDesc,
        ),
        const _CollectionTab(
          label: 'Top Rated',
          preset: BrowsePreset.topRated,
          sortBy: BrowseSortBy.voteAverageDesc,
        ),
        const _CollectionTab(
          label: 'Newest',
          preset: BrowsePreset.explore,
          sortBy: BrowseSortBy.releaseDateDesc,
        ),
      ];
    }

    return [
      _CollectionTab(
        label: 'Popular',
        preset: base.preset,
        sortBy: BrowseSortBy.popularityDesc,
      ),
      _CollectionTab(
        label: 'Top Rated',
        preset: base.preset,
        sortBy: BrowseSortBy.voteAverageDesc,
      ),
      _CollectionTab(
        label: 'Newest',
        preset: base.preset,
        sortBy: BrowseSortBy.releaseDateDesc,
      ),
      _CollectionTab(
        label: 'Most Voted',
        preset: base.preset,
        sortBy: BrowseSortBy.voteCountDesc,
      ),
      if (mediaType == BrowseMediaType.movies &&
          base.preset != BrowsePreset.upcoming &&
          base.preset != BrowsePreset.ott)
        _CollectionTab(
          label: 'Box Office',
          preset: base.preset,
          sortBy: BrowseSortBy.revenueDesc,
        ),
    ];
  }

  List<int> _mapGenreIds(List<int> ids, BrowseMediaType targetType) {
    if (ids.isEmpty) return const [];
    const movieToTv = <int, int>{
      28: 10759,
      12: 10759,
      878: 10765,
      14: 10765,
      10752: 10768,
    };
    const tvToMovie = <int, int>{
      10759: 28,
      10765: 878,
      10768: 10752,
    };
    const shared = <int>{16, 35, 80, 99, 18, 10751, 9648, 37};

    final mapped = <int>[];
    for (final id in ids) {
      if (targetType == BrowseMediaType.tvShows) {
        if (shared.contains(id) || id >= 10759) {
          mapped.add(id);
        } else if (movieToTv.containsKey(id)) {
          mapped.add(movieToTv[id]!);
        }
      } else {
        if (shared.contains(id) || id < 10759) {
          mapped.add(id);
        } else if (tvToMovie.containsKey(id)) {
          mapped.add(tvToMovie[id]!);
        }
      }
    }
    return mapped;
  }

  void _onSelectTab(int index, BrowseState state) {
    final tabs = _tabsFor(state.filter.mediaType);
    if (index < 0 || index >= tabs.length) return;
    setState(() => _selectedTabIndex = index);
    final tab = tabs[index];
    _cubit.applyFilter(
      state.filter.copyWith(
        preset: tab.preset,
        sortBy: tab.sortBy,
      ),
      forceReload: true,
    );
    _scrollToTop();
  }

  void _onSwitchMediaType(bool moviesActive, BrowseState state) {
    final nextType =
        moviesActive ? BrowseMediaType.movies : BrowseMediaType.tvShows;
    if (state.filter.mediaType == nextType) return;
    final nextTabs = _tabsFor(nextType);
    final safeIndex = _selectedTabIndex.clamp(0, nextTabs.length - 1);
    setState(() => _selectedTabIndex = safeIndex);

    final mappedGenres = widget.collection.kind == BrowseCollectionKind.genre
        ? _mapGenreIds(widget.collection.baseFilter.genreIds, nextType)
        : state.filter.genreIds;

    final activeTab = nextTabs[safeIndex];
    _cubit.applyFilter(
      state.filter.copyWith(
        mediaType: nextType,
        genreIds: mappedGenres,
        preset: activeTab.preset,
        sortBy: activeTab.sortBy,
      ),
      forceReload: true,
    );
    _scrollToTop();
  }

  Movie? _previewMovieFor(BrowseState state) {
    if (state.filter.mediaType != BrowseMediaType.movies) return null;
    final idx = _focusedItemIndex;
    if (idx != null && idx >= 0 && idx < state.movies.length) {
      return state.movies[idx];
    }
    return state.movies.firstOrNull;
  }

  TVShow? _previewTVShowFor(BrowseState state) {
    if (state.filter.mediaType != BrowseMediaType.tvShows) return null;
    final idx = _focusedItemIndex;
    if (idx != null && idx >= 0 && idx < state.tvShows.length) {
      return state.tvShows[idx];
    }
    return state.tvShows.firstOrNull;
  }

  String? _headerBackdropFor(BrowseState state) {
    if (widget.collection.backdropPath != null &&
        widget.collection.backdropPath!.isNotEmpty) {
      return widget.collection.backdropPath;
    }
    if (state.filter.mediaType == BrowseMediaType.movies) {
      return state.movies
          .where((m) => m.backdropPath != null && m.backdropPath!.isNotEmpty)
          .firstOrNull
          ?.backdropPath;
    }
    return state.tvShows
        .where((s) => s.backdropPath != null && s.backdropPath!.isNotEmpty)
        .firstOrNull
        ?.backdropPath;
  }

  int _extraFilterCount(BrowseFilter current) {
    final base = widget.collection.baseFilter;
    var count = 0;
    if (current.genreIds.length != base.genreIds.length ||
        !current.genreIds.every(base.genreIds.contains)) {
      count++;
    }
    if (current.minRating != base.minRating) count++;
    if (current.yearRangeId != base.yearRangeId) count++;
    if (current.countryCode != base.countryCode) count++;
    if (current.languageCode != base.languageCode) count++;
    return count;
  }

  Future<void> _openRefineDialog(BrowseState state) async {
    final result = await showDialog<BrowseFilter>(
      context: context,
      builder: (ctx) => _RefineCollectionDialog(
        currentFilter: state.filter,
        baseFilter: widget.collection.baseFilter,
        genres: state.activeGenres,
        favoriteRegions: _favoriteRegions,
        favoriteLanguages: _favoriteLanguages,
      ),
    );
    if (result != null && mounted) {
      await _cubit.applyFilter(result, forceReload: true);
      _scrollToTop();
    }
  }

  Future<void> _toggleReleaseRegion(String code, BrowseState state) async {
    final next = state.filter.countryCode == code ? null : code;
    await _cubit.applyFilter(
      next == null
          ? state.filter.copyWith(clearCountry: true)
          : state.filter.copyWith(countryCode: next),
      forceReload: true,
    );
    _scrollToTop();
  }

  Future<void> _toggleReleaseLanguage(String code, BrowseState state) async {
    final next = state.filter.languageCode == code ? null : code;
    await _cubit.applyFilter(
      next == null
          ? state.filter.copyWith(clearLanguage: true)
          : state.filter.copyWith(languageCode: next),
      forceReload: true,
    );
    _scrollToTop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final screenWidth = MediaQuery.sizeOf(context).width;
    final isTvOrDesktop = Device.isTv || screenWidth > 900;

    return BlocBuilder<BrowseCubit, BrowseState>(
      bloc: _cubit,
      builder: (context, state) {
        final isMovies = state.filter.mediaType == BrowseMediaType.movies;
        final tabs = _tabsFor(state.filter.mediaType);
        final accent = theme.colorScheme.primary;
        final backdrop = _headerBackdropFor(state);

        return Scaffold(
          floatingActionButton: (!Device.isTv && _showBackToTop)
              ? FloatingActionButton.small(
                  onPressed: _scrollToTop,
                  backgroundColor: theme.colorScheme.surfaceContainerHighest,
                  foregroundColor: theme.colorScheme.onSurface,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                    side: BorderSide(color: theme.colorScheme.outline),
                  ),
                  child: const Icon(Icons.arrow_upward_rounded, size: 18),
                )
              : null,
          body: SafeArea(
            bottom: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildAtmosphericHeaderAndTabs(
                  theme: theme,
                  state: state,
                  tabs: tabs,
                  isMovies: isMovies,
                  isTvOrDesktop: isTvOrDesktop,
                  accent: accent,
                  backdropPath: backdrop,
                ),
                if (state.isLoading && !state.isEmpty)
                  LinearProgressIndicator(
                    minHeight: 2,
                    color: theme.colorScheme.primary,
                    backgroundColor: Colors.transparent,
                  )
                else
                  const SizedBox(height: 2),
                if (_extraFilterCount(state.filter) > 0)
                  _buildActiveFilterPills(theme, state, isTvOrDesktop),
                if (isTvOrDesktop) ...[
                  const SizedBox(height: 10),
                  BrowseTVPreviewBar(
                    filter: state.filter,
                    genres: state.activeGenres,
                    focusedMovie: _previewMovieFor(state),
                    focusedTVShow: _previewTVShowFor(state),
                    totalResults: state.totalResults,
                    isFocusedSelection: _focusedItemIndex != null,
                  ),
                ],
                const SizedBox(height: 6),
                Expanded(
                  child: _buildResultsArea(theme, state, isTvOrDesktop),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildAtmosphericHeaderAndTabs({
    required ThemeData theme,
    required BrowseState state,
    required List<_CollectionTab> tabs,
    required bool isMovies,
    required bool isTvOrDesktop,
    required Color accent,
    required String? backdropPath,
  }) {
    final hasBackdrop = backdropPath != null && backdropPath.isNotEmpty;
    final scaffoldBg = theme.scaffoldBackgroundColor;

    return Stack(
      children: [
        Positioned.fill(
          key: const ValueKey('header_backdrop'),
          child: hasBackdrop
              ? Stack(
                  fit: StackFit.expand,
                  children: [
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 350),
                      child: Opacity(
                        key: ValueKey<String>(backdropPath),
                        opacity: 0.36,
                        child: CachedNetworkImage(
                          imageUrl:
                              'https://image.tmdb.org/t/p/w1280$backdropPath',
                          fit: BoxFit.cover,
                          width: double.infinity,
                          height: double.infinity,
                          errorWidget: (_, _, _) => const SizedBox.shrink(),
                        ),
                      ),
                    ),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            scaffoldBg.withValues(alpha: 0.50),
                            scaffoldBg.withValues(alpha: 0.86),
                            scaffoldBg,
                          ],
                          stops: const [0.0, 0.56, 1.0],
                        ),
                      ),
                    ),
                  ],
                )
              : const SizedBox.shrink(),
        ),
        Column(
          key: const ValueKey('header_and_tabs_col'),
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildHeader(theme, state, isMovies, isTvOrDesktop),
            _buildTabBar(theme, state, tabs, isTvOrDesktop, accent),
          ],
        ),
      ],
    );
  }

  Widget _buildHeader(
    ThemeData theme,
    BrowseState state,
    bool isMovies,
    bool isTvOrDesktop,
  ) {
    final pad = isTvOrDesktop ? 24.0 : 16.0;
    final isImdbTop250 = widget.collection.id == 'imdb_top_250';
    final nativeScript = widget.collection.nativeLabel;

    return FocusTraversalGroup(
      child: Padding(
        padding: EdgeInsets.fromLTRB(pad, isTvOrDesktop ? 16 : 14, pad, 12),
        child: Row(
          children: [
            FocusableGlassIconButton(
              theme: theme,
              icon: Icons.arrow_back_rounded,
              onPressed: () => context.pop(),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (isImdbTop250) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF5C518),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        'IMDb 250',
                        style: GoogleFonts.inter(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.5,
                          color: Colors.black,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                  ],
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Flexible(
                        child: Text(
                          widget.collection.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.outfit(
                            fontSize: isTvOrDesktop ? 26 : 21,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.5,
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                      ),
                      if (nativeScript != null &&
                          nativeScript.isNotEmpty &&
                          nativeScript != widget.collection.title) ...[
                        const SizedBox(width: 10),
                        Text(
                          nativeScript,
                          maxLines: 1,
                          style: GoogleFonts.outfit(
                            fontSize: isTvOrDesktop ? 17 : 15,
                            fontWeight: FontWeight.w700,
                            color: theme.colorScheme.secondary.withValues(alpha: 0.8),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            MediaTypeSwitcher(
              isMoviesActive: isMovies,
              onChanged: (moviesActive) =>
                  _onSwitchMediaType(moviesActive, state),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActiveFilterPills(
    ThemeData theme,
    BrowseState state,
    bool isTvOrDesktop,
  ) {
    final base = widget.collection.baseFilter;
    final current = state.filter;
    final pad = isTvOrDesktop ? 24.0 : 16.0;
    final genreMap = {for (final g in state.activeGenres) g.id: g.name};

    final pills = <Widget>[];
    if (current.genreIds.length != base.genreIds.length ||
        !current.genreIds.every(base.genreIds.contains)) {
      for (final gid in current.genreIds) {
        if (base.genreIds.contains(gid)) continue;
        final name = genreMap[gid];
        if (name == null) continue;
        pills.add(
          _RemovableFilterPill(
            label: name,
            onRemove: () {
              final next = List<int>.from(current.genreIds)..remove(gid);
              _cubit.applyFilter(current.copyWith(genreIds: next), forceReload: true);
            },
          ),
        );
      }
    }
    if (current.minRating != base.minRating && current.minRating != null) {
      pills.add(
        _RemovableFilterPill(
          label: '★ ${current.minRating!.toStringAsFixed(1)}+',
          onRemove: () => _cubit.applyFilter(
            current.copyWith(minRating: base.minRating, clearMinRating: base.minRating == null),
            forceReload: true,
          ),
        ),
      );
    }
    if (current.yearRangeId != base.yearRangeId && current.yearRangeId != null) {
      final yr = BrowseCatalog.yearRangeById(current.yearRangeId);
      pills.add(
        _RemovableFilterPill(
          label: yr?.label ?? current.yearRangeId!,
          onRemove: () => _cubit.applyFilter(
            current.copyWith(yearRangeId: base.yearRangeId, clearYearRange: base.yearRangeId == null),
            forceReload: true,
          ),
        ),
      );
    }
    if (current.countryCode != base.countryCode && current.countryCode != null) {
      pills.add(
        _RemovableFilterPill(
          label: BrowseCatalog.countryLabel(current.countryCode) ?? current.countryCode!,
          onRemove: () => _cubit.applyFilter(
            current.copyWith(countryCode: base.countryCode, clearCountry: base.countryCode == null),
            forceReload: true,
          ),
        ),
      );
    }
    if (current.languageCode != base.languageCode && current.languageCode != null) {
      pills.add(
        _RemovableFilterPill(
          label: BrowseCatalog.languageLabel(current.languageCode) ?? current.languageCode!,
          onRemove: () => _cubit.applyFilter(
            current.copyWith(languageCode: base.languageCode, clearLanguage: base.languageCode == null),
            forceReload: true,
          ),
        ),
      );
    }

    if (pills.isEmpty) return const SizedBox.shrink();

    return SizedBox(
      height: 36,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.fromLTRB(pad, 6, pad, 0),
        itemCount: pills.length + 1,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          if (index == pills.length) {
            return _RemovableFilterPill(
              label: 'Clear all',
              isReset: true,
              onRemove: () {
                setState(() => _selectedTabIndex = 0);
                _cubit.applyFilter(base, forceReload: true);
              },
            );
          }
          return pills[index];
        },
      ),
    );
  }

  Widget _buildTabBar(
    ThemeData theme,
    BrowseState state,
    List<_CollectionTab> tabs,
    bool isTvOrDesktop,
    Color accent,
  ) {
    final pad = isTvOrDesktop ? 24.0 : 16.0;
    final extraFilters = _extraFilterCount(state.filter);
    final showRegions =
        widget.collection.kind != BrowseCollectionKind.country &&
        _favoriteRegions.isNotEmpty;
    final showLanguages =
        widget.collection.kind != BrowseCollectionKind.language &&
        _favoriteLanguages.isNotEmpty;
    final regions = showRegions ? _favoriteRegions : const <String>[];
    final languages = showLanguages ? _favoriteLanguages : const <String>[];
    final hasFavTabs = regions.isNotEmpty || languages.isNotEmpty;
    final totalTabCount = tabs.length + regions.length + languages.length;

    VoidCallback? moveLeftFor(int tabIndex) {
      if (!Device.isTv) return null;
      return () {
        if (tabIndex > 0) {
          _tabFocusNodeAt(tabIndex - 1).requestFocus();
        }
      };
    }

    VoidCallback? moveRightFor(int tabIndex) {
      if (!Device.isTv) return null;
      return () {
        if (tabIndex + 1 < totalTabCount) {
          _tabFocusNodeAt(tabIndex + 1).requestFocus();
        } else {
          _filterButtonFocusNode.requestFocus();
        }
      };
    }

    return Container(
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: theme.colorScheme.outline.withValues(alpha: 0.6),
          ),
        ),
      ),
      child: FocusTraversalGroup(
        child: SizedBox(
          height: 46,
          child: Row(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: EdgeInsets.only(left: pad, right: 10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      for (var i = 0; i < tabs.length; i++) ...[
                        if (i > 0) const SizedBox(width: 20),
                        _EditorialTab(
                          label: tabs[i].label,
                          isSelected: _selectedTabIndex == i,
                          accentColor: accent,
                          focusNode: _tabFocusNodeAt(i),
                          onMoveLeft: moveLeftFor(i),
                          onMoveRight: moveRightFor(i),
                          onMoveDown: Device.isTv ? _focusFirstGridItem : null,
                          onTap: () => _onSelectTab(i, state),
                        ),
                      ],
                      if (hasFavTabs) ...[
                        Container(
                          width: 1,
                          height: 18,
                          margin: const EdgeInsets.symmetric(horizontal: 16),
                          color:
                              theme.colorScheme.outline.withValues(alpha: 0.8),
                        ),
                        for (var j = 0; j < regions.length; j++) ...[
                          if (j > 0) const SizedBox(width: 18),
                          _EditorialTab(
                            label:
                                BrowseCatalog.countryLabel(regions[j]) ??
                                regions[j],
                            icon: Icons.public_rounded,
                            isSelected: state.filter.countryCode == regions[j],
                            accentColor: accent,
                            focusNode: _tabFocusNodeAt(tabs.length + j),
                            onMoveLeft: moveLeftFor(tabs.length + j),
                            onMoveRight: moveRightFor(tabs.length + j),
                            onMoveDown: Device.isTv ? _focusFirstGridItem : null,
                            onTap: () =>
                                _toggleReleaseRegion(regions[j], state),
                          ),
                        ],
                        if (regions.isNotEmpty && languages.isNotEmpty)
                          const SizedBox(width: 18),
                        for (var k = 0; k < languages.length; k++) ...[
                          if (k > 0) const SizedBox(width: 18),
                          _EditorialTab(
                            label:
                                BrowseCatalog.languageLabel(languages[k]) ??
                                languages[k],
                            icon: Icons.translate_rounded,
                            isSelected:
                                state.filter.languageCode == languages[k],
                            accentColor: accent,
                            focusNode: _tabFocusNodeAt(
                              tabs.length + regions.length + k,
                            ),
                            onMoveLeft: moveLeftFor(
                              tabs.length + regions.length + k,
                            ),
                            onMoveRight: moveRightFor(
                              tabs.length + regions.length + k,
                            ),
                            onMoveDown: Device.isTv ? _focusFirstGridItem : null,
                            onTap: () =>
                                _toggleReleaseLanguage(languages[k], state),
                          ),
                        ],
                      ],
                    ],
                  ),
                ),
              ),
              Padding(
                padding: EdgeInsets.only(right: pad, left: 6),
                child: _FilterTriggerButton(
                  activeCount: extraFilters,
                  compact: !isTvOrDesktop,
                  focusNode: _filterButtonFocusNode,
                  onMoveLeft: Device.isTv && totalTabCount > 0
                      ? () => _tabFocusNodeAt(totalTabCount - 1).requestFocus()
                      : null,
                  onMoveDown: Device.isTv ? _focusFirstGridItem : null,
                  onTap: () => _openRefineDialog(state),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildResultsArea(
    ThemeData theme,
    BrowseState state,
    bool isTvOrDesktop,
  ) {
    if (state.isLoading && state.isEmpty) {
      return _buildGridSkeleton(theme, isTvOrDesktop);
    }

    if (state.errorMessage != null && state.isEmpty) {
      return _buildMessageState(
        theme: theme,
        icon: Icons.error_outline_rounded,
        title: 'FAILED TO LOAD COLLECTION',
        subtitle: state.errorMessage!,
        actionLabel: 'RETRY',
        onAction: _cubit.refresh,
      );
    }

    if (state.hasLoadedOnce && state.isEmpty) {
      final oppositeLabel =
          state.filter.mediaType == BrowseMediaType.movies ? 'SERIES' : 'MOVIES';
      return _buildMessageState(
        theme: theme,
        icon: Icons.movie_filter_outlined,
        title: 'NO TITLES IN THIS VIEW',
        subtitle:
            'Try switching to $oppositeLabel, adjusting your active filters, or selecting another tab.',
        actionLabel: 'RESET VIEW',
        onAction: () {
          setState(() => _selectedTabIndex = 0);
          _cubit.applyFilter(widget.collection.baseFilter, forceReload: true);
        },
        secondaryActionLabel: 'TRY $oppositeLabel',
        onSecondaryAction: () => _onSwitchMediaType(
          state.filter.mediaType != BrowseMediaType.movies,
          state,
        ),
      );
    }

    final isMovies = state.filter.mediaType == BrowseMediaType.movies;
    final count = state.itemCount;
    final pad = isTvOrDesktop ? 24.0 : 16.0;
    final isRanked = widget.collection.id == 'imdb_top_250' &&
        state.filter.sortBy == BrowseSortBy.voteAverageDesc;

    if (Device.isTv && !_didInitialTvFocus && count > 0) {
      _didInitialTvFocus = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final alreadyFocusedInChrome =
            _tabFocusNodes.any((n) => n.hasFocus) ||
                _filterButtonFocusNode.hasFocus;
        if (!alreadyFocusedInChrome &&
            _firstGridFocusNode.context != null &&
            _firstGridFocusNode.canRequestFocus) {
          _firstGridFocusNode.requestFocus();
        }
      });
    }

    final maxCrossAxisExtent = isTvOrDesktop ? 182.0 : 156.0;
    final crossAxisSpacing = isTvOrDesktop ? 16.0 : 12.0;

    return FocusTraversalGroup(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final gridWidth =
              (constraints.maxWidth - (pad * 2)).clamp(1.0, 10000.0);
          final crossAxisCount = ((gridWidth + crossAxisSpacing) /
                  (maxCrossAxisExtent + crossAxisSpacing))
              .ceil()
              .clamp(1, 99);

          return AnimatedOpacity(
            opacity: state.isLoading ? 0.45 : 1.0,
            duration: const Duration(milliseconds: 180),
            child: RefreshIndicator(
              onRefresh: _cubit.refresh,
              color: theme.colorScheme.primary,
              backgroundColor: theme.colorScheme.surface,
              child: CustomScrollView(
                controller: _scrollController,
                physics: const AlwaysScrollableScrollPhysics(
                  parent: BouncingScrollPhysics(),
                ),
                slivers: [
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(pad, 14, pad, 16),
                    sliver: SliverGrid(
                      gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                        maxCrossAxisExtent: maxCrossAxisExtent,
                        childAspectRatio: 130 / 237,
                        crossAxisSpacing: crossAxisSpacing,
                        mainAxisSpacing: isTvOrDesktop ? 18 : 14,
                      ),
                      delegate: SliverChildBuilderDelegate(
                        (context, index) {
                          void handleFocus(bool hasFocus) {
                            if (hasFocus) {
                              if (_focusedItemIndex != index) {
                                setState(() => _focusedItemIndex = index);
                              }
                              if (index >= count - 6) {
                                _cubit.loadMore();
                              }
                            }
                          }

                          Widget card = isMovies
                              ? MovieCard(
                                  movie: state.movies[index],
                                  focusNode:
                                      index == 0 ? _firstGridFocusNode : null,
                                  onTap: () => context.push(
                                      '/movie/${state.movies[index].id}'),
                                )
                              : TVShowCard(
                                  tvShow: state.tvShows[index],
                                  focusNode:
                                      index == 0 ? _firstGridFocusNode : null,
                                  onTap: () => context.push(
                                      '/tv/${state.tvShows[index].id}'),
                                );

                          if (isRanked) {
                            card = Stack(
                              fit: StackFit.expand,
                              children: [
                                card,
                                Positioned(
                                  top: 6,
                                  left: 6,
                                  child: IgnorePointer(
                                    child: _RankBadge(rank: index + 1),
                                  ),
                                ),
                              ],
                            );
                          }

                          if (!Device.isTv && isTvOrDesktop) {
                            card = MouseRegion(
                              onEnter: (_) {
                                if (_focusedItemIndex != index) {
                                  setState(() => _focusedItemIndex = index);
                                }
                              },
                              child: card,
                            );
                          }

                          return Focus(
                            canRequestFocus: false,
                            skipTraversal: true,
                            onFocusChange: handleFocus,
                            onKeyEvent: Device.isTv && index < crossAxisCount
                                ? (_, event) {
                                    if ((event is KeyDownEvent ||
                                            event is KeyRepeatEvent) &&
                                        event.logicalKey ==
                                            LogicalKeyboardKey.arrowUp) {
                                      _focusSelectedTab();
                                      return KeyEventResult.handled;
                                    }
                                    return KeyEventResult.ignored;
                                  }
                                : null,
                            child: card,
                          );
                        },
                        childCount: count,
                      ),
                    ),
                  ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 8, 24, 28),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (state.isLoadingMore)
                        SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: theme.colorScheme.primary,
                          ),
                        )
                      else if (state.hasMore)
                        _ActionButton(
                          label: 'LOAD MORE',
                          icon: Icons.expand_more_rounded,
                          onTap: _cubit.loadMore,
                        ),
                      if (state.hasMore && count > 10) const SizedBox(width: 12),
                      if (count > 10)
                        _ActionButton(
                          label: 'BACK TO TOP',
                          icon: Icons.arrow_upward_rounded,
                          onTap: _scrollToTop,
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      );
        },
      ),
    );
  }

  Widget _buildMessageState({
    required ThemeData theme,
    required IconData icon,
    required String title,
    required String subtitle,
    required String actionLabel,
    required VoidCallback onAction,
    String? secondaryActionLabel,
    VoidCallback? onSecondaryAction,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 42, color: theme.colorScheme.secondary),
            const SizedBox(height: 12),
            Text(
              title,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w900,
                fontSize: 14,
                letterSpacing: 1.2,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(fontSize: 12),
            ),
            const SizedBox(height: 18),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 10,
              runSpacing: 10,
              children: [
                _ActionButton(
                  label: actionLabel,
                  icon: Icons.refresh_rounded,
                  onTap: onAction,
                ),
                if (secondaryActionLabel != null && onSecondaryAction != null)
                  _ActionButton(
                    label: secondaryActionLabel,
                    icon: Icons.swap_horiz_rounded,
                    onTap: onSecondaryAction,
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildGridSkeleton(ThemeData theme, bool isTvOrDesktop) {
    final pad = isTvOrDesktop ? 24.0 : 16.0;
    return GridView.builder(
      padding: EdgeInsets.fromLTRB(pad, 14, pad, 16),
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: isTvOrDesktop ? 182 : 156,
        childAspectRatio: 130 / 237,
        crossAxisSpacing: isTvOrDesktop ? 16 : 12,
        mainAxisSpacing: isTvOrDesktop ? 18 : 14,
      ),
      itemCount: 18,
      itemBuilder: (context, index) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: theme.colorScheme.outline.withValues(alpha: 0.25),
                  ),
                ),
                child: const ClipRRect(
                  borderRadius: BorderRadius.all(Radius.circular(9)),
                  child: ShimmerLoading(
                    width: double.infinity,
                    height: double.infinity,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            const ShimmerLoading(width: 100, height: 14, borderRadius: 2),
            const SizedBox(height: 6),
            const ShimmerLoading(width: 50, height: 10, borderRadius: 2),
          ],
        );
      },
    );
  }
}

class _FilterTriggerButton extends StatefulWidget {
  final int activeCount;
  final bool compact;
  final FocusNode? focusNode;
  final VoidCallback? onMoveLeft;
  final VoidCallback? onMoveDown;
  final VoidCallback onTap;

  const _FilterTriggerButton({
    required this.activeCount,
    this.compact = false,
    this.focusNode,
    this.onMoveLeft,
    this.onMoveDown,
    required this.onTap,
  });

  @override
  State<_FilterTriggerButton> createState() => _FilterTriggerButtonState();
}

class _FilterTriggerButtonState extends State<_FilterTriggerButton> {
  bool _focused = false;
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final showFocus = Device.isTv && _focused;
    final active = showFocus || _hovered;
    final hasFilters = widget.activeCount > 0;

    return Focus(
      focusNode: widget.focusNode,
      canRequestFocus: Device.isTv,
      skipTraversal: !Device.isTv,
      onFocusChange: (val) => setState(() => _focused = Device.isTv && val),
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
        if (Device.isTv &&
            (event is KeyDownEvent || event is KeyRepeatEvent)) {
          if (event.logicalKey == LogicalKeyboardKey.arrowLeft &&
              widget.onMoveLeft != null) {
            widget.onMoveLeft!();
            return KeyEventResult.handled;
          }
          if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
            if (!FocusScope.of(context)
                .focusInDirection(TraversalDirection.down)) {
              widget.onMoveDown?.call();
            }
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
            duration: const Duration(milliseconds: 160),
            padding: EdgeInsets.symmetric(
              horizontal: widget.compact ? 9 : 11,
              vertical: 7,
            ),
            decoration: BoxDecoration(
              color: active
                  ? theme.colorScheme.primary
                  : (hasFilters
                      ? theme.colorScheme.primary.withValues(alpha: 0.16)
                      : theme.colorScheme.surface),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: showFocus || hasFilters
                    ? theme.colorScheme.primary
                    : theme.colorScheme.outline.withValues(alpha: 0.7),
                width: showFocus ? 2 : 1,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.tune_rounded,
                  size: 16,
                  color: active
                      ? theme.colorScheme.onPrimary
                      : theme.colorScheme.onSurface,
                ),
                if (!widget.compact || hasFilters) ...[
                  const SizedBox(width: 5),
                  Text(
                    widget.compact
                        ? '${widget.activeCount}'
                        : (hasFilters ? 'FILTERS (${widget.activeCount})' : 'FILTERS'),
                    style: GoogleFonts.inter(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.6,
                      color: active
                          ? theme.colorScheme.onPrimary
                          : theme.colorScheme.onSurface,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RefineCollectionDialog extends StatefulWidget {
  final BrowseFilter currentFilter;
  final BrowseFilter baseFilter;
  final List<dynamic> genres;
  final List<String> favoriteRegions;
  final List<String> favoriteLanguages;

  const _RefineCollectionDialog({
    required this.currentFilter,
    required this.baseFilter,
    required this.genres,
    this.favoriteRegions = const [],
    this.favoriteLanguages = const [],
  });

  @override
  State<_RefineCollectionDialog> createState() => _RefineCollectionDialogState();
}

class _RefineCollectionDialogState extends State<_RefineCollectionDialog> {
  late List<int> _selectedGenres;
  double? _selectedRating;
  String? _selectedYear;
  String? _selectedCountry;
  String? _selectedLanguage;

  @override
  void initState() {
    super.initState();
    _selectedGenres = List<int>.from(widget.currentFilter.genreIds);
    _selectedRating = widget.currentFilter.minRating;
    _selectedYear = widget.currentFilter.yearRangeId;
    _selectedCountry = widget.currentFilter.countryCode;
    _selectedLanguage = widget.currentFilter.languageCode;
  }

  void _toggleGenre(int id) {
    setState(() {
      if (_selectedGenres.contains(id)) {
        _selectedGenres.remove(id);
      } else {
        _selectedGenres.add(id);
      }
    });
  }

  void _resetToCollectionBase() {
    setState(() {
      _selectedGenres = List<int>.from(widget.baseFilter.genreIds);
      _selectedRating = widget.baseFilter.minRating;
      _selectedYear = widget.baseFilter.yearRangeId;
      _selectedCountry = widget.baseFilter.countryCode;
      _selectedLanguage = widget.baseFilter.languageCode;
    });
  }

  void _apply() {
    Navigator.of(context).pop(
      widget.currentFilter.copyWith(
        genreIds: List.unmodifiable(_selectedGenres),
        minRating: _selectedRating,
        clearMinRating: _selectedRating == null,
        yearRangeId: _selectedYear,
        clearYearRange: _selectedYear == null,
        countryCode: _selectedCountry,
        clearCountry: _selectedCountry == null,
        languageCode: _selectedLanguage,
        clearLanguage: _selectedLanguage == null,
      ),
    );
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
        constraints: const BoxConstraints(maxWidth: 560, maxHeight: 540),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Text(
                    'REFINE COLLECTION',
                    style: GoogleFonts.outfit(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                  const Spacer(),
                  _DialogChipButton(
                    label: 'Reset',
                    isSelected: false,
                    onTap: _resetToCollectionBase,
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _sectionLabel(theme, 'GENRES'),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final g in widget.genres)
                            _DialogChipButton(
                              label: g.name as String,
                              isSelected: _selectedGenres.contains(g.id),
                              onTap: () => _toggleGenre(g.id as int),
                            ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      _sectionLabel(theme, 'MINIMUM RATING'),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          _DialogChipButton(
                            label: 'Any',
                            isSelected: _selectedRating == null,
                            onTap: () => setState(() => _selectedRating = null),
                          ),
                          for (final opt in BrowseCatalog.ratingOptions)
                            _DialogChipButton(
                              label: opt.shortBadge ?? opt.label,
                              isSelected: _selectedRating == opt.value,
                              onTap: () => setState(() {
                                _selectedRating = _selectedRating == opt.value
                                    ? null
                                    : opt.value;
                              }),
                            ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      _sectionLabel(theme, 'REGION / COUNTRY'),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          _DialogChipButton(
                            label: 'All Regions',
                            isSelected: _selectedCountry == null,
                            onTap: () => setState(() => _selectedCountry = null),
                          ),
                          for (final c in _orderedCountries())
                            _DialogChipButton(
                              label: widget.favoriteRegions.contains(c.value)
                                  ? '★ ${c.label}'
                                  : c.label,
                              isSelected: _selectedCountry == c.value,
                              onTap: () => setState(() {
                                _selectedCountry =
                                    _selectedCountry == c.value ? null : c.value;
                              }),
                            ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      _sectionLabel(theme, 'LANGUAGE'),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          _DialogChipButton(
                            label: 'All Languages',
                            isSelected: _selectedLanguage == null,
                            onTap: () => setState(() => _selectedLanguage = null),
                          ),
                          for (final l in _orderedLanguages())
                            _DialogChipButton(
                              label: widget.favoriteLanguages.contains(l.value)
                                  ? '★ ${l.label}'
                                  : l.label,
                              isSelected: _selectedLanguage == l.value,
                              onTap: () => setState(() {
                                _selectedLanguage =
                                    _selectedLanguage == l.value ? null : l.value;
                              }),
                            ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      _sectionLabel(theme, 'RELEASE ERA'),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          _DialogChipButton(
                            label: 'All Years',
                            isSelected: _selectedYear == null,
                            onTap: () => setState(() => _selectedYear = null),
                          ),
                          for (final yr in BrowseCatalog.yearRanges)
                            _DialogChipButton(
                              label: yr.label,
                              isSelected: _selectedYear == yr.id,
                              onTap: () => setState(() {
                                _selectedYear =
                                    _selectedYear == yr.id ? null : yr.id;
                              }),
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
                    _ActionButton(
                      label: 'CANCEL',
                      icon: Icons.close_rounded,
                      onTap: () => Navigator.of(context).pop(),
                    ),
                    _ActionButton(
                      label: 'APPLY',
                      icon: Icons.check_rounded,
                      onTap: _apply,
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

  List<BrowseOption<String>> _orderedCountries() {
    if (widget.favoriteRegions.isEmpty) return BrowseCatalog.countries;
    final favs = BrowseCatalog.countries
        .where((c) => widget.favoriteRegions.contains(c.value));
    final rest = BrowseCatalog.countries
        .where((c) => !widget.favoriteRegions.contains(c.value));
    return [...favs, ...rest];
  }

  List<BrowseOption<String>> _orderedLanguages() {
    if (widget.favoriteLanguages.isEmpty) return BrowseCatalog.languages;
    final favs = BrowseCatalog.languages
        .where((l) => widget.favoriteLanguages.contains(l.value));
    final rest = BrowseCatalog.languages
        .where((l) => !widget.favoriteLanguages.contains(l.value));
    return [...favs, ...rest];
  }

  Widget _sectionLabel(ThemeData theme, String label) {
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

class _DialogChipButton extends StatefulWidget {
  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  const _DialogChipButton({
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  @override
  State<_DialogChipButton> createState() => _DialogChipButtonState();
}

class _DialogChipButtonState extends State<_DialogChipButton> {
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
        setState(() => _focused = next);
        if (next) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              Scrollable.ensureVisible(
                context,
                alignment: 0.5,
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
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
            decoration: BoxDecoration(
              color: widget.isSelected
                  ? theme.colorScheme.primary
                  : (active
                      ? theme.colorScheme.surfaceContainerHighest
                      : theme.colorScheme.surface),
              borderRadius: BorderRadius.circular(7),
              border: Border.all(
                color: showFocus
                    ? theme.colorScheme.primary
                    : (widget.isSelected
                        ? theme.colorScheme.primary
                        : theme.colorScheme.outline),
                width: showFocus ? 2.0 : 1.0,
              ),
            ),
            child: Text(
              widget.label,
              style: GoogleFonts.inter(
                fontSize: 11.5,
                fontWeight: widget.isSelected || showFocus
                    ? FontWeight.w700
                    : FontWeight.w500,
                color: widget.isSelected
                    ? theme.colorScheme.onPrimary
                    : theme.colorScheme.onSurface,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _EditorialTab extends StatefulWidget {
  final String label;
  final IconData? icon;
  final bool isSelected;
  final Color accentColor;
  final FocusNode? focusNode;
  final VoidCallback? onMoveLeft;
  final VoidCallback? onMoveRight;
  final VoidCallback? onMoveDown;
  final VoidCallback onTap;

  const _EditorialTab({
    required this.label,
    this.icon,
    required this.isSelected,
    required this.accentColor,
    this.focusNode,
    this.onMoveLeft,
    this.onMoveRight,
    this.onMoveDown,
    required this.onTap,
  });

  @override
  State<_EditorialTab> createState() => _EditorialTabState();
}

class _EditorialTabState extends State<_EditorialTab> {
  bool _focused = false;
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final showFocus = Device.isTv && _focused;
    final active = widget.isSelected || showFocus || _hovered;

    return Focus(
      focusNode: widget.focusNode,
      canRequestFocus: Device.isTv,
      skipTraversal: !Device.isTv,
      onFocusChange: (val) {
        final next = Device.isTv && val;
        setState(() => _focused = next);
        if (next) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              Scrollable.ensureVisible(
                context,
                alignment: 0.4,
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOutCubic,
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
        if (Device.isTv &&
            (event is KeyDownEvent || event is KeyRepeatEvent)) {
          if (event.logicalKey == LogicalKeyboardKey.arrowLeft &&
              widget.onMoveLeft != null) {
            widget.onMoveLeft!();
            return KeyEventResult.handled;
          }
          if (event.logicalKey == LogicalKeyboardKey.arrowRight &&
              widget.onMoveRight != null) {
            widget.onMoveRight!();
            return KeyEventResult.handled;
          }
          if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
            if (!FocusScope.of(context)
                .focusInDirection(TraversalDirection.down)) {
              widget.onMoveDown?.call();
            }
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
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
            decoration: BoxDecoration(
              color: showFocus
                  ? theme.colorScheme.primary.withValues(alpha: 0.14)
                  : Colors.transparent,
              borderRadius: showFocus
                  ? const BorderRadius.vertical(top: Radius.circular(6))
                  : BorderRadius.zero,
              border: Border(
                bottom: BorderSide(
                  color: widget.isSelected
                      ? widget.accentColor
                      : (showFocus
                          ? theme.colorScheme.primary
                          : Colors.transparent),
                  width: 2.5,
                ),
              ),
            ),
            child: Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (widget.icon != null) ...[
                    Icon(
                      widget.icon,
                      size: 13.5,
                      color: active
                          ? theme.colorScheme.onSurface
                          : theme.colorScheme.secondary,
                    ),
                    const SizedBox(width: 5),
                  ],
                  Text(
                    widget.label,
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontSize: 13,
                      fontWeight: widget.isSelected || showFocus
                          ? FontWeight.w800
                          : FontWeight.w600,
                      color: active
                          ? theme.colorScheme.onSurface
                          : theme.colorScheme.secondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ActionButton extends StatefulWidget {
  final String label;
  final IconData icon;
  final VoidCallback onTap;

  const _ActionButton({
    required this.label,
    required this.icon,
    required this.onTap,
  });

  @override
  State<_ActionButton> createState() => _ActionButtonState();
}

class _ActionButtonState extends State<_ActionButton> {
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
      onFocusChange: (val) => setState(() => _focused = Device.isTv && val),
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
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: BoxDecoration(
              color: active
                  ? theme.colorScheme.primary
                  : theme.colorScheme.surface,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: showFocus
                    ? theme.colorScheme.primary
                    : theme.colorScheme.outline,
                width: showFocus ? 2 : 1,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  widget.icon,
                  size: 16,
                  color: active
                      ? theme.colorScheme.onPrimary
                      : theme.colorScheme.onSurface,
                ),
                const SizedBox(width: 6),
                Text(
                  widget.label,
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: active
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

class _RemovableFilterPill extends StatelessWidget {
  final String label;
  final VoidCallback onRemove;
  final bool isReset;

  const _RemovableFilterPill({
    required this.label,
    required this.onRemove,
    this.isReset = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ExcludeFocus(
      child: Material(
        color: isReset
            ? Colors.transparent
            : theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onRemove,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isReset
                    ? theme.colorScheme.outline
                    : theme.colorScheme.primary.withValues(alpha: 0.35),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: GoogleFonts.inter(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: isReset
                        ? theme.colorScheme.secondary
                        : theme.colorScheme.onSurface,
                  ),
                ),
                if (!isReset) ...[
                  const SizedBox(width: 4),
                  Icon(
                    Icons.close_rounded,
                    size: 13,
                    color: theme.colorScheme.secondary,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RankBadge extends StatelessWidget {
  final int rank;

  const _RankBadge({required this.rank});

  @override
  Widget build(BuildContext context) {
    final isTop3 = rank <= 3;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: isTop3
            ? const Color(0xFFF5C518)
            : Colors.black.withValues(alpha: 0.78),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: isTop3
              ? Colors.black.withValues(alpha: 0.25)
              : Colors.white.withValues(alpha: 0.2),
          width: 0.6,
        ),
      ),
      child: Text(
        '#$rank',
        style: GoogleFonts.outfit(
          fontSize: 11.5,
          fontWeight: FontWeight.w800,
          color: isTop3 ? Colors.black : Colors.white,
        ),
      ),
    );
  }
}

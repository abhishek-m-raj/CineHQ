import 'package:cached_network_image/cached_network_image.dart';
import 'package:device/device.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../movies/domain/entities/genre.dart';
import '../../../movies/domain/entities/movie.dart';
import '../../../tv_shows/domain/entities/tv_show.dart';
import '../../domain/entities/browse_catalog.dart';
import '../../domain/entities/browse_filter.dart';

class BrowseTVPreviewBar extends StatelessWidget {
  final BrowseFilter filter;
  final List<Genre> genres;
  final Movie? focusedMovie;
  final TVShow? focusedTVShow;
  final int totalResults;
  final bool isFocusedSelection;

  const BrowseTVPreviewBar({
    super.key,
    required this.filter,
    required this.genres,
    this.focusedMovie,
    this.focusedTVShow,
    required this.totalResults,
    this.isFocusedSelection = false,
  });

  List<String> _genreNameList(List<int> ids) {
    final map = {for (final g in genres) g.id: g.name};
    return ids.map((id) => map[id]).whereType<String>().take(3).toList();
  }

  String _activeSummary() {
    final parts = <String>[filter.preset.labelFor(filter.mediaType)];
    if (filter.genreIds.isNotEmpty) {
      parts.add(_genreNameList(filter.genreIds).join(' • '));
    }
    if (filter.watchProviderId != null) {
      final p = BrowseCatalog.providerById(filter.watchProviderId);
      if (p != null) parts.add(p.name);
    }
    if (filter.languageCode != null) {
      parts.add(BrowseCatalog.languageLabel(filter.languageCode) ?? '');
    }
    if (filter.countryCode != null) {
      parts.add(BrowseCatalog.countryLabel(filter.countryCode) ?? '');
    }
    if (filter.yearRangeId != null) {
      final yr = BrowseCatalog.yearRangeById(filter.yearRangeId);
      if (yr != null) parts.add(yr.label);
    }
    if (filter.minRating != null) {
      parts.add('${filter.minRating!.toStringAsFixed(1)}+ ★');
    }
    return parts.where((p) => p.isNotEmpty).join('  •  ');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasItem = focusedMovie != null || focusedTVShow != null;
    final mediaLabel =
        filter.mediaType == BrowseMediaType.movies ? 'MOVIE' : 'SERIES';

    final String title;
    final String? year;
    final double? rating;
    final List<String> genreNames;
    final String overview;
    final String? posterPath;
    final String? backdropPath;

    if (focusedMovie != null) {
      final m = focusedMovie!;
      year = m.releaseDate != null && m.releaseDate!.length >= 4
          ? m.releaseDate!.substring(0, 4)
          : null;
      rating = m.voteAverage;
      genreNames = _genreNameList(m.genreIds);
      title = m.title;
      overview = m.overview;
      posterPath = m.posterPath;
      backdropPath = m.backdropPath;
    } else if (focusedTVShow != null) {
      final s = focusedTVShow!;
      year = s.firstAirDate != null && s.firstAirDate!.length >= 4
          ? s.firstAirDate!.substring(0, 4)
          : null;
      rating = s.voteAverage;
      genreNames = _genreNameList(s.genreIds);
      title = s.name;
      overview = s.overview;
      posterPath = s.posterPath;
      backdropPath = s.backdropPath;
    } else {
      year = null;
      rating = null;
      genreNames = const [];
      title = _activeSummary();
      overview =
          'Move focus to any title to preview details, or refine filters above.';
      posterPath = null;
      backdropPath = null;
    }

    return ExcludeFocus(
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 24),
        constraints: const BoxConstraints(minHeight: 138),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: hasItem
                ? theme.colorScheme.primary.withValues(
                    alpha: isFocusedSelection ? 0.38 : 0.20,
                  )
                : theme.colorScheme.outline.withValues(alpha: 0.7),
          ),
        ),
        child: Stack(
          children: [
            if (backdropPath != null && backdropPath.isNotEmpty)
              Positioned.fill(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 280),
                  child: Align(
                    key: ValueKey<String>(backdropPath),
                    alignment: Alignment.centerRight,
                    child: FractionallySizedBox(
                      widthFactor: 0.65,
                      heightFactor: 1.0,
                      child: Opacity(
                        opacity: 0.26,
                        child: CachedNetworkImage(
                          imageUrl: 'https://image.tmdb.org/t/p/w1280$backdropPath',
                          fit: BoxFit.cover,
                          errorWidget: (_, _, _) => const SizedBox.shrink(),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                    colors: [
                      theme.colorScheme.surface,
                      theme.colorScheme.surface.withValues(alpha: 0.94),
                      theme.colorScheme.surface.withValues(alpha: 0.56),
                    ],
                    stops: const [0.0, 0.52, 1.0],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  if (posterPath != null && posterPath.isNotEmpty) ...[
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 220),
                      child: Container(
                        key: ValueKey<String>(posterPath),
                        width: 76,
                        height: 112,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: theme.colorScheme.outline.withValues(alpha: 0.8),
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.45),
                              blurRadius: 12,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(7),
                          child: CachedNetworkImage(
                            imageUrl: 'https://image.tmdb.org/t/p/w342$posterPath',
                            fit: BoxFit.cover,
                            errorWidget: (_, _, _) => Container(
                              color: theme.colorScheme.surfaceContainerHighest,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 18),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2.5,
                              ),
                              decoration: BoxDecoration(
                                color: theme.colorScheme.surfaceContainerHighest,
                                borderRadius: BorderRadius.circular(4),
                                border: Border.all(
                                  color: theme.colorScheme.outline.withValues(alpha: 0.8),
                                ),
                              ),
                              child: Text(
                                mediaLabel,
                                style: GoogleFonts.inter(
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 1.0,
                                  color: theme.colorScheme.secondary,
                                ),
                              ),
                            ),
                            if (year != null) ...[
                              const SizedBox(width: 10),
                              Text(
                                year,
                                style: GoogleFonts.inter(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: theme.colorScheme.onSurface.withValues(alpha: 0.85),
                                ),
                              ),
                            ],
                            if (rating != null && rating > 0) ...[
                              const SizedBox(width: 10),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2.5,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFFB800).withValues(alpha: 0.16),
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
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: theme.colorScheme.onSurface,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                            if (genreNames.isNotEmpty) ...[
                              const SizedBox(width: 12),
                              Flexible(
                                child: Text(
                                  genreNames.join('  •  '),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: GoogleFonts.inter(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: theme.colorScheme.secondary,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.outfit(
                            fontSize: 21,
                            fontWeight: FontWeight.w800,
                            color: theme.colorScheme.onSurface,
                            letterSpacing: -0.4,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          overview.isNotEmpty ? overview : 'No overview available.',
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontSize: 13,
                            height: 1.4,
                            color: theme.colorScheme.onSurface.withValues(alpha: 0.72),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 18),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(7),
                          border: Border.all(color: theme.colorScheme.outline),
                        ),
                        child: Text(
                          '$totalResults TITLES',
                          style: theme.textTheme.labelLarge?.copyWith(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.9,
                            color: theme.colorScheme.secondary,
                          ),
                        ),
                      ),
                      if (Device.isTv && isFocusedSelection) ...[
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.primary.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(5),
                            border: Border.all(
                              color: theme.colorScheme.primary.withValues(alpha: 0.35),
                            ),
                          ),
                          child: Text(
                            'PRESS OK TO VIEW',
                            style: GoogleFonts.inter(
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.9,
                              color: theme.colorScheme.primary,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';

import '../../../movies/domain/entities/genre.dart';
import 'browse_catalog.dart';
import 'browse_filter.dart';

enum BrowseCollectionKind {
  release,
  platform,
  genre,
  language,
  country,
  era,
}

class BrowseCollectionConfig {
  final String id;
  final String title;
  final String subtitle;
  final String? badge;
  final String? backdropPath;
  final List<String> previewPosters;
  final String? featuredTitle;
  final String? featuredOverview;
  final double? featuredRating;
  final String? featuredYear;
  final String? nativeLabel;
  final int accentColorValue;
  final IconData icon;
  final BrowseCollectionKind kind;
  final BrowseFilter baseFilter;
  final bool allowReleaseTabs;

  const BrowseCollectionConfig({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.accentColorValue,
    required this.icon,
    required this.kind,
    required this.baseFilter,
    this.badge,
    this.backdropPath,
    this.previewPosters = const [],
    this.featuredTitle,
    this.featuredOverview,
    this.featuredRating,
    this.featuredYear,
    this.nativeLabel,
    this.allowReleaseTabs = true,
  });

  Color get accentColor => Color(accentColorValue);

  BrowseCollectionConfig copyWith({
    String? subtitle,
    String? backdropPath,
    List<String>? previewPosters,
    String? featuredTitle,
    String? featuredOverview,
    double? featuredRating,
    String? featuredYear,
    String? nativeLabel,
  }) {
    return BrowseCollectionConfig(
      id: id,
      title: title,
      subtitle: subtitle ?? this.subtitle,
      badge: badge,
      backdropPath: backdropPath ?? this.backdropPath,
      previewPosters: previewPosters ?? this.previewPosters,
      featuredTitle: featuredTitle ?? this.featuredTitle,
      featuredOverview: featuredOverview ?? this.featuredOverview,
      featuredRating: featuredRating ?? this.featuredRating,
      featuredYear: featuredYear ?? this.featuredYear,
      nativeLabel: nativeLabel ?? this.nativeLabel,
      accentColorValue: accentColorValue,
      icon: icon,
      kind: kind,
      baseFilter: baseFilter,
      allowReleaseTabs: allowReleaseTabs,
    );
  }

  Map<String, String> toQueryParams() {
    final map = <String, String>{
      'id': id,
      'title': title,
      'subtitle': subtitle,
      'kind': kind.name,
      'color': accentColorValue.toRadixString(16),
      'mediaType': baseFilter.mediaType.queryValue,
      'preset': baseFilter.preset.queryValue,
      'allowReleaseTabs': allowReleaseTabs ? '1' : '0',
    };
    if (badge != null) map['badge'] = badge!;
    if (backdropPath != null && backdropPath!.isNotEmpty) {
      map['backdrop'] = backdropPath!;
    }
    if (baseFilter.genreIds.isNotEmpty) {
      map['genre'] = baseFilter.genreIds.join(',');
    }
    if (baseFilter.languageCode != null) {
      map['language'] = baseFilter.languageCode!;
    }
    if (baseFilter.countryCode != null) {
      map['country'] = baseFilter.countryCode!;
    }
    if (baseFilter.watchProviderId != null) {
      map['provider'] = baseFilter.watchProviderId!.toString();
    }
    if (baseFilter.yearRangeId != null) {
      map['year'] = baseFilter.yearRangeId!;
    }
    if (baseFilter.minRating != null) {
      map['rating'] = baseFilter.minRating!.toString();
    }
    if (baseFilter.minVoteCount != null) {
      map['votes'] = baseFilter.minVoteCount!.toString();
    }
    return map;
  }

  String toRouteLocation() {
    return Uri(
      path: '/browse/collection',
      queryParameters: toQueryParams(),
    ).toString();
  }

  factory BrowseCollectionConfig.fromQueryParams(Map<String, String> params) {
    final kind = BrowseCollectionKind.values.firstWhere(
      (k) => k.name == params['kind'],
      orElse: () => BrowseCollectionKind.release,
    );
    final filter = BrowseFilter.fromQueryParams(params);
    final colorVal = int.tryParse(params['color'] ?? '', radix: 16) ?? 0xFFFFFFFF;

    String? nativeLabel;
    if (kind == BrowseCollectionKind.language && filter.languageCode != null) {
      for (final lang in BrowseCatalog.languages) {
        if (lang.value == filter.languageCode) {
          nativeLabel = lang.nativeLabel;
          break;
        }
      }
    }

    return BrowseCollectionConfig(
      id: params['id'] ?? 'explore',
      title: params['title'] ?? filter.preset.labelFor(filter.mediaType),
      subtitle: params['subtitle'] ?? '',
      badge: params['badge'],
      backdropPath: params['backdrop'],
      nativeLabel: nativeLabel,
      accentColorValue: colorVal,
      icon: _iconForKind(kind, filter),
      kind: kind,
      baseFilter: filter,
      allowReleaseTabs: params['allowReleaseTabs'] != '0',
    );
  }

  static IconData _iconForKind(BrowseCollectionKind kind, BrowseFilter filter) {
    switch (kind) {
      case BrowseCollectionKind.release:
        return iconForPreset(filter.preset, filter.mediaType);
      case BrowseCollectionKind.platform:
        return Icons.tv_rounded;
      case BrowseCollectionKind.genre:
        if (filter.genreIds.isNotEmpty) {
          return iconForGenre(filter.genreIds.first);
        }
        return Icons.local_movies_outlined;
      case BrowseCollectionKind.language:
        return Icons.translate_rounded;
      case BrowseCollectionKind.country:
        return Icons.public_rounded;
      case BrowseCollectionKind.era:
        return filter.minRating != null
            ? Icons.star_border_rounded
            : Icons.history_rounded;
    }
  }

  static IconData iconForPreset(BrowsePreset preset, BrowseMediaType mediaType) {
    switch (preset) {
      case BrowsePreset.trending:
        return Icons.local_fire_department_outlined;
      case BrowsePreset.current:
        return mediaType == BrowseMediaType.movies
            ? Icons.theaters_outlined
            : Icons.live_tv_rounded;
      case BrowsePreset.ott:
        return Icons.play_circle_outline_rounded;
      case BrowsePreset.topRated:
        return Icons.star_border_rounded;
      case BrowsePreset.upcoming:
        return Icons.event_outlined;
      case BrowsePreset.explore:
        return Icons.explore_outlined;
    }
  }

  static IconData iconForGenre(int genreId) {
    switch (genreId) {
      case 28:
      case 10759:
        return Icons.flash_on_outlined;
      case 12:
        return Icons.terrain_outlined;
      case 16:
        return Icons.animation_outlined;
      case 35:
        return Icons.sentiment_satisfied_outlined;
      case 80:
        return Icons.local_police_outlined;
      case 99:
        return Icons.videocam_outlined;
      case 18:
        return Icons.theater_comedy_outlined;
      case 10751:
      case 10762:
        return Icons.family_restroom_outlined;
      case 14:
        return Icons.auto_fix_high_outlined;
      case 36:
        return Icons.account_balance_outlined;
      case 27:
        return Icons.nights_stay_outlined;
      case 10402:
        return Icons.music_note_outlined;
      case 9648:
        return Icons.psychology_outlined;
      case 10749:
        return Icons.favorite_border_rounded;
      case 878:
      case 10765:
        return Icons.rocket_launch_outlined;
      case 53:
        return Icons.bolt_outlined;
      case 10752:
      case 10768:
        return Icons.shield_outlined;
      case 37:
        return Icons.landscape_outlined;
      default:
        return Icons.movie_creation_outlined;
    }
  }

  static List<BrowseCollectionConfig> releaseCollections(
    BrowseMediaType mediaType, {
    String? countryCode,
    String? languageCode,
  }) {
    final isMovies = mediaType == BrowseMediaType.movies;
    final normCountry = (countryCode != null && countryCode.isNotEmpty) ? countryCode : null;
    final normLang = (languageCode != null && languageCode.isNotEmpty) ? languageCode : null;
    return [
      BrowseCollectionConfig(
        id: 'ott',
        title: 'OTT Releases',
        subtitle: 'New on streaming platforms',
        badge: 'STREAMING',
        accentColorValue: 0xFFFFFFFF,
        icon: Icons.play_circle_outline_rounded,
        kind: BrowseCollectionKind.release,
        baseFilter: BrowseFilter(
          mediaType: mediaType,
          preset: BrowsePreset.ott,
          countryCode: normCountry,
          languageCode: normLang,
        ),
        allowReleaseTabs: false,
      ),
      BrowseCollectionConfig(
        id: 'current',
        title: isMovies ? 'In Theaters Now' : 'On Air',
        subtitle: isMovies ? 'Currently in cinemas' : 'Airing this week',
        badge: 'CURRENT',
        accentColorValue: 0xFFFFFFFF,
        icon: isMovies ? Icons.theaters_outlined : Icons.live_tv_rounded,
        kind: BrowseCollectionKind.release,
        baseFilter: BrowseFilter(
          mediaType: mediaType,
          preset: BrowsePreset.current,
          countryCode: normCountry,
          languageCode: normLang,
        ),
        allowReleaseTabs: false,
      ),
      BrowseCollectionConfig(
        id: 'trending',
        title: 'Trending',
        subtitle: 'Most watched this week',
        badge: 'WEEKLY',
        accentColorValue: 0xFFFFFFFF,
        icon: Icons.local_fire_department_outlined,
        kind: BrowseCollectionKind.release,
        baseFilter: BrowseFilter(
          mediaType: mediaType,
          preset: BrowsePreset.trending,
          countryCode: normCountry,
          languageCode: normLang,
        ),
        allowReleaseTabs: false,
      ),
      BrowseCollectionConfig(
        id: 'topRated',
        title: 'Top Rated',
        subtitle: 'Highest rated titles',
        badge: 'ACCLAIMED',
        accentColorValue: 0xFFFFFFFF,
        icon: Icons.star_border_rounded,
        kind: BrowseCollectionKind.release,
        baseFilter: BrowseFilter(
          mediaType: mediaType,
          preset: BrowsePreset.topRated,
          countryCode: normCountry,
          languageCode: normLang,
          sortBy: BrowseSortBy.voteAverageDesc,
        ),
        allowReleaseTabs: false,
      ),
      BrowseCollectionConfig(
        id: 'upcoming',
        title: 'Coming Soon',
        subtitle: isMovies ? 'Upcoming releases' : 'Upcoming premieres',
        badge: 'UPCOMING',
        accentColorValue: 0xFFFFFFFF,
        icon: Icons.event_outlined,
        kind: BrowseCollectionKind.release,
        baseFilter: BrowseFilter(
          mediaType: mediaType,
          preset: BrowsePreset.upcoming,
          countryCode: normCountry,
          languageCode: normLang,
        ),
        allowReleaseTabs: false,
      ),
    ];
  }

  static List<BrowseCollectionConfig> platformCollections(
    BrowseMediaType mediaType,
  ) {
    return BrowseCatalog.watchProviders.map((provider) {
      return BrowseCollectionConfig(
        id: 'provider_${provider.id}',
        title: provider.name,
        subtitle: 'Streaming Catalog',
        badge: provider.shortCode,
        accentColorValue: provider.brandColorValue,
        icon: Icons.tv_rounded,
        kind: BrowseCollectionKind.platform,
        baseFilter: BrowseFilter(
          mediaType: mediaType,
          preset: BrowsePreset.ott,
          watchProviderId: provider.id,
        ),
      );
    }).toList();
  }

  static List<BrowseCollectionConfig> genreCollections(
    BrowseMediaType mediaType, {
    List<Genre>? genres,
  }) {
    final source = genres ?? BrowseCatalog.defaultGenresFor(mediaType);
    return [
      for (var i = 0; i < source.length; i++)
        BrowseCollectionConfig(
          id: 'genre_${source[i].id}',
          title: source[i].name,
          subtitle: mediaType == BrowseMediaType.movies ? 'Movies' : 'Series',
          badge: (i + 1).toString().padLeft(2, '0'),
          accentColorValue: 0xFFFFFFFF,
          icon: iconForGenre(source[i].id),
          kind: BrowseCollectionKind.genre,
          baseFilter: BrowseFilter(
            mediaType: mediaType,
            preset: BrowsePreset.explore,
            genreIds: [source[i].id],
          ),
        ),
    ];
  }

  static List<BrowseCollectionConfig> languageCollections(
    BrowseMediaType mediaType,
  ) {
    return BrowseCatalog.languages.map((lang) {
      return BrowseCollectionConfig(
        id: 'lang_${lang.value}',
        title: lang.label,
        subtitle: 'Original Audio',
        badge: lang.shortBadge,
        nativeLabel: lang.nativeLabel,
        accentColorValue: 0xFFFFFFFF,
        icon: Icons.translate_rounded,
        kind: BrowseCollectionKind.language,
        baseFilter: BrowseFilter(
          mediaType: mediaType,
          preset: BrowsePreset.explore,
          languageCode: lang.value,
        ),
      );
    }).toList();
  }

  static List<BrowseCollectionConfig> countryCollections(
    BrowseMediaType mediaType,
  ) {
    return BrowseCatalog.countries.map((country) {
      return BrowseCollectionConfig(
        id: 'country_${country.value}',
        title: country.label,
        subtitle: 'Cinema & TV',
        badge: country.shortBadge,
        accentColorValue: 0xFFFFFFFF,
        icon: Icons.public_rounded,
        kind: BrowseCollectionKind.country,
        baseFilter: BrowseFilter(
          mediaType: mediaType,
          preset: BrowsePreset.explore,
          countryCode: country.value,
        ),
      );
    }).toList();
  }

  static List<BrowseCollectionConfig> eraAndRatingCollections(
    BrowseMediaType mediaType,
  ) {
    return [
      BrowseCollectionConfig(
        id: 'imdb_top_250',
        title: 'IMDb Top 250',
        subtitle: mediaType == BrowseMediaType.movies
            ? 'All-Time Classics'
            : 'Greatest Series',
        badge: 'TOP 250',
        accentColorValue: 0xFFF5C518,
        icon: Icons.workspace_premium_rounded,
        kind: BrowseCollectionKind.era,
        baseFilter: BrowseFilter(
          mediaType: mediaType,
          preset: BrowsePreset.topRated,
          minRating: 8.0,
          minVoteCount: 3000,
          sortBy: BrowseSortBy.voteAverageDesc,
        ),
        allowReleaseTabs: false,
      ),
      BrowseCollectionConfig(
        id: 'rating_85',
        title: '8.5+ Rated',
        subtitle: 'Masterpieces',
        badge: '8.5+',
        accentColorValue: 0xFFFFFFFF,
        icon: Icons.star_border_rounded,
        kind: BrowseCollectionKind.era,
        baseFilter: BrowseFilter(
          mediaType: mediaType,
          preset: BrowsePreset.topRated,
          minRating: 8.5,
          sortBy: BrowseSortBy.voteAverageDesc,
        ),
      ),
      BrowseCollectionConfig(
        id: 'rating_80',
        title: '8.0+ Rated',
        subtitle: 'Acclaimed',
        badge: '8.0+',
        accentColorValue: 0xFFFFFFFF,
        icon: Icons.star_border_rounded,
        kind: BrowseCollectionKind.era,
        baseFilter: BrowseFilter(
          mediaType: mediaType,
          preset: BrowsePreset.topRated,
          minRating: 8.0,
          sortBy: BrowseSortBy.voteAverageDesc,
        ),
      ),
      for (final yr in BrowseCatalog.yearRanges)
        BrowseCollectionConfig(
          id: 'year_${yr.id}',
          title: yr.label,
          subtitle: yr.id == 'classic' ? 'Pre-1990 Archive' : 'Era',
          badge: yr.id == 'classic' ? '<90' : yr.id.toUpperCase(),
          accentColorValue: 0xFFFFFFFF,
          icon: Icons.history_rounded,
          kind: BrowseCollectionKind.era,
          baseFilter: BrowseFilter(
            mediaType: mediaType,
            preset: BrowsePreset.explore,
            yearRangeId: yr.id,
          ),
        ),
    ];
  }
}

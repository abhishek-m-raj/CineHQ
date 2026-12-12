import 'package:flutter/foundation.dart';

enum BrowseMediaType {
  movies,
  tvShows;

  String get label => this == movies ? 'Movies' : 'Series';
  String get queryValue => this == movies ? 'movie' : 'tv';

  static BrowseMediaType fromQuery(String? value) {
    if (value == 'tv' || value == 'series' || value == 'tvShows') {
      return BrowseMediaType.tvShows;
    }
    return BrowseMediaType.movies;
  }
}

enum BrowsePreset {
  trending,
  current,
  ott,
  topRated,
  upcoming,
  explore;

  String labelFor(BrowseMediaType mediaType) {
    switch (this) {
      case BrowsePreset.trending:
        return 'Trending';
      case BrowsePreset.current:
        return mediaType == BrowseMediaType.movies ? 'In Theaters' : 'On Air';
      case BrowsePreset.ott:
        return 'OTT Releases';
      case BrowsePreset.topRated:
        return 'Top Rated';
      case BrowsePreset.upcoming:
        return 'Coming Soon';
      case BrowsePreset.explore:
        return 'Explore All';
    }
  }

  String get queryValue => name;

  static BrowsePreset fromQuery(String? value) {
    if (value == null || value.isEmpty) return BrowsePreset.trending;
    return BrowsePreset.values.firstWhere(
      (p) => p.name == value,
      orElse: () => BrowsePreset.trending,
    );
  }
}

enum BrowseSortBy {
  popularityDesc('popularity.desc', 'Most Popular'),
  voteAverageDesc('vote_average.desc', 'Top Rated'),
  releaseDateDesc('primary_release_date.desc', 'Newest First'),
  voteCountDesc('vote_count.desc', 'Most Voted'),
  revenueDesc('revenue.desc', 'Box Office');

  final String apiValue;
  final String label;

  const BrowseSortBy(this.apiValue, this.label);

  String apiValueFor(BrowseMediaType mediaType) {
    if (mediaType == BrowseMediaType.tvShows) {
      if (this == BrowseSortBy.releaseDateDesc) return 'first_air_date.desc';
      if (this == BrowseSortBy.revenueDesc) return 'popularity.desc';
    }
    return apiValue;
  }
}

class BrowseFilter {
  final BrowseMediaType mediaType;
  final BrowsePreset preset;
  final List<int> genreIds;
  final String? languageCode;
  final String? countryCode;
  final int? watchProviderId;
  final String? yearRangeId;
  final double? minRating;
  final int? minVoteCount;
  final BrowseSortBy sortBy;

  const BrowseFilter({
    this.mediaType = BrowseMediaType.movies,
    this.preset = BrowsePreset.trending,
    this.genreIds = const [],
    this.languageCode,
    this.countryCode,
    this.watchProviderId,
    this.yearRangeId,
    this.minRating,
    this.minVoteCount,
    this.sortBy = BrowseSortBy.popularityDesc,
  });

  factory BrowseFilter.fromQueryParams(Map<String, String> params) {
    final mediaType = BrowseMediaType.fromQuery(params['mediaType']);
    final preset = BrowsePreset.fromQuery(params['preset']);
    final genreParam = params['genre'];
    final genreIds = <int>[];
    if (genreParam != null && genreParam.isNotEmpty) {
      for (final part in genreParam.split(',')) {
        final parsed = int.tryParse(part.trim());
        if (parsed != null) genreIds.add(parsed);
      }
    }
    final providerId = int.tryParse(params['provider'] ?? '');
    final minRating = double.tryParse(params['rating'] ?? '');
    final minVoteCount = int.tryParse(params['votes'] ?? '');
    final defaultSort = preset == BrowsePreset.topRated
        ? BrowseSortBy.voteAverageDesc
        : BrowseSortBy.popularityDesc;

    return BrowseFilter(
      mediaType: mediaType,
      preset: preset,
      genreIds: genreIds,
      languageCode: params['language']?.isNotEmpty == true ? params['language'] : null,
      countryCode: params['country']?.isNotEmpty == true ? params['country'] : null,
      watchProviderId: providerId,
      yearRangeId: params['year']?.isNotEmpty == true ? params['year'] : null,
      minRating: minRating,
      minVoteCount: minVoteCount,
      sortBy: defaultSort,
    );
  }

  bool get hasSecondaryFilters =>
      genreIds.isNotEmpty ||
      languageCode != null ||
      countryCode != null ||
      watchProviderId != null ||
      yearRangeId != null ||
      minRating != null ||
      minVoteCount != null;

  int get activeFilterCount {
    var count = 0;
    if (genreIds.isNotEmpty) count++;
    if (languageCode != null) count++;
    if (countryCode != null) count++;
    if (watchProviderId != null) count++;
    if (yearRangeId != null) count++;
    if (minRating != null) count++;
    if (minVoteCount != null) count++;
    if (sortBy != defaultSortForPreset(preset)) count++;
    return count;
  }

  static BrowseSortBy defaultSortForPreset(BrowsePreset preset) {
    switch (preset) {
      case BrowsePreset.topRated:
        return BrowseSortBy.voteAverageDesc;
      case BrowsePreset.ott:
      case BrowsePreset.current:
      case BrowsePreset.trending:
      case BrowsePreset.upcoming:
      case BrowsePreset.explore:
        return BrowseSortBy.popularityDesc;
    }
  }

  BrowseFilter copyWith({
    BrowseMediaType? mediaType,
    BrowsePreset? preset,
    List<int>? genreIds,
    String? languageCode,
    bool clearLanguage = false,
    String? countryCode,
    bool clearCountry = false,
    int? watchProviderId,
    bool clearWatchProvider = false,
    String? yearRangeId,
    bool clearYearRange = false,
    double? minRating,
    bool clearMinRating = false,
    int? minVoteCount,
    bool clearMinVoteCount = false,
    BrowseSortBy? sortBy,
  }) {
    return BrowseFilter(
      mediaType: mediaType ?? this.mediaType,
      preset: preset ?? this.preset,
      genreIds: genreIds ?? this.genreIds,
      languageCode: clearLanguage ? null : (languageCode ?? this.languageCode),
      countryCode: clearCountry ? null : (countryCode ?? this.countryCode),
      watchProviderId: clearWatchProvider ? null : (watchProviderId ?? this.watchProviderId),
      yearRangeId: clearYearRange ? null : (yearRangeId ?? this.yearRangeId),
      minRating: clearMinRating ? null : (minRating ?? this.minRating),
      minVoteCount: clearMinVoteCount ? null : (minVoteCount ?? this.minVoteCount),
      sortBy: sortBy ?? this.sortBy,
    );
  }

  BrowseFilter resetSecondaryFilters() {
    return BrowseFilter(
      mediaType: mediaType,
      preset: preset,
      sortBy: defaultSortForPreset(preset),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is BrowseFilter &&
        other.mediaType == mediaType &&
        other.preset == preset &&
        listEquals(other.genreIds, genreIds) &&
        other.languageCode == languageCode &&
        other.countryCode == countryCode &&
        other.watchProviderId == watchProviderId &&
        other.yearRangeId == yearRangeId &&
        other.minRating == minRating &&
        other.minVoteCount == minVoteCount &&
        other.sortBy == sortBy;
  }

  @override
  int get hashCode => Object.hash(
        mediaType,
        preset,
        Object.hashAll(genreIds),
        languageCode,
        countryCode,
        watchProviderId,
        yearRangeId,
        minRating,
        minVoteCount,
        sortBy,
      );
}

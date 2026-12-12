import 'dart:async';
import 'package:flutter_dotenv/flutter_dotenv.dart';

import '../../../../core/network/api_client.dart';
import '../../../movies/data/models/genre_model.dart';
import '../../../movies/data/models/movie_model.dart';
import '../../../movies/domain/entities/genre.dart';
import '../../../tv_shows/data/models/tv_show_model.dart';
import '../../domain/entities/browse_catalog.dart';
import '../../domain/entities/browse_filter.dart';
import '../../domain/entities/browse_page_result.dart';

abstract class BrowseRemoteDataSource {
  Future<BrowsePageResult> discover(BrowseFilter filter, {int page = 1});
  Future<List<Genre>> getGenres(BrowseMediaType mediaType);
}

class BrowseRemoteDataSourceImpl implements BrowseRemoteDataSource {
  final ApiClient _apiClient;

  BrowseRemoteDataSourceImpl(this._apiClient);

  static String formatDate(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  @override
  Future<List<Genre>> getGenres(BrowseMediaType mediaType) async {
    try {
      final path = mediaType == BrowseMediaType.movies
          ? '/genre/movie/list'
          : '/genre/tv/list';
      final response = await _apiClient.dio.get(path);
      final genres = response.data['genres'] as List<dynamic>?;
      if (genres == null || genres.isEmpty) {
        return BrowseCatalog.defaultGenresFor(mediaType);
      }
      return genres
          .map((g) => GenreModel.fromJson(g as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return BrowseCatalog.defaultGenresFor(mediaType);
    }
  }

  static ({String path, Map<String, dynamic> queryParams}) buildDiscoverRequest(
    BrowseFilter filter, {
    int page = 1,
    DateTime? nowOverride,
  }) {
    final isMovies = filter.mediaType == BrowseMediaType.movies;
    final now = nowOverride ?? DateTime.now();
    final today = formatDate(now);
    final tomorrow = formatDate(now.add(const Duration(days: 1)));

    // Only /trending/{type}/week is used directly when no secondary filters alter it;
    // current, ott, upcoming, and topRated use /discover with tight regional & date windows.
    final useTrendingEndpoint = filter.preset == BrowsePreset.trending &&
        !filter.hasSecondaryFilters &&
        filter.sortBy == BrowseFilter.defaultSortForPreset(filter.preset);

    final queryParams = <String, dynamic>{
      'page': page,
      'include_adult': false,
    };

    if (useTrendingEndpoint) {
      return (
        path: isMovies ? '/trending/movie/week' : '/trending/tv/week',
        queryParams: queryParams,
      );
    }

    final path = isMovies ? '/discover/movie' : '/discover/tv';
    queryParams['sort_by'] = filter.sortBy.apiValueFor(filter.mediaType);

    final dateGteKey =
        isMovies ? 'primary_release_date.gte' : 'first_air_date.gte';
    final dateLteKey =
        isMovies ? 'primary_release_date.lte' : 'first_air_date.lte';

    const langHomeRegion = <String, String>{
      'hi': 'IN',
      'ta': 'IN',
      'te': 'IN',
      'ml': 'IN',
      'ko': 'KR',
      'ja': 'JP',
      'fr': 'FR',
      'es': 'ES',
      'de': 'DE',
      'it': 'IT',
      'pt': 'BR',
      'tr': 'TR',
      'th': 'TH',
      'zh': 'CN',
      'id': 'ID',
      'pl': 'PL',
    };

    final primaryLang = filter.languageCode?.split('|').first;
    final singleRegion = (filter.countryCode != null &&
            filter.countryCode!.isNotEmpty)
        ? filter.countryCode!.split('|').first
        : (langHomeRegion[primaryLang] ?? 'US');

    final isRegional = (filter.languageCode != null &&
            filter.languageCode!.isNotEmpty &&
            filter.languageCode != 'en') ||
        (filter.countryCode != null &&
            filter.countryCode!.isNotEmpty &&
            filter.countryCode != 'US');

    // Preset-specific constraints
    switch (filter.preset) {
      case BrowsePreset.current:
        if (isMovies) {
          queryParams['region'] = singleRegion;
          queryParams['with_release_type'] = '2|3';
          if (filter.yearRangeId == null) {
            queryParams['release_date.gte'] =
                formatDate(now.subtract(const Duration(days: 45)));
            queryParams['release_date.lte'] = today;
            queryParams[dateGteKey] =
                formatDate(now.subtract(const Duration(days: 150)));
            queryParams[dateLteKey] = today;
          }
          if (!isRegional) {
            queryParams.putIfAbsent('vote_count.gte', () => 5);
          }
        } else {
          queryParams['air_date.gte'] =
              formatDate(now.subtract(const Duration(days: 7)));
          queryParams['air_date.lte'] =
              formatDate(now.add(const Duration(days: 7)));
          if (filter.yearRangeId == null) {
            queryParams[dateLteKey] = today;
          }
          queryParams.putIfAbsent('vote_count.gte', () => isRegional ? 3 : 15);
        }
        break;
      case BrowsePreset.ott:
        queryParams['with_watch_monetization_types'] = 'flatrate|free|ads';
        queryParams['watch_region'] = singleRegion;
        if (isMovies) {
          queryParams['region'] = singleRegion;
          if (!isRegional) {
            queryParams['with_release_type'] = '4';
          }
          if (filter.yearRangeId == null && filter.watchProviderId == null) {
            if (!isRegional) {
              queryParams['release_date.gte'] =
                  formatDate(now.subtract(const Duration(days: 90)));
              queryParams['release_date.lte'] = today;
            }
            queryParams[dateGteKey] =
                formatDate(now.subtract(const Duration(days: 240)));
            queryParams[dateLteKey] = today;
          } else if (filter.yearRangeId == null) {
            queryParams['release_date.lte'] = today;
            queryParams[dateLteKey] = today;
          }
        } else {
          if (filter.yearRangeId == null && filter.watchProviderId == null) {
            if (!isRegional) {
              queryParams['air_date.gte'] =
                  formatDate(now.subtract(const Duration(days: 60)));
              queryParams['air_date.lte'] = today;
            }
            queryParams[dateGteKey] =
                formatDate(now.subtract(const Duration(days: 540)));
            queryParams[dateLteKey] = today;
          } else if (filter.yearRangeId == null) {
            queryParams[dateLteKey] = today;
          }
        }
        if (filter.watchProviderId == null && !isRegional) {
          queryParams.putIfAbsent('vote_count.gte', () => 10);
        }
        break;
      case BrowsePreset.topRated:
        queryParams['vote_count.gte'] = isRegional
            ? (isMovies ? 20 : 10)
            : (isMovies ? 500 : 250);
        if (filter.yearRangeId == null) {
          queryParams[dateLteKey] = today;
        }
        break;
      case BrowsePreset.upcoming:
        if (isMovies) {
          if (filter.countryCode != null && filter.countryCode!.isNotEmpty) {
            queryParams['region'] = singleRegion;
          }
          queryParams['with_release_type'] = '2|3';
        }
        if (filter.yearRangeId == null) {
          queryParams[dateGteKey] = tomorrow;
          queryParams[dateLteKey] =
              formatDate(now.add(const Duration(days: 150)));
        }
        break;
      case BrowsePreset.trending:
        if (filter.yearRangeId == null) {
          queryParams[dateLteKey] = today;
        }
        if (!isRegional) {
          queryParams.putIfAbsent('vote_count.gte', () => 5);
        }
        break;
      case BrowsePreset.explore:
        if (filter.sortBy == BrowseSortBy.releaseDateDesc &&
            filter.yearRangeId == null) {
          queryParams[dateLteKey] = today;
        }
        break;
    }

    // Secondary filters
    if (filter.genreIds.isNotEmpty) {
      queryParams['with_genres'] = filter.genreIds.join(',');
    }
    if (filter.languageCode != null && filter.languageCode!.isNotEmpty) {
      queryParams['with_original_language'] = filter.languageCode;
    }
    if (filter.countryCode != null && filter.countryCode!.isNotEmpty) {
      queryParams['with_origin_country'] = filter.countryCode;
    }
    if (filter.watchProviderId != null) {
      final provider = BrowseCatalog.providerById(filter.watchProviderId);
      queryParams['with_watch_providers'] =
          provider?.apiParam ?? filter.watchProviderId.toString();
      queryParams['watch_region'] = singleRegion;
    }
    if (filter.yearRangeId != null) {
      final range = BrowseCatalog.yearRangeById(filter.yearRangeId);
      if (range != null) {
        if (range.startDate != null) {
          queryParams[dateGteKey] = range.startDate;
        }
        if (range.endDate != null) {
          queryParams[dateLteKey] = range.endDate;
        }
      }
    }
    if (filter.minRating != null) {
      queryParams['vote_average.gte'] = filter.minRating;
      queryParams.putIfAbsent('vote_count.gte', () => isRegional ? 10 : 25);
    }
    if (filter.minVoteCount != null) {
      final threshold = isMovies
          ? filter.minVoteCount!
          : (filter.minVoteCount! / 2.5).round();
      final existing = queryParams['vote_count.gte'] as int? ?? 0;
      if (existing < threshold) {
        queryParams['vote_count.gte'] = threshold;
      }
    }

    // Guard against 0-vote noise when sorting by rating or release date
    if (filter.sortBy == BrowseSortBy.voteAverageDesc) {
      final minVotes = isRegional ? (isMovies ? 20 : 10) : 100;
      final existing = queryParams['vote_count.gte'] as int? ?? 0;
      if (existing < minVotes) queryParams['vote_count.gte'] = minVotes;
    } else if (filter.sortBy == BrowseSortBy.releaseDateDesc &&
        filter.preset != BrowsePreset.upcoming &&
        !isRegional) {
      queryParams.putIfAbsent('vote_count.gte', () => 5);
    }

    return (path: path, queryParams: queryParams);
  }

  static bool isDateEligibleForFilter(
    String? dateStr,
    BrowseFilter filter, {
    DateTime? nowOverride,
  }) {
    if (filter.yearRangeId != null || filter.watchProviderId != null) {
      return true;
    }
    final now = nowOverride ?? DateTime.now();
    final today = formatDate(now);
    final isMovies = filter.mediaType == BrowseMediaType.movies;

    switch (filter.preset) {
      case BrowsePreset.upcoming:
        if (dateStr == null || dateStr.length < 10) return false;
        return dateStr.compareTo(today) > 0;
      case BrowsePreset.current:
        if (dateStr == null || dateStr.length < 10) return false;
        if (dateStr.compareTo(today) > 0) return false;
        if (isMovies) {
          final cutoff = formatDate(now.subtract(const Duration(days: 165)));
          return dateStr.compareTo(cutoff) >= 0;
        }
        return true;
      case BrowsePreset.ott:
        if (dateStr == null || dateStr.length < 10) return false;
        if (dateStr.compareTo(today) > 0) return false;
        final cutoff = formatDate(
          now.subtract(Duration(days: isMovies ? 270 : 560)),
        );
        return dateStr.compareTo(cutoff) >= 0;
      case BrowsePreset.trending:
      case BrowsePreset.topRated:
      case BrowsePreset.explore:
        return true;
    }
  }

  @override
  Future<BrowsePageResult> discover(BrowseFilter filter, {int page = 1}) async {
    final isMovies = filter.mediaType == BrowseMediaType.movies;
    final now = DateTime.now();
    final req = buildDiscoverRequest(filter, page: page, nowOverride: now);

    final response = await _apiClient.dio.get(
      req.path,
      queryParameters: req.queryParams,
    );
    final data = response.data as Map<String, dynamic>;
    final results = data['results'] as List<dynamic>? ?? [];
    final currentPage = (data['page'] as num?)?.toInt() ?? page;
    var totalPages = (data['total_pages'] as num?)?.toInt() ?? 1;
    final totalResults = (data['total_results'] as num?)?.toInt() ?? results.length;

    if (filter.yearRangeId == null && filter.watchProviderId == null) {
      if (filter.preset == BrowsePreset.ott || filter.preset == BrowsePreset.upcoming) {
        if (totalPages > 10) totalPages = 10;
      } else if (filter.preset == BrowsePreset.current) {
        if (totalPages > 8) totalPages = 8;
      }
    }

    if (isMovies) {
      final movies = results
          .map((m) => MovieModel.fromJson(m as Map<String, dynamic>))
          .where((m) => isDateEligibleForFilter(m.releaseDate, filter, nowOverride: now))
          .toList();
      return BrowsePageResult(
        movies: movies,
        page: currentPage,
        totalPages: totalPages,
        totalResults: totalResults,
      );
    } else {
      final tvShows = results
          .map((s) => TVShowModel.fromJson(s as Map<String, dynamic>))
          .where((s) => isDateEligibleForFilter(s.firstAirDate, filter, nowOverride: now))
          .toList();
      return BrowsePageResult(
        tvShows: tvShows,
        page: currentPage,
        totalPages: totalPages,
        totalResults: totalResults,
      );
    }
  }
}

class _MockMovieEntry {
  final MovieModel movie;
  final String language;
  final String country;
  final List<int> providers;
  final bool isCurrent;
  final bool isOtt;
  final bool isUpcoming;

  const _MockMovieEntry({
    required this.movie,
    required this.language,
    required this.country,
    this.providers = const [8],
    this.isCurrent = false,
    this.isOtt = true,
    this.isUpcoming = false,
  });
}

class _MockTVEntry {
  final TVShowModel tvShow;
  final String language;
  final String country;
  final List<int> providers;
  final bool isCurrent;
  final bool isOtt;
  final bool isUpcoming;

  const _MockTVEntry({
    required this.tvShow,
    required this.language,
    required this.country,
    this.providers = const [8],
    this.isCurrent = false,
    this.isOtt = true,
    this.isUpcoming = false,
  });
}

class MockBrowseRemoteDataSourceImpl implements BrowseRemoteDataSource {
  Future<void> _simulateDelay() =>
      Future.delayed(const Duration(milliseconds: 300));

  @override
  Future<List<Genre>> getGenres(BrowseMediaType mediaType) async {
    return BrowseCatalog.defaultGenresFor(mediaType);
  }

  @override
  Future<BrowsePageResult> discover(BrowseFilter filter, {int page = 1}) async {
    await _simulateDelay();

    if (filter.mediaType == BrowseMediaType.movies) {
      var list = _mockMovies.where((entry) {
        if (filter.preset == BrowsePreset.current && !entry.isCurrent) {
          return false;
        }
        if (filter.preset == BrowsePreset.ott && !entry.isOtt) {
          return false;
        }
        if (filter.preset == BrowsePreset.upcoming && !entry.isUpcoming) {
          return false;
        }
        if (filter.preset == BrowsePreset.topRated &&
            entry.movie.voteAverage < 8.0) {
          return false;
        }
        if (filter.genreIds.isNotEmpty &&
            !filter.genreIds.every((id) => entry.movie.genreIds.contains(id))) {
          return false;
        }
        if (filter.languageCode != null &&
            !filter.languageCode!.split('|').contains(entry.language)) {
          return false;
        }
        if (filter.countryCode != null &&
            !filter.countryCode!.split('|').contains(entry.country)) {
          return false;
        }
        if (filter.watchProviderId != null &&
            !entry.providers.contains(filter.watchProviderId)) {
          return false;
        }
        if (filter.minRating != null &&
            entry.movie.voteAverage < filter.minRating!) {
          return false;
        }
        if (filter.yearRangeId != null &&
            !_matchesYearRange(entry.movie.releaseDate, filter.yearRangeId!)) {
          return false;
        }
        return true;
      }).toList();

      list.sort((a, b) {
        switch (filter.sortBy) {
          case BrowseSortBy.voteAverageDesc:
            return b.movie.voteAverage.compareTo(a.movie.voteAverage);
          case BrowseSortBy.releaseDateDesc:
            return (b.movie.releaseDate ?? '')
                .compareTo(a.movie.releaseDate ?? '');
          case BrowseSortBy.popularityDesc:
          case BrowseSortBy.voteCountDesc:
          case BrowseSortBy.revenueDesc:
            return b.movie.voteAverage.compareTo(a.movie.voteAverage);
        }
      });

      final movies = list.map((e) => e.movie).toList();
      return BrowsePageResult(
        movies: page == 1 ? movies : const [],
        page: page,
        totalPages: 1,
        totalResults: movies.length,
      );
    } else {
      var list = _mockTvShows.where((entry) {
        if (filter.preset == BrowsePreset.current && !entry.isCurrent) {
          return false;
        }
        if (filter.preset == BrowsePreset.ott && !entry.isOtt) {
          return false;
        }
        if (filter.preset == BrowsePreset.upcoming && !entry.isUpcoming) {
          return false;
        }
        if (filter.preset == BrowsePreset.topRated &&
            entry.tvShow.voteAverage < 8.2) {
          return false;
        }
        if (filter.genreIds.isNotEmpty &&
            !filter.genreIds
                .every((id) => entry.tvShow.genreIds.contains(id))) {
          return false;
        }
        if (filter.languageCode != null &&
            !filter.languageCode!.split('|').contains(entry.language)) {
          return false;
        }
        if (filter.countryCode != null &&
            !filter.countryCode!.split('|').contains(entry.country)) {
          return false;
        }
        if (filter.watchProviderId != null &&
            !entry.providers.contains(filter.watchProviderId)) {
          return false;
        }
        if (filter.minRating != null &&
            entry.tvShow.voteAverage < filter.minRating!) {
          return false;
        }
        if (filter.yearRangeId != null &&
            !_matchesYearRange(
                entry.tvShow.firstAirDate, filter.yearRangeId!)) {
          return false;
        }
        return true;
      }).toList();

      list.sort((a, b) {
        switch (filter.sortBy) {
          case BrowseSortBy.voteAverageDesc:
            return b.tvShow.voteAverage.compareTo(a.tvShow.voteAverage);
          case BrowseSortBy.releaseDateDesc:
            return (b.tvShow.firstAirDate ?? '')
                .compareTo(a.tvShow.firstAirDate ?? '');
          case BrowseSortBy.popularityDesc:
          case BrowseSortBy.voteCountDesc:
          case BrowseSortBy.revenueDesc:
            return b.tvShow.voteAverage.compareTo(a.tvShow.voteAverage);
        }
      });

      final shows = list.map((e) => e.tvShow).toList();
      return BrowsePageResult(
        tvShows: page == 1 ? shows : const [],
        page: page,
        totalPages: 1,
        totalResults: shows.length,
      );
    }
  }

  bool _matchesYearRange(String? dateStr, String rangeId) {
    if (dateStr == null || dateStr.length < 4) return false;
    final range = BrowseCatalog.yearRangeById(rangeId);
    if (range == null) return true;
    final year = int.tryParse(dateStr.substring(0, 4));
    if (year == null) return false;
    final startYear =
        range.startDate != null ? int.tryParse(range.startDate!.substring(0, 4)) : null;
    final endYear =
        range.endDate != null ? int.tryParse(range.endDate!.substring(0, 4)) : null;
    if (startYear != null && year < startYear) return false;
    if (endYear != null && year > endYear) return false;
    return true;
  }

  static final List<_MockMovieEntry> _mockMovies = [
    const _MockMovieEntry(
      movie: MovieModel(
        id: 27205,
        title: 'Inception',
        overview: 'Cobb, a skilled thief who steals secrets from deep within the subconscious, is offered a chance at redemption.',
        posterPath: '/o0q4rfcc3CT9e2wzJuRv7SEZ7jF.jpg',
        backdropPath: '/8Zuzn22Aq4ny97o27iH251I1wJ7.jpg',
        releaseDate: '2010-07-15',
        voteAverage: 8.4,
        genreIds: [28, 878, 12],
      ),
      language: 'en',
      country: 'US',
      providers: [8, 1899],
      isOtt: true,
    ),
    const _MockMovieEntry(
      movie: MovieModel(
        id: 157336,
        title: 'Interstellar',
        overview: 'Explorers travel through a wormhole in space in an attempt to ensure humanity\'s survival.',
        posterPath: '/gEU2QniE6E7vNIvXTLM3OI2C56A.jpg',
        backdropPath: '/p2ss06m25Im7Z18C2PLsuZg4Fc8.jpg',
        releaseDate: '2014-11-05',
        voteAverage: 8.4,
        genreIds: [12, 18, 878],
      ),
      language: 'en',
      country: 'US',
      providers: [9, 531],
      isOtt: true,
    ),
    const _MockMovieEntry(
      movie: MovieModel(
        id: 496243,
        title: 'Parasite',
        overview: 'All unemployed, Ki-taek\'s family takes peculiar interest in the wealthy Parks for their livelihood.',
        posterPath: '/7IiTT10mX0gSS9axNV3xR5U45Es.jpg',
        backdropPath: '/tuFaF74B4A45w3wJ1vH47j819r5.jpg',
        releaseDate: '2019-05-30',
        voteAverage: 8.5,
        genreIds: [35, 18, 53],
      ),
      language: 'ko',
      country: 'KR',
      providers: [15, 1899, 11],
      isOtt: true,
    ),
    const _MockMovieEntry(
      movie: MovieModel(
        id: 129,
        title: 'Spirited Away',
        overview: 'A young girl becomes trapped in a strange new world of spirits and must find courage to free her family.',
        posterPath: '/393mh1e064Fiy8fv75g5SZZTLpt.jpg',
        backdropPath: '/Ab8ZbvFSVOeAWuH6xZ2WJW07e48.jpg',
        releaseDate: '2001-07-20',
        voteAverage: 8.5,
        genreIds: [14, 16, 10751],
      ),
      language: 'ja',
      country: 'JP',
      providers: [1899, 8],
      isOtt: true,
    ),
    const _MockMovieEntry(
      movie: MovieModel(
        id: 155,
        title: 'The Dark Knight',
        overview: 'Batman raises the stakes in his war on crime as the Joker unleashes chaos on Gotham.',
        posterPath: '/qJ2tWGB252r77G8Xhp7XLMQAxCD.jpg',
        backdropPath: '/nMKdUU7Pauqqg4iWDv0r1kgRzGB.jpg',
        releaseDate: '2008-07-16',
        voteAverage: 8.5,
        genreIds: [18, 28, 80, 53],
      ),
      language: 'en',
      country: 'US',
      providers: [1899, 8],
      isOtt: true,
    ),
    const _MockMovieEntry(
      movie: MovieModel(
        id: 238,
        title: 'The Godfather',
        overview: 'The aging patriarch of an organized crime dynasty transfers control of his clandestine empire to his reluctant son.',
        posterPath: '/3bhkrj6PMMmSt9vP0tEyp00D4TY.jpg',
        backdropPath: '/tmU7GeKVXm6Sq5spaceWPPw6Cc65.jpg',
        releaseDate: '1972-03-14',
        voteAverage: 8.7,
        genreIds: [18, 80],
      ),
      language: 'en',
      country: 'US',
      providers: [531, 9],
      isOtt: true,
    ),
    const _MockMovieEntry(
      movie: MovieModel(
        id: 577922,
        title: 'Tenet',
        overview: 'Armed with only one word - Tenet - the Protagonist journeys through a twilight world of international espionage.',
        posterPath: '/a56Ifkkg5z4hb5IO2xrFFRLrznn.jpg',
        backdropPath: '/wZrx8jA51nEQ34eH5n444zsQ6Rt.jpg',
        releaseDate: '2025-08-22',
        voteAverage: 7.4,
        genreIds: [28, 878, 53],
      ),
      language: 'en',
      country: 'GB',
      providers: [8, 9],
      isCurrent: false,
      isOtt: true,
    ),
    const _MockMovieEntry(
      movie: MovieModel(
        id: 787699,
        title: 'RRR',
        overview: 'A fearless revolutionary and an officer in the British force forge an unforgettable bond.',
        posterPath: '/nEufeZlyAOLqO2brrs0yeF1lgXO.jpg',
        backdropPath: '/xDMIl84Qo5Tsu62c9DGWhmPI6A.jpg',
        releaseDate: '2022-03-24',
        voteAverage: 7.8,
        genreIds: [28, 18, 36],
      ),
      language: 'te',
      country: 'IN',
      providers: [8, 337],
      isOtt: true,
    ),
    const _MockMovieEntry(
      movie: MovieModel(
        id: 244,
        title: 'Whiplash',
        overview: 'Under the direction of a ruthless instructor, a talented young drummer pursues perfection at any cost.',
        posterPath: '/7ry4w4l05c7Eq7LU6j4ofUFgsiA.jpg',
        backdropPath: '/6A771v4729g64Cwzrrn8617560V.jpg',
        releaseDate: '2014-10-10',
        voteAverage: 8.4,
        genreIds: [18, 10402],
      ),
      language: 'en',
      country: 'US',
      providers: [8, 350],
      isCurrent: false,
      isOtt: true,
    ),
    const _MockMovieEntry(
      movie: MovieModel(
        id: 693134,
        title: 'Dune: Part Two',
        overview: 'Follow the mythic journey of Paul Atreides as he unites with Chani and the Fremen while seeking revenge.',
        posterPath: '/1pdfLvkbY9ohJlCjQH2CZjjYVvJ.jpg',
        backdropPath: '/xOMo8BRK7PfcJv9JCnx7s5hj0PX.jpg',
        releaseDate: '2026-12-01',
        voteAverage: 8.3,
        genreIds: [878, 12, 18],
      ),
      language: 'en',
      country: 'US',
      providers: [1899, 9],
      isCurrent: true,
      isOtt: false,
      isUpcoming: false,
    ),
    const _MockMovieEntry(
      movie: MovieModel(
        id: 533535,
        title: 'Deadpool & Wolverine',
        overview: 'A listless Wade Wilson toils away in civilian life until a threat forces him back into action.',
        posterPath: '/8cdWjvZQUExUUTzyp4t6EDMubfO.jpg',
        backdropPath: '/yDHYTfA3R0jFYba16jBB1ef8oIt.jpg',
        releaseDate: '2027-02-14',
        voteAverage: 7.7,
        genreIds: [28, 35, 878],
      ),
      language: 'en',
      country: 'US',
      providers: [337],
      isCurrent: false,
      isOtt: false,
      isUpcoming: true,
    ),
    const _MockMovieEntry(
      movie: MovieModel(
        id: 1185528,
        title: 'Manjummel Boys',
        overview: 'A group of friends from Kochi travel to Kodaikanal and face a harrowing rescue inside the Guna Caves.',
        posterPath: '/4m1Au3YkjqsxF8iwQy0fPYSxE0h.jpg',
        backdropPath: '/9Y3v4P5r2nR2G7e5s3uX2h3x6W.jpg',
        releaseDate: '2026-09-20',
        voteAverage: 8.3,
        genreIds: [12, 18, 53],
      ),
      language: 'ml',
      country: 'IN',
      providers: [337],
      isCurrent: false,
      isOtt: true,
      isUpcoming: false,
    ),
    const _MockMovieEntry(
      movie: MovieModel(
        id: 1161802,
        title: '12th Fail',
        overview: 'Based on the true story of IPS officer Manoj Kumar Sharma who overcame extreme poverty to restart his academic journey.',
        posterPath: '/eebUPRI4Z5e1Z7Hev4JZawM2d1A.jpg',
        backdropPath: '/j9eYl1vrG5q8R1D9Z3Z3h3Q5Q5N.jpg',
        releaseDate: '2026-08-15',
        voteAverage: 8.4,
        genreIds: [18],
      ),
      language: 'hi',
      country: 'IN',
      providers: [337],
      isCurrent: false,
      isOtt: true,
      isUpcoming: false,
    ),
  ];

  static final List<_MockTVEntry> _mockTvShows = [
    const _MockTVEntry(
      tvShow: TVShowModel(
        id: 1396,
        name: 'Breaking Bad',
        overview: 'A chemistry teacher diagnosed with cancer turns to manufacturing methamphetamine to secure his family\'s future.',
        posterPath: '/ztkUQVk6e9uH415vA6gHYAcqHG1.jpg',
        backdropPath: '/9faAn1mg5ty2nTHTdev7KF4chRk.jpg',
        firstAirDate: '2008-01-20',
        voteAverage: 8.9,
        genreIds: [18, 80],
      ),
      language: 'en',
      country: 'US',
      providers: [8],
      isOtt: true,
    ),
    const _MockTVEntry(
      tvShow: TVShowModel(
        id: 66732,
        name: 'Stranger Things',
        overview: 'When a young boy vanishes, a small town uncovers a mystery involving secret experiments and supernatural forces.',
        posterPath: '/49WJfeN0mhmN3IP4674gRzvFkU4.jpg',
        backdropPath: '/56v2DnL5aKuIMXLIUry67kJuQ24.jpg',
        firstAirDate: '2025-11-26',
        voteAverage: 8.6,
        genreIds: [18, 10765, 9648],
      ),
      language: 'en',
      country: 'US',
      providers: [8],
      isCurrent: true,
      isOtt: true,
    ),
    const _MockTVEntry(
      tvShow: TVShowModel(
        id: 93405,
        name: 'Squid Game',
        overview: 'Hundreds of cash-strapped players accept a strange invitation to compete in children\'s games for a tempting prize.',
        posterPath: '/dDlEmu3EZ0Pgg93K2SVNLCjCSvE.jpg',
        backdropPath: '/oaGvjB0DvdhXhOAuADfHb261ZHa.jpg',
        firstAirDate: '2024-12-26',
        voteAverage: 7.9,
        genreIds: [10759, 9648, 18],
      ),
      language: 'ko',
      country: 'KR',
      providers: [8],
      isCurrent: true,
      isOtt: true,
    ),
    const _MockTVEntry(
      tvShow: TVShowModel(
        id: 100088,
        name: 'The Last of Us',
        overview: 'Joel and Ellie embark on a brutal journey across a post-pandemic America.',
        posterPath: '/uKvH5j205H7A217XZ489g35K7ds.jpg',
        backdropPath: '/uDgy6hyPd62jScw69Ty0t6qCj6n.jpg',
        firstAirDate: '2025-04-13',
        voteAverage: 8.6,
        genreIds: [18, 10759, 10765],
      ),
      language: 'en',
      country: 'US',
      providers: [1899],
      isCurrent: true,
      isOtt: true,
    ),
    const _MockTVEntry(
      tvShow: TVShowModel(
        id: 139362,
        name: 'The Bear',
        overview: 'A young chef from the fine dining world returns to Chicago to run his family sandwich shop.',
        posterPath: '/545xR5yB53jZqF7eW5zI1mJbM7Q.jpg',
        backdropPath: '/366914569c7eZ9vM839qD9Y3t3w.jpg',
        firstAirDate: '2024-06-27',
        voteAverage: 8.5,
        genreIds: [18, 35],
      ),
      language: 'en',
      country: 'US',
      providers: [15, 337],
      isOtt: true,
    ),
    const _MockTVEntry(
      tvShow: TVShowModel(
        id: 19885,
        name: 'Sherlock',
        overview: 'A modern update finds the famous sleuth and his doctor partner solving crime in 21st century London.',
        posterPath: '/f9z31Y1o7Tz31Y1o7Tz31Y1o7Tz.jpg',
        backdropPath: '/5A771v4729g64Cwzrrn8617560V.jpg',
        firstAirDate: '2010-07-25',
        voteAverage: 8.5,
        genreIds: [18, 9648, 80],
      ),
      language: 'en',
      country: 'GB',
      providers: [9, 8],
      isOtt: true,
    ),
    const _MockTVEntry(
      tvShow: TVShowModel(
        id: 95479,
        name: 'Jujutsu Kaisen',
        overview: 'Idly indulging in baseless paranormal activities with the Occult Club, high schooler Yuuji Itadori\'s life changes.',
        posterPath: '/hFWP5HkbVEe40hrXgtCeQxoccHE.jpg',
        backdropPath: '/gmECX1DvFgdUPjtio2zaL8BPYPu.jpg',
        firstAirDate: '2026-01-15',
        voteAverage: 8.6,
        genreIds: [16, 10759, 10765],
      ),
      language: 'ja',
      country: 'JP',
      providers: [283, 8],
      isCurrent: false,
      isOtt: true,
      isUpcoming: true,
    ),
    const _MockTVEntry(
      tvShow: TVShowModel(
        id: 76341,
        name: 'The Boys',
        overview: 'A dark take on what happens when superheroes abuse their superpowers rather than use them for good.',
        posterPath: '/7g1xUrA36g69614cM5z076Fp9Yy.jpg',
        backdropPath: '/n9WDX14364z8msh19fS9b08f4yA.jpg',
        firstAirDate: '2024-06-13',
        voteAverage: 8.5,
        genreIds: [10759, 10765],
      ),
      language: 'en',
      country: 'US',
      providers: [9],
      isOtt: true,
    ),
  ];
}

class DynamicBrowseRemoteDataSourceImpl implements BrowseRemoteDataSource {
  final ApiClient _apiClient;
  late final BrowseRemoteDataSource _realDataSource;
  late final BrowseRemoteDataSource _mockDataSource;

  DynamicBrowseRemoteDataSourceImpl(this._apiClient) {
    _realDataSource = BrowseRemoteDataSourceImpl(_apiClient);
    _mockDataSource = MockBrowseRemoteDataSourceImpl();
  }

  BrowseRemoteDataSource get _activeDataSource {
    final envKey = dotenv.env['TMDB_API_KEY'] ?? '';
    final hasKey = envKey.trim().isNotEmpty;
    return hasKey ? _realDataSource : _mockDataSource;
  }

  @override
  Future<BrowsePageResult> discover(BrowseFilter filter, {int page = 1}) =>
      _activeDataSource.discover(filter, page: page);

  @override
  Future<List<Genre>> getGenres(BrowseMediaType mediaType) =>
      _activeDataSource.getGenres(mediaType);
}

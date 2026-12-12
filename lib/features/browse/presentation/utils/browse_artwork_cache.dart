import '../../domain/entities/browse_catalog.dart';
import '../../domain/entities/browse_collection.dart';
import '../../domain/entities/browse_filter.dart';
import '../../domain/entities/browse_page_result.dart';
import '../../domain/repositories/browse_repository.dart';
import '../../../movies/domain/entities/genre.dart';

class BrowseCollectionMeta {
  final String? backdropPath;
  final List<String> previewPosters;
  final String? featuredTitle;
  final String? featuredOverview;
  final double? featuredRating;
  final String? featuredYear;

  const BrowseCollectionMeta({
    this.backdropPath,
    this.previewPosters = const [],
    this.featuredTitle,
    this.featuredOverview,
    this.featuredRating,
    this.featuredYear,
  });
}

class _MediaVisual {
  final int id;
  final String title;
  final String overview;
  final String? backdropPath;
  final String? posterPath;
  final double voteAverage;
  final int? year;
  final List<int> genreIds;

  const _MediaVisual({
    required this.id,
    required this.title,
    required this.overview,
    required this.backdropPath,
    required this.posterPath,
    required this.voteAverage,
    required this.year,
    required this.genreIds,
  });
}

class BrowseArtworkCache {
  final BrowseRepository _repository;
  final Map<String, BrowseCollectionMeta> _cache = {};
  final Set<BrowseMediaType> _loadedTypes = {};
  final Map<BrowseMediaType, Future<bool>> _inFlight = {};

  BrowseArtworkCache(this._repository);

  BrowseCollectionMeta? metaFor(
    BrowseMediaType mediaType,
    String collectionId, {
    String? countryCode,
    String? languageCode,
  }) {
    if ((countryCode != null && countryCode.isNotEmpty) ||
        (languageCode != null && languageCode.isNotEmpty)) {
      final scopedKey =
          '${mediaType.name}_${collectionId}_c${countryCode ?? ''}_l${languageCode ?? ''}';
      if (_cache.containsKey(scopedKey)) {
        return _cache[scopedKey];
      }
    }
    return _cache['${mediaType.name}_$collectionId'];
  }

  BrowseCollectionConfig enrich(
    BrowseCollectionConfig config,
    BrowseMediaType mediaType, {
    String? countryCode,
    String? languageCode,
  }) {
    final meta = metaFor(
      mediaType,
      config.id,
      countryCode: countryCode,
      languageCode: languageCode,
    );
    if (meta == null) return config;
    return config.copyWith(
      backdropPath: meta.backdropPath,
      previewPosters: meta.previewPosters,
      featuredTitle: meta.featuredTitle,
      featuredOverview: meta.featuredOverview,
      featuredRating: meta.featuredRating,
      featuredYear: meta.featuredYear,
    );
  }

  Future<bool> loadReleasesFor(
    BrowseMediaType mediaType, {
    String? countryCode,
    String? languageCode,
  }) async {
    final normCountry = (countryCode != null && countryCode.isNotEmpty) ? countryCode : null;
    final normLang = (languageCode != null && languageCode.isNotEmpty) ? languageCode : null;
    if (normCountry == null && normLang == null) {
      return false;
    }

    final releases = BrowseCollectionConfig.releaseCollections(
      mediaType,
      countryCode: normCountry,
      languageCode: normLang,
    );

    final suffix = '_c${normCountry ?? ''}_l${normLang ?? ''}';
    final pending = releases
        .where((r) => !_cache.containsKey('${mediaType.name}_${r.id}$suffix'))
        .toList();
    if (pending.isEmpty) return false;

    var added = false;
    await Future.wait(
      pending.map((r) async {
        try {
          final result = await _repository.discover(r.baseFilter, page: 1);
          final visuals = _extractVisuals(result, mediaType);
          if (visuals.isNotEmpty) {
            final meta = _buildMeta(visuals);
            if (meta != null) {
              _cache['${mediaType.name}_${r.id}$suffix'] = meta;
              added = true;
            }
          }
        } catch (_) {}
      }),
    );
    return added;
  }

  Future<bool> loadForMediaType(
    BrowseMediaType mediaType, {
    List<Genre>? genres,
  }) {
    if (_loadedTypes.contains(mediaType)) {
      return Future.value(false);
    }
    return _inFlight.putIfAbsent(
      mediaType,
      () => _fetchAndPopulate(mediaType, genres: genres).whenComplete(() {
        _inFlight.remove(mediaType);
      }),
    );
  }

  Future<bool> _fetchAndPopulate(
    BrowseMediaType mediaType, {
    List<Genre>? genres,
  }) async {
    final releases = BrowseCollectionConfig.releaseCollections(mediaType);

    // Languages that also provide representative imagery for their home country.
    const languageToCountry = <String, String>{
      'ko': 'KR',
      'ja': 'JP',
      'hi': 'IN',
      'es': 'ES',
      'fr': 'FR',
      'de': 'DE',
      'it': 'IT',
      'tr': 'TR',
      'th': 'TH',
      'zh': 'CN',
      'pt': 'BR',
    };

    const extraLanguages = <String>['ta', 'te', 'ml', 'ar', 'id', 'pl'];
    const extraCountries = <String>['GB', 'CA', 'AU', 'MX', 'SE', 'DK'];
    const extraEras = <String>['1990s', 'classic'];

    final futures = <Future<void>>[];
    final poolById = <int, _MediaVisual>{};
    final directResults = <String, List<_MediaVisual>>{};

    Future<void> fetchTarget(String id, BrowseFilter filter) async {
      try {
        final result = await _repository.discover(filter, page: 1);
        final visuals = _extractVisuals(result, mediaType);
        if (visuals.isNotEmpty) {
          directResults[id] = visuals;
          for (final item in visuals) {
            poolById.putIfAbsent(item.id, () => item);
          }
        }
      } catch (_) {
        // Ignore individual fetch errors so other shelves still get imagery.
      }
    }

    for (final r in releases) {
      futures.add(fetchTarget(r.id, r.baseFilter));
    }
    futures.add(
      fetchTarget(
        'imdb_top_250',
        BrowseFilter(
          mediaType: mediaType,
          preset: BrowsePreset.topRated,
          minRating: 8.0,
          minVoteCount: 3000,
          sortBy: BrowseSortBy.voteAverageDesc,
        ),
      ),
    );
    for (final langCode in [...languageToCountry.keys, ...extraLanguages]) {
      futures.add(
        fetchTarget(
          'lang_$langCode',
          BrowseFilter(
            mediaType: mediaType,
            preset: BrowsePreset.explore,
            languageCode: langCode,
          ),
        ),
      );
    }
    for (final countryCode in extraCountries) {
      futures.add(
        fetchTarget(
          'country_$countryCode',
          BrowseFilter(
            mediaType: mediaType,
            preset: BrowsePreset.explore,
            countryCode: countryCode,
          ),
        ),
      );
    }
    for (final eraId in extraEras) {
      futures.add(
        fetchTarget(
          'year_$eraId',
          BrowseFilter(
            mediaType: mediaType,
            preset: BrowsePreset.explore,
            yearRangeId: eraId,
          ),
        ),
      );
    }

    await Future.wait(futures);

    final pool = poolById.values.toList();
    if (pool.isEmpty) {
      return false;
    }

    final usedBackdrops = <String>{};

    // 1. Releases & Platforms & directly fetched Eras/Languages/Countries
    for (final entry in directResults.entries) {
      final meta = _buildMeta(entry.value, usedBackdrops: usedBackdrops);
      if (meta != null) {
        _cache['${mediaType.name}_${entry.key}'] = meta;
      }
    }

    // 2. Mirror language cinema visuals to matching countries if not already set
    for (final pair in languageToCountry.entries) {
      final countryKey = '${mediaType.name}_country_${pair.value}';
      if (!_cache.containsKey(countryKey)) {
        final list = directResults['lang_${pair.key}'];
        if (list != null && list.isNotEmpty) {
          final meta = _buildMeta(list);
          if (meta != null) {
            _cache[countryKey] = meta;
          }
        }
      }
    }

    // 3. English & United States fallback from top popular/trending pool
    final englishKey = '${mediaType.name}_lang_en';
    if (!_cache.containsKey(englishKey)) {
      final releaseItems = directResults['trending'] ?? directResults['ott'] ?? pool;
      final meta = _buildMeta(releaseItems, usedBackdrops: usedBackdrops);
      if (meta != null) _cache[englishKey] = meta;
    }
    final usKey = '${mediaType.name}_country_US';
    if (!_cache.containsKey(usKey)) {
      final releaseItems = directResults['current'] ?? directResults['trending'] ?? pool;
      final meta = _buildMeta(releaseItems, usedBackdrops: usedBackdrops);
      if (meta != null) _cache[usKey] = meta;
    }

    // 4. Genres derived from the pool with backdrop deduplication
    final activeGenres = genres ?? BrowseCatalog.defaultGenresFor(mediaType);
    for (final genre in activeGenres) {
      final matching = pool.where((item) => item.genreIds.contains(genre.id)).toList();
      if (matching.isNotEmpty) {
        final meta = _buildMeta(matching, usedBackdrops: usedBackdrops);
        if (meta != null) {
          _cache['${mediaType.name}_genre_${genre.id}'] = meta;
        }
      }
    }

    // 5. Ratings & Remaining Eras derived from the pool
    void assignFiltered(String id, bool Function(_MediaVisual) test) {
      final key = '${mediaType.name}_$id';
      if (_cache.containsKey(key)) return;
      final matching = pool.where(test).toList();
      if (matching.isNotEmpty) {
        final meta = _buildMeta(matching, usedBackdrops: usedBackdrops);
        if (meta != null) _cache[key] = meta;
      }
    }

    assignFiltered('rating_85', (v) => v.voteAverage >= 8.5);
    assignFiltered('rating_80', (v) => v.voteAverage >= 8.0);

    for (final yr in BrowseCatalog.yearRanges) {
      final startYear =
          yr.startDate != null ? int.tryParse(yr.startDate!.substring(0, 4)) : null;
      final endYear =
          yr.endDate != null ? int.tryParse(yr.endDate!.substring(0, 4)) : null;
      assignFiltered('year_${yr.id}', (v) {
        final y = v.year;
        if (y == null) return false;
        if (startYear != null && y < startYear) return false;
        if (endYear != null && y > endYear) return false;
        return true;
      });
    }

    _loadedTypes.add(mediaType);
    return true;
  }

  List<_MediaVisual> _extractVisuals(
    BrowsePageResult result,
    BrowseMediaType mediaType,
  ) {
    if (mediaType == BrowseMediaType.movies) {
      return result.movies
          .map(
            (m) => _MediaVisual(
              id: m.id,
              title: m.title,
              overview: m.overview,
              backdropPath: m.backdropPath,
              posterPath: m.posterPath,
              voteAverage: m.voteAverage,
              year: _parseYear(m.releaseDate),
              genreIds: m.genreIds,
            ),
          )
          .toList();
    }
    return result.tvShows
        .map(
          (s) => _MediaVisual(
            id: s.id,
            title: s.name,
            overview: s.overview,
            backdropPath: s.backdropPath,
            posterPath: s.posterPath,
            voteAverage: s.voteAverage,
            year: _parseYear(s.firstAirDate),
            genreIds: s.genreIds,
          ),
        )
        .toList();
  }

  int? _parseYear(String? dateStr) {
    if (dateStr == null || dateStr.length < 4) return null;
    return int.tryParse(dateStr.substring(0, 4));
  }

  BrowseCollectionMeta? _buildMeta(
    List<_MediaVisual> items, {
    Set<String>? usedBackdrops,
  }) {
    if (items.isEmpty) return null;

    _MediaVisual? primary;
    if (usedBackdrops != null) {
      for (final item in items) {
        final bp = item.backdropPath;
        if (bp != null && bp.isNotEmpty && !usedBackdrops.contains(bp)) {
          primary = item;
          usedBackdrops.add(bp);
          break;
        }
      }
    }

    primary ??= items.where((i) => i.backdropPath != null && i.backdropPath!.isNotEmpty).firstOrNull ??
        items.first;

    final posters = <String>[];
    for (final item in items) {
      final pp = item.posterPath;
      if (pp != null && pp.isNotEmpty && !posters.contains(pp)) {
        posters.add(pp);
        if (posters.length >= 3) break;
      }
    }

    return BrowseCollectionMeta(
      backdropPath: primary.backdropPath,
      previewPosters: posters,
      featuredTitle: primary.title,
      featuredOverview: primary.overview,
      featuredRating: primary.voteAverage,
      featuredYear: primary.year?.toString(),
    );
  }
}

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/browse_filter.dart';
import '../../domain/repositories/browse_repository.dart';
import 'browse_state.dart';

class BrowseCubit extends Cubit<BrowseState> {
  final BrowseRepository _repository;
  int _requestToken = 0;
  bool _genresLoaded = false;

  BrowseCubit(this._repository) : super(const BrowseState());

  Future<void> init({BrowseFilter? initialFilter}) async {
    if (!_genresLoaded) {
      _loadGenres();
    }
    if (initialFilter != null) {
      await applyFilter(initialFilter, forceReload: true);
    } else if (!state.hasLoadedOnce && !state.isLoading) {
      await _fetchPage(page: 1, resetResults: true);
    }
  }

  Future<void> _loadGenres() async {
    _genresLoaded = true;
    try {
      final results = await Future.wait([
        _repository.getGenres(BrowseMediaType.movies),
        _repository.getGenres(BrowseMediaType.tvShows),
      ]);
      if (!isClosed) {
        emit(state.copyWith(
          movieGenres: results[0],
          tvGenres: results[1],
        ));
      }
    } catch (_) {
      // Keeps default genre catalogs on error.
    }
  }

  Future<void> setMediaType(BrowseMediaType mediaType) async {
    if (state.filter.mediaType == mediaType) return;
    // Clear genre IDs on media type switch since TMDB movie & TV genre IDs differ.
    final nextFilter = state.filter.copyWith(
      mediaType: mediaType,
      genreIds: const [],
    );
    await applyFilter(nextFilter, forceReload: true);
  }

  Future<void> setPreset(BrowsePreset preset) async {
    if (state.filter.preset == preset) return;
    final nextFilter = state.filter.copyWith(
      preset: preset,
      sortBy: BrowseFilter.defaultSortForPreset(preset),
    );
    await applyFilter(nextFilter, forceReload: true);
  }

  Future<void> toggleGenre(int genreId) async {
    final current = List<int>.from(state.filter.genreIds);
    if (current.contains(genreId)) {
      current.remove(genreId);
    } else {
      current.add(genreId);
    }
    await applyFilter(state.filter.copyWith(genreIds: current));
  }

  Future<void> setGenres(List<int> genreIds) async {
    await applyFilter(state.filter.copyWith(genreIds: List.unmodifiable(genreIds)));
  }

  Future<void> setLanguage(String? languageCode) async {
    await applyFilter(
      languageCode == null
          ? state.filter.copyWith(clearLanguage: true)
          : state.filter.copyWith(languageCode: languageCode),
    );
  }

  Future<void> setCountry(String? countryCode) async {
    await applyFilter(
      countryCode == null
          ? state.filter.copyWith(clearCountry: true)
          : state.filter.copyWith(countryCode: countryCode),
    );
  }

  Future<void> setWatchProvider(int? providerId) async {
    await applyFilter(
      providerId == null
          ? state.filter.copyWith(clearWatchProvider: true)
          : state.filter.copyWith(watchProviderId: providerId),
    );
  }

  Future<void> setYearRange(String? yearRangeId) async {
    await applyFilter(
      yearRangeId == null
          ? state.filter.copyWith(clearYearRange: true)
          : state.filter.copyWith(yearRangeId: yearRangeId),
    );
  }

  Future<void> setMinRating(double? minRating) async {
    await applyFilter(
      minRating == null
          ? state.filter.copyWith(clearMinRating: true)
          : state.filter.copyWith(minRating: minRating),
    );
  }

  Future<void> setSortBy(BrowseSortBy sortBy) async {
    await applyFilter(state.filter.copyWith(sortBy: sortBy));
  }

  Future<void> resetFilters() async {
    await applyFilter(state.filter.resetSecondaryFilters(), forceReload: true);
  }

  Future<void> applyFilter(BrowseFilter nextFilter, {bool forceReload = false}) async {
    if (!forceReload && nextFilter == state.filter && state.hasLoadedOnce) {
      return;
    }
    emit(state.copyWith(
      filter: nextFilter,
      clearError: true,
    ));
    await _fetchPage(page: 1, resetResults: true);
  }

  Future<void> refresh() async {
    await _fetchPage(page: 1, resetResults: true);
  }

  Future<void> loadMore() async {
    if (state.isLoading || state.isLoadingMore || !state.hasMore) return;
    await _fetchPage(page: state.currentPage + 1, resetResults: false);
  }

  Future<void> _fetchPage({required int page, required bool resetResults}) async {
    final token = ++_requestToken;
    if (resetResults) {
      emit(state.copyWith(
        isLoading: true,
        isLoadingMore: false,
        clearError: true,
      ));
    } else {
      emit(state.copyWith(
        isLoadingMore: true,
        clearError: true,
      ));
    }

    try {
      final result = await _repository.discover(state.filter, page: page);
      if (isClosed || token != _requestToken) return;

      if (state.filter.mediaType == BrowseMediaType.movies) {
        final combined = resetResults
            ? result.movies
            : [...state.movies, ...result.movies];
        final effectiveTotalPages = (!resetResults && result.movies.isEmpty)
            ? result.page
            : result.totalPages;
        emit(state.copyWith(
          movies: combined,
          tvShows: resetResults ? const [] : state.tvShows,
          isLoading: false,
          isLoadingMore: false,
          currentPage: result.page,
          totalPages: effectiveTotalPages,
          totalResults: result.totalResults,
          hasLoadedOnce: true,
          clearError: true,
        ));
      } else {
        final combined = resetResults
            ? result.tvShows
            : [...state.tvShows, ...result.tvShows];
        final effectiveTotalPages = (!resetResults && result.tvShows.isEmpty)
            ? result.page
            : result.totalPages;
        emit(state.copyWith(
          tvShows: combined,
          movies: resetResults ? const [] : state.movies,
          isLoading: false,
          isLoadingMore: false,
          currentPage: result.page,
          totalPages: effectiveTotalPages,
          totalResults: result.totalResults,
          hasLoadedOnce: true,
          clearError: true,
        ));
      }
    } catch (e) {
      if (isClosed || token != _requestToken) return;
      emit(state.copyWith(
        isLoading: false,
        isLoadingMore: false,
        errorMessage: e.toString(),
        hasLoadedOnce: true,
      ));
    }
  }
}

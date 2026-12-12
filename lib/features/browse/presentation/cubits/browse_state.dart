import '../../../movies/domain/entities/genre.dart';
import '../../../movies/domain/entities/movie.dart';
import '../../../tv_shows/domain/entities/tv_show.dart';
import '../../domain/entities/browse_catalog.dart';
import '../../domain/entities/browse_filter.dart';

class BrowseState {
  final BrowseFilter filter;
  final List<Movie> movies;
  final List<TVShow> tvShows;
  final List<Genre> movieGenres;
  final List<Genre> tvGenres;
  final bool isLoading;
  final bool isLoadingMore;
  final String? errorMessage;
  final int currentPage;
  final int totalPages;
  final int totalResults;
  final bool hasLoadedOnce;

  const BrowseState({
    this.filter = const BrowseFilter(),
    this.movies = const [],
    this.tvShows = const [],
    this.movieGenres = BrowseCatalog.defaultMovieGenres,
    this.tvGenres = BrowseCatalog.defaultTvGenres,
    this.isLoading = false,
    this.isLoadingMore = false,
    this.errorMessage,
    this.currentPage = 1,
    this.totalPages = 1,
    this.totalResults = 0,
    this.hasLoadedOnce = false,
  });

  List<Genre> get activeGenres =>
      filter.mediaType == BrowseMediaType.movies ? movieGenres : tvGenres;

  bool get hasMore => currentPage < totalPages;

  bool get isEmpty => filter.mediaType == BrowseMediaType.movies
      ? movies.isEmpty
      : tvShows.isEmpty;

  int get itemCount => filter.mediaType == BrowseMediaType.movies
      ? movies.length
      : tvShows.length;

  BrowseState copyWith({
    BrowseFilter? filter,
    List<Movie>? movies,
    List<TVShow>? tvShows,
    List<Genre>? movieGenres,
    List<Genre>? tvGenres,
    bool? isLoading,
    bool? isLoadingMore,
    String? errorMessage,
    bool clearError = false,
    int? currentPage,
    int? totalPages,
    int? totalResults,
    bool? hasLoadedOnce,
  }) {
    return BrowseState(
      filter: filter ?? this.filter,
      movies: movies ?? this.movies,
      tvShows: tvShows ?? this.tvShows,
      movieGenres: movieGenres ?? this.movieGenres,
      tvGenres: tvGenres ?? this.tvGenres,
      isLoading: isLoading ?? this.isLoading,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      currentPage: currentPage ?? this.currentPage,
      totalPages: totalPages ?? this.totalPages,
      totalResults: totalResults ?? this.totalResults,
      hasLoadedOnce: hasLoadedOnce ?? this.hasLoadedOnce,
    );
  }
}

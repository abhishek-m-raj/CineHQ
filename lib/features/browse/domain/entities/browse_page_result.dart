import '../../../movies/domain/entities/movie.dart';
import '../../../tv_shows/domain/entities/tv_show.dart';

class BrowsePageResult {
  final List<Movie> movies;
  final List<TVShow> tvShows;
  final int page;
  final int totalPages;
  final int totalResults;

  const BrowsePageResult({
    this.movies = const [],
    this.tvShows = const [],
    required this.page,
    required this.totalPages,
    required this.totalResults,
  });

  bool get hasMore => page < totalPages;
}

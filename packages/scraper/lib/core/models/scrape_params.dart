class MovieScrapeParams {
  final int tmdbId;
  final String title;
  final String releaseDate;
  final String? imdbId;

  const MovieScrapeParams({
    required this.tmdbId,
    required this.title,
    required this.releaseDate,
    this.imdbId,
  });
}

class TvScrapeParams {
  final int tmdbId;
  final String title;
  final int season;
  final int episode;
  final String firstAirDate;
  final String? imdbId;

  const TvScrapeParams({
    required this.tmdbId,
    required this.title,
    required this.season,
    required this.episode,
    required this.firstAirDate,
    this.imdbId,
  });
}

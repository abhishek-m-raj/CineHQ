import 'models/scrape_result.dart';

abstract class BaseScraper {
  Future<ScrapeResult> scrapeMovie({
    required int tmdbId,
    required String title,
    required String releaseDate,
    String? imdbId,
  });

  Future<ScrapeResult> scrapeTVShow({
    required int tmdbId,
    required String title,
    required int season,
    required int episode,
    required String firstAirDate,
    String? imdbId,
  });
}

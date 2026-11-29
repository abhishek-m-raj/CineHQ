import 'package:scraper/core/base_scraper.dart';
import 'package:scraper/core/models/scrape_result.dart';
import 'package:scraper/core/utils/browser_scraper.dart';
import 'package:scraper/core/utils/logging.dart';
import 'constants.dart';

class CineSrcScraper extends BaseScraper {
  final void Function(String)? log;

  CineSrcScraper({this.log});

  void _printLog(String msg) {
    log?.call(msg);
    LoggerService.logInfo(msg);
  }

  @override
  Future<ScrapeResult> scrapeMovie({
    required int tmdbId,
    required String title,
    required String releaseDate,
    String? imdbId,
  }) async {
    final embedUrl = '${CineSrcConstants.main}/embed/movie/$tmdbId';
    _printLog('[CineSrc] Fetching stream from: $embedUrl');
    return await BrowserScraper.scrape(embedUrl, 'cinesrc', log: log);
  }

  @override
  Future<ScrapeResult> scrapeTVShow({
    required int tmdbId,
    required String title,
    required int season,
    required int episode,
    required String firstAirDate,
    String? imdbId,
  }) async {
    final embedUrl = '${CineSrcConstants.main}/embed/tv/$tmdbId?s=$season&e=$episode';
    _printLog('[CineSrc] Fetching stream from: $embedUrl');
    return await BrowserScraper.scrape(embedUrl, 'cinesrc', log: log);
  }
}

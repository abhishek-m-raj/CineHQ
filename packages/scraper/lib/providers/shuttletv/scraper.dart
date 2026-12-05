import 'package:scraper/core/base_scraper.dart';
import 'package:scraper/core/models/scrape_result.dart';
import 'package:scraper/core/utils/browser_scraper.dart';
import 'package:scraper/core/utils/logging.dart';
import 'constants.dart';

class ShuttleTVScraper extends BaseScraper {
  final void Function(String)? log;

  ShuttleTVScraper({this.log});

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
    final watchUrl = '${ShuttleTVConstants.main}/watch/$tmdbId';
    _printLog('[ShuttleTV] Fetching stream from: $watchUrl');
    return await BrowserScraper.scrape(watchUrl, 'shuttletv', log: log);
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
    final watchUrl =
        '${ShuttleTVConstants.main}/watch/$tmdbId?s=$season&e=$episode';
    _printLog('[ShuttleTV] Fetching stream from: $watchUrl');
    return await BrowserScraper.scrape(watchUrl, 'shuttletv', log: log);
  }
}

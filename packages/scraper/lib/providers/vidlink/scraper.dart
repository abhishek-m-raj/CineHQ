import 'package:scraper/core/base_scraper.dart';
import 'package:scraper/core/models/scrape_result.dart';
import 'package:scraper/core/utils/browser_scraper.dart';
import 'package:scraper/core/utils/logging.dart';
import 'constants.dart';

class VidLinkScraper extends BaseScraper {
  final void Function(String)? log;

  VidLinkScraper({this.log});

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
    final embedUrl = '${VidLinkConstants.main}/movie/$tmdbId';
    _printLog('[VidLink] Fetching stream from: $embedUrl');
    return await BrowserScraper.scrape(embedUrl, 'vidlink', log: log);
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
    final embedUrl = '${VidLinkConstants.main}/tv/$tmdbId/$season/$episode';
    _printLog('[VidLink] Fetching stream from: $embedUrl');
    return await BrowserScraper.scrape(embedUrl, 'vidlink', log: log);
  }
}

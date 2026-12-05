import 'package:scraper/core/base_scraper.dart';
import 'package:scraper/core/models/scrape_result.dart';
import 'package:scraper/core/utils/browser_scraper.dart';
import 'package:scraper/core/utils/logging.dart';
import 'constants.dart';

class TwoEmbedScraper extends BaseScraper {
  final void Function(String)? log;

  TwoEmbedScraper({this.log});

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
    final embedUrl = '${TwoEmbedConstants.main}/embed/$tmdbId';
    _printLog('[2Embed] Fetching stream from: $embedUrl');
    return await BrowserScraper.scrape(
      embedUrl,
      'twoembed',
      log: log,
      wrapInIframe: true,
    );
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
    final embedUrl = '${TwoEmbedConstants.main}/embedtv/$tmdbId&s=$season&e=$episode';
    _printLog('[2Embed] Fetching stream from: $embedUrl');
    return await BrowserScraper.scrape(
      embedUrl,
      'twoembed',
      log: log,
      wrapInIframe: true,
    );
  }
}

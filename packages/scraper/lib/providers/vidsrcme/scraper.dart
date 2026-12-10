import 'package:flutter/foundation.dart';
import 'package:scraper/core/base_scraper.dart';
import 'package:scraper/core/models/scrape_result.dart';
import 'package:scraper/core/utils/browser_scraper.dart';
import 'package:scraper/core/utils/logging.dart';
import 'constants.dart';

typedef VidSrcBrowserScrapeFn = Future<ScrapeResult> Function(
  String url,
  String providerName, {
  void Function(String)? log,
  Duration timeout,
});

class VidSrcMeScraper extends BaseScraper {
  final void Function(String)? log;
  final VidSrcBrowserScrapeFn _scrapeFn;

  VidSrcMeScraper({
    this.log,
    @visibleForTesting VidSrcBrowserScrapeFn? scrapeFn,
  }) : _scrapeFn = scrapeFn ?? _defaultScrape;

  static Future<ScrapeResult> _defaultScrape(
    String url,
    String providerName, {
    void Function(String)? log,
    Duration timeout = const Duration(seconds: 20),
  }) {
    return BrowserScraper.scrape(
      url,
      providerName,
      log: log,
      timeout: timeout,
    );
  }

  void _printLog(String msg) {
    log?.call(msg);
    LoggerService.logInfo(msg);
  }

  Future<ScrapeResult> _scrapeWithMirrors(String embedPath) async {
    final domains = <String>[
      VidSrcMeConstants.main,
      ...VidSrcMeConstants.mirrors,
    ];
    Object? lastError;

    for (final baseUrl in domains) {
      final embedUrl = '$baseUrl$embedPath';
      _printLog('[VidSrc] Fetching stream from: $embedUrl');
      try {
        final result = await _scrapeFn(
          embedUrl,
          'vidsrcme',
          log: log,
          timeout: const Duration(seconds: 20),
        );
        if (result.sources.isNotEmpty) {
          return result;
        }
        lastError = Exception('No sources discovered on $baseUrl');
      } catch (e) {
        lastError = e;
        _printLog('[VidSrc] Failed on $baseUrl, trying next mirror if available: $e');
      }
    }

    if (lastError != null) {
      throw lastError;
    }
    throw Exception('All VidSrc domains failed for $embedPath');
  }

  @override
  Future<ScrapeResult> scrapeMovie({
    required int tmdbId,
    required String title,
    required String releaseDate,
    String? imdbId,
  }) async {
    return await _scrapeWithMirrors('/embed/movie/$tmdbId');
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
    return await _scrapeWithMirrors('/embed/tv/$tmdbId/$season/$episode');
  }
}

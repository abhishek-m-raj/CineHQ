// ignore_for_file: prefer_initializing_formals

import 'package:dio/dio.dart';
import 'package:scraper/core/base_scraper.dart';
import 'package:scraper/core/common/enums.dart';
import 'package:scraper/core/models/scrape_result.dart';
import 'package:scraper/core/provider/provider.dart';
import 'package:scraper/core/provider/provider_info.dart';
import 'package:scraper/core/utils/api_service.dart';

import 'cinesrc/cinesrc.dart';
import 'cinesrc/scraper.dart';
import 'netmirror/netmirror.dart';
import 'netmirror/scraper.dart';
import 'shuttletv/scraper.dart';
import 'shuttletv/shuttletv.dart';
import 'vidking/scraper.dart';
import 'vidking/vidking.dart';
import 'vidlink/scraper.dart';
import 'vidlink/vidlink.dart';
import 'vidnest/scraper.dart';
import 'vidnest/vidnest.dart';
import 'vidrock/scraper.dart';
import 'vidrock/vidrock.dart';
import 'vidsrcme/scraper.dart';
import 'vidsrcme/vidsrcme.dart';

final Map<Provider, ProviderInfo> providerSources = {
  Provider.vidking: const VidkingProviderInfo(),
  Provider.netmirror: const NetMirrorProviderInfo(),
  Provider.vidsrcme: const VidSrcMeProviderInfo(),
  Provider.vidlink: const VidLinkProviderInfo(),
  Provider.cinesrc: const CineSrcProviderInfo(),
  Provider.shuttletv: const ShuttleTVProviderInfo(),
  Provider.vidrock: const VidRockProviderInfo(),
  Provider.vidnest: const VidNestProviderInfo(),
};

class ProviderScraperEngine {
  final ApiService? _apiService;
  final Dio? _dio;

  ProviderScraperEngine({ApiService? apiService, Dio? dio})
      : _apiService = apiService,
        _dio = dio;

  List<ProviderInfo> getProviders() {
    final List<ProviderInfo> providers = providerSources.values.toList();
    providers.removeWhere((provider) => provider.status != ProviderStatus.online);
    providers.sort((a, b) => a.ranking.compareTo(b.ranking));
    return providers;
  }

  BaseScraper getScraper(Provider provider, {void Function(String)? log}) {
    switch (provider) {
      case Provider.vidking:
        return VidkingScraper(apiService: _apiService, dio: _dio, log: log);
      case Provider.netmirror:
        return NetMirrorScraper(dio: _dio, log: log);
      case Provider.vidsrcme:
        return VidSrcMeScraper(log: log);
      case Provider.vidlink:
        return VidLinkScraper(log: log);
      case Provider.cinesrc:
        return CineSrcScraper(log: log);
      case Provider.shuttletv:
        return ShuttleTVScraper(log: log);
      case Provider.vidrock:
        return VidRockScraper(dio: _dio, log: log);
      case Provider.vidnest:
        return VidNestScraper(dio: _dio, log: log);
    }
  }

  Future<ScrapeResult> scrapeMovie({
    required Provider provider,
    required int tmdbId,
    required String title,
    required String releaseDate,
    String? imdbId,
    void Function(String)? log,
  }) {
    return getScraper(provider, log: log).scrapeMovie(
      tmdbId: tmdbId,
      title: title,
      releaseDate: releaseDate,
      imdbId: imdbId,
    );
  }

  Future<ScrapeResult> scrapeTVShow({
    required Provider provider,
    required int tmdbId,
    required String title,
    required int season,
    required int episode,
    required String firstAirDate,
    String? imdbId,
    void Function(String)? log,
  }) {
    return getScraper(provider, log: log).scrapeTVShow(
      tmdbId: tmdbId,
      title: title,
      season: season,
      episode: episode,
      firstAirDate: firstAirDate,
      imdbId: imdbId,
    );
  }
}

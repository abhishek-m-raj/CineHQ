import 'package:dio/dio.dart';
import 'package:get_it/get_it.dart';
import 'package:talker/talker.dart';

import 'core/models/scrape_result.dart';
import 'core/provider/provider.dart';
import 'core/provider/provider_info.dart';
import 'core/utils/api_service.dart';
import 'core/utils/logging.dart' as logging;
import 'providers/provider_scraper.dart';

export 'core/base_scraper.dart';
export 'core/common/enums.dart';
export 'core/common/provider_site.dart';
export 'core/errors/client_exception.dart';
export 'core/errors/format_exception.dart';
export 'core/errors/not_found.dart';
export 'core/errors/parsing_exception.dart';
export 'core/errors/provider_not_found.dart';
export 'core/errors/rate_limit.dart';
export 'core/errors/site_down.dart';
export 'core/models/provider_search_result.dart';
export 'core/models/scrape_params.dart';
export 'core/models/scrape_result.dart';
export 'core/provider/provider.dart';
export 'core/provider/provider_info.dart';
export 'core/utils/scraper_locator.dart';
export 'providers/provider_scraper.dart';

class Scraper {
  final ApiService _apiService;
  late final ProviderScraperEngine _engine;

  Scraper({ApiService? apiService, Talker? talker, Dio? dio})
    : _apiService = apiService ??
          (GetIt.instance.isRegistered<ApiService>()
              ? GetIt.instance<ApiService>()
              : ApiService(dio ?? Dio())) {
    if (talker != null) {
      logging.talker = talker;
    }
    _engine = ProviderScraperEngine(apiService: _apiService, dio: dio);
  }

  List<ProviderInfo> getProviders() {
    return _engine.getProviders();
  }

  Future<ScrapeResult> scrapeMovie({
    required Provider provider,
    required int tmdbId,
    required String title,
    required String releaseDate,
    String? imdbId,
    void Function(String)? log,
  }) async {
    return _engine.scrapeMovie(
      provider: provider,
      tmdbId: tmdbId,
      title: title,
      releaseDate: releaseDate,
      imdbId: imdbId,
      log: log,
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
  }) async {
    return _engine.scrapeTVShow(
      provider: provider,
      tmdbId: tmdbId,
      title: title,
      season: season,
      episode: episode,
      firstAirDate: firstAirDate,
      imdbId: imdbId,
      log: log,
    );
  }
}

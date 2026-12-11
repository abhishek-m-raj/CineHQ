import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:scraper/core/base_scraper.dart';
import 'package:scraper/core/models/scrape_result.dart';
import 'package:scraper/core/utils/aes_gcm.dart';
import 'package:scraper/core/utils/logging.dart';
import 'package:scraper/core/utils/stream_validator.dart';

import 'constants.dart';

class _VidRockEntry {
  final String serverName;
  final String url;
  final String language;

  const _VidRockEntry({
    required this.serverName,
    required this.url,
    required this.language,
  });
}

/// Scraper for VidRock (`vidrock.net` API with AES-256-GCM encrypted URLs).
class VidRockScraper extends BaseScraper {
  static const String _proxyPrefix = 'https://proxy.vidrock.store/';

  final Dio _dio;
  final void Function(String)? log;
  final Uint8List _aesKey = AesGcm.decodeHex(VidRockConstants.aesKeyHex);

  VidRockScraper({Dio? dio, this.log})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              connectTimeout: const Duration(seconds: 10),
              receiveTimeout: const Duration(seconds: 12),
            ),
          );

  void _printLog(String msg) {
    log?.call(msg);
    LoggerService.logInfo(msg);
  }

  Map<String, String> get _apiHeaders => const {
    'User-Agent': VidRockConstants.userAgent,
    'Accept': 'application/json, text/plain, */*',
    'Referer': '${VidRockConstants.main}/',
    'Origin': VidRockConstants.main,
  };

  @override
  Future<ScrapeResult> scrapeMovie({
    required int tmdbId,
    required String title,
    required String releaseDate,
    String? imdbId,
  }) {
    _printLog('[VidRock] Scraping movie "$title" (TMDB: $tmdbId)');
    return _scrape(
      apiPath: '/api/movie/$tmdbId',
      tmdbId: tmdbId,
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
  }) {
    _printLog('[VidRock] Scraping TV "$title" S${season}E$episode (TMDB: $tmdbId)');
    return _scrape(
      apiPath: '/api/tv/$tmdbId/$season/$episode',
      tmdbId: tmdbId,
      season: season,
      episode: episode,
    );
  }

  Future<ScrapeResult> _scrape({
    required String apiPath,
    required int tmdbId,
    int? season,
    int? episode,
  }) async {
    final subtitlesFuture = StreamValidator.fetchVdrkSubtitles(
      _dio,
      tmdbId: tmdbId,
      season: season,
      episode: episode,
      headers: _apiHeaders,
    );

    final resp = await _dio.get<dynamic>(
      '${VidRockConstants.main}$apiPath',
      options: Options(
        responseType: ResponseType.plain,
        headers: _apiHeaders,
      ),
    );

    final decoded = resp.data is String
        ? jsonDecode(resp.data as String)
        : resp.data;
    if (decoded is! Map<String, dynamic>) {
      throw Exception('VidRock: unexpected API response');
    }

    final entries = <_VidRockEntry>[];
    for (final entry in decoded.entries) {
      final value = entry.value;
      if (value is! Map) continue;
      final encryptedUrl = value['url']?.toString() ?? '';
      if (encryptedUrl.isEmpty) continue;

      try {
        final decryptedUrl = AesGcm.decryptBase64UrlToUtf8(
          key: _aesKey,
          encodedPayload: encryptedUrl,
        );
        if (!decryptedUrl.startsWith('http')) continue;
        entries.add(
          _VidRockEntry(
            serverName: entry.key,
            url: decryptedUrl,
            language: value['language']?.toString() ?? 'English',
          ),
        );
      } catch (e) {
        _printLog('[VidRock] Failed to decrypt ${entry.key}: $e');
      }
    }

    if (entries.isEmpty) {
      throw Exception('VidRock: no streams returned');
    }

    // Prefer English streams first while keeping server fallback order.
    entries.sort((a, b) {
      final aEn = a.language.toLowerCase().contains('english') ? 0 : 1;
      final bEn = b.language.toLowerCase().contains('english') ? 0 : 1;
      return aEn.compareTo(bEn);
    });

    final subtitles = await subtitlesFuture;

    for (final candidate in entries) {
      if (candidate.url.contains('hls2.vdrk.site')) {
        final cdnResult = await _resolveHls2Cdn(
          candidate,
          subtitles: subtitles,
        );
        if (cdnResult != null) return cdnResult;
        continue;
      }

      final playHeaders = <String, String>{
        'User-Agent': VidRockConstants.userAgent,
        'Referer': '${VidRockConstants.main}/',
        'Origin': VidRockConstants.main,
      };
      if (await StreamValidator.isPlayable(_dio, candidate.url, headers: playHeaders)) {
        _printLog(
          '[VidRock] Verified stream on ${candidate.serverName}: ${candidate.url}',
        );
        return ScrapeResult(
          server: 'VidRock (${candidate.serverName})',
          sources: [ScrapeSource(url: candidate.url, quality: 'auto')],
          subtitles: subtitles,
          headers: playHeaders,
        );
      }
    }

    throw Exception('VidRock: all stream candidates failed validation');
  }

  Future<ScrapeResult?> _resolveHls2Cdn(
    _VidRockEntry candidate, {
    required List<ScrapeSubtitle> subtitles,
  }) async {
    try {
      final resp = await _dio.get<dynamic>(
        candidate.url,
        options: Options(
          responseType: ResponseType.plain,
          headers: _apiHeaders,
          validateStatus: (_) => true,
        ),
      );
      if (resp.statusCode != 200 || resp.data == null) return null;
      final list = resp.data is String
          ? jsonDecode(resp.data as String)
          : resp.data;
      if (list is! List || list.isEmpty) return null;

      final playHeaders = const <String, String>{
        'User-Agent': VidRockConstants.userAgent,
        'Referer': 'https://lok-lok.cc/',
        'Origin': 'https://lok-lok.cc/',
      };

      final sources = <ScrapeSource>[];
      for (final item in list) {
        if (item is! Map) continue;
        var rawUrl = item['url']?.toString() ?? '';
        if (rawUrl.isEmpty) continue;
        if (rawUrl.startsWith(_proxyPrefix)) {
          final tail = rawUrl.substring(_proxyPrefix.length).replaceFirst(RegExp(r'^/'), '');
          rawUrl = Uri.decodeComponent(tail);
        }
        final res = item['resolution']?.toString();
        sources.add(
          ScrapeSource(
            url: rawUrl,
            quality: (res != null && res.isNotEmpty) ? '${res}p' : 'auto',
          ),
        );
      }

      if (sources.isEmpty) return null;
      if (!await StreamValidator.isPlayable(_dio, sources.first.url, headers: playHeaders)) {
        return null;
      }

      return ScrapeResult(
        server: 'VidRock (${candidate.serverName})',
        sources: sources,
        subtitles: subtitles,
        headers: playHeaders,
      );
    } catch (_) {
      return null;
    }
  }
}

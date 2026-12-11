import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:scraper/core/base_scraper.dart';
import 'package:scraper/core/models/scrape_result.dart';
import 'package:scraper/core/utils/aes_gcm.dart';
import 'package:scraper/core/utils/logging.dart';
import 'package:scraper/core/utils/stream_validator.dart';

import 'constants.dart';

class _VidNestCandidate {
  final String url;
  final String? quality;
  final String language;
  final Map<String, String> headers;

  const _VidNestCandidate({
    required this.url,
    required this.quality,
    required this.language,
    required this.headers,
  });
}

/// Scraper for VidNest (`promox.vidnest.fun` API with v2 AES-256-GCM decryption).
class VidNestScraper extends BaseScraper {
  final Dio _dio;
  final void Function(String)? log;
  final Random _random;

  VidNestScraper({Dio? dio, this.log, Random? random})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              connectTimeout: const Duration(seconds: 10),
              receiveTimeout: const Duration(seconds: 12),
            ),
          ),
      _random = random ?? Random.secure();

  void _printLog(String msg) {
    log?.call(msg);
    LoggerService.logInfo(msg);
  }

  Map<String, String> get _apiHeaders => const {
    'User-Agent': VidNestConstants.userAgent,
    'Accept': 'application/json, text/plain, */*',
    'Origin': VidNestConstants.main,
    'Referer': '${VidNestConstants.main}/',
  };

  @override
  Future<ScrapeResult> scrapeMovie({
    required int tmdbId,
    required String title,
    required String releaseDate,
    String? imdbId,
  }) {
    _printLog('[VidNest] Scraping movie "$title" (TMDB: $tmdbId)');
    return _scrape(
      tmdbId: tmdbId,
      buildPath: (slug) => '/$slug/movie/$tmdbId',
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
    _printLog('[VidNest] Scraping TV "$title" S${season}E$episode (TMDB: $tmdbId)');
    return _scrape(
      tmdbId: tmdbId,
      season: season,
      episode: episode,
      buildPath: (slug) => '/$slug/tv/$tmdbId/$season/$episode',
    );
  }

  Future<ScrapeResult> _scrape({
    required int tmdbId,
    int? season,
    int? episode,
    required String Function(String slug) buildPath,
  }) async {
    final fallbackSubsFuture = StreamValidator.fetchVdrkSubtitles(
      _dio,
      tmdbId: tmdbId,
      season: season,
      episode: episode,
      headers: _apiHeaders,
    );

    final errors = <String>[];
    for (final server in VidNestConstants.servers) {
      try {
        final payload = await _fetchServerPayload(buildPath(server.slug));
        if (payload == null) continue;

        final candidates = _extractCandidates(payload);
        if (candidates.isEmpty) continue;

        for (final candidate in candidates) {
          final playHeaders = <String, String>{
            'User-Agent': VidNestConstants.userAgent,
            'Referer': '${VidNestConstants.main}/',
            ...candidate.headers,
          };
          if (await StreamValidator.isPlayable(
            _dio,
            candidate.url,
            headers: playHeaders,
          )) {
            var subs = _extractSubtitles(payload);
            if (subs.isEmpty) {
              subs = await fallbackSubsFuture;
            }
            _printLog(
              '[VidNest] Verified stream on ${server.name}: ${candidate.url}',
            );
            return ScrapeResult(
              server: 'VidNest (${server.name})',
              sources: [
                ScrapeSource(
                  url: candidate.url,
                  quality: candidate.quality ?? 'auto',
                ),
              ],
              subtitles: subs,
              headers: playHeaders,
            );
          }
        }
      } catch (e) {
        errors.add('${server.name}: $e');
      }
    }

    throw Exception(
      'VidNest: no working stream found'
      '${errors.isEmpty ? '' : ' (${errors.join('; ')})'}',
    );
  }

  String _withNonce(String url) {
    final bytes = Uint8List(16);
    for (var i = 0; i < 16; i++) {
      bytes[i] = _random.nextInt(256);
    }
    final nonce = base64UrlEncode(bytes).replaceAll('=', '');
    final sep = url.contains('?') ? '&' : '?';
    return '$url${sep}_n=${Uri.encodeQueryComponent(nonce)}';
  }

  Future<Map<String, dynamic>?> _fetchServerPayload(String path) async {
    final url = _withNonce('${VidNestConstants.apiBase}$path');
    final resp = await _dio.get<dynamic>(
      url,
      options: Options(
        responseType: ResponseType.plain,
        headers: _apiHeaders,
        validateStatus: (_) => true,
      ),
    );
    if (resp.statusCode != 200 || resp.data == null) {
      return null;
    }

    final decoded = resp.data is String
        ? jsonDecode(resp.data as String)
        : resp.data;
    if (decoded is! Map<String, dynamic>) return null;

    if (decoded['v'] == 2 && decoded['d'] != null && decoded['n'] != null) {
      final keyBytes = sha256
          .convert(utf8.encode('${decoded['n']}|${VidNestConstants.v2Secret}'))
          .bytes;
      final plain = AesGcm.decryptBase64UrlToUtf8(
        key: Uint8List.fromList(keyBytes),
        encodedPayload: decoded['d'].toString(),
      );
      final inner = jsonDecode(plain);
      return inner is Map<String, dynamic> ? inner : null;
    }

    return decoded;
  }

  List<_VidNestCandidate> _extractCandidates(Map<String, dynamic> payload) {
    final out = <_VidNestCandidate>[];

    final directUrl = payload['url']?.toString().trim() ?? '';
    if (directUrl.startsWith('http')) {
      out.add(
        _VidNestCandidate(
          url: directUrl,
          quality: payload['quality']?.toString(),
          language: 'English',
          headers: _cleanHeaders(payload['headers']),
        ),
      );
    }

    final rawStreams = payload['streams'];
    if (rawStreams is List) {
      for (final item in rawStreams) {
        if (item is! Map) continue;
        final url = item['url']?.toString().trim() ?? '';
        if (!url.startsWith('http')) continue;
        out.add(
          _VidNestCandidate(
            url: url,
            quality: item['quality']?.toString(),
            language: item['language']?.toString() ?? 'English',
            headers: _cleanHeaders(item['headers']),
          ),
        );
      }
    }

    out.sort((a, b) {
      final aEn = a.language.toLowerCase().contains('english') ? 0 : 1;
      final bEn = b.language.toLowerCase().contains('english') ? 0 : 1;
      return aEn.compareTo(bEn);
    });
    return out;
  }

  List<ScrapeSubtitle> _extractSubtitles(Map<String, dynamic> payload) {
    final raw = payload['subtitles'];
    if (raw is! List) return const [];
    final subs = <ScrapeSubtitle>[];
    for (final item in raw) {
      if (item is! Map) continue;
      final url = (item['url'] ?? item['file'])?.toString().trim() ?? '';
      if (!url.startsWith('http')) continue;
      final label = (item['label'] ?? item['lang'])?.toString() ?? 'Unknown';
      subs.add(
        ScrapeSubtitle(
          url: url,
          label: label,
          lang: item['lang']?.toString() ?? label,
        ),
      );
    }
    return subs;
  }

  Map<String, String> _cleanHeaders(dynamic raw) {
    if (raw is! Map) return const {};
    final cleaned = <String, String>{};
    for (final entry in raw.entries) {
      final key = entry.key.toString().trim();
      final val = entry.value?.toString().trim() ?? '';
      if (key.isNotEmpty && val.isNotEmpty) {
        cleaned[key] = val;
      }
    }
    return cleaned;
  }
}

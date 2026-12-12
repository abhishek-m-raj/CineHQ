import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:scraper/core/base_scraper.dart';
import 'package:scraper/core/models/scrape_result.dart';
import 'package:scraper/core/utils/logging.dart';
import 'package:scraper/core/utils/stream_validator.dart';

import 'constants.dart';

class _VidlyServer {
  final String id;
  final String label;

  const _VidlyServer({required this.id, required this.label});
}

class _VidlyStream {
  final String url;
  final String type;
  final String quality;
  final String language;
  final String? thumbnails;
  final Map<String, String> headers;
  final List<ScrapeSubtitle> subtitles;

  const _VidlyStream({
    required this.url,
    required this.type,
    required this.quality,
    required this.language,
    required this.thumbnails,
    required this.headers,
    required this.subtitles,
  });
}

/// Direct HTTP scraper for Vidly (`vidly.pro` RSC `sealed` + `/api/sources`).
class VidlyScraper extends BaseScraper {
  static final RegExp _sealedPattern = RegExp(
    r'\\?"sealed\\?"\s*:\s*\\?"(v1\.[^"\\]+)',
  );
  static final RegExp _tokenPattern = RegExp(
    r'\\?"token\\?"\s*:\s*\\?"([^"\\]+)',
  );

  final Dio _dio;
  final void Function(String)? log;

  VidlyScraper({Dio? dio, this.log})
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

  Map<String, String> get _pageHeaders => const {
    'User-Agent': VidlyConstants.userAgent,
    'Accept':
        'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
    'Accept-Language': 'en-US,en;q=0.9',
  };

  /// Decrypts Vidly `v1.` payloads using FNV-1a key expansion + sfc32 stream XOR.
  static Map<String, dynamic> decryptSealed(String payload) {
    final trimmed = payload.trim();
    if (!trimmed.startsWith('v1.')) {
      throw const FormatException('Vidly: invalid sealed payload prefix');
    }

    var b64 = trimmed.substring(3).replaceAll('-', '+').replaceAll('_', '/');
    final rem = b64.length % 4;
    if (rem != 0) {
      b64 = b64.padRight(b64.length + (4 - rem), '=');
    }

    final raw = base64Decode(b64);
    if (raw.length <= 12) {
      throw const FormatException('Vidly: sealed payload too short');
    }

    final nonce = raw.sublist(0, 12);
    final data = Uint8List.fromList(raw.sublist(12));

    final state = List<int>.filled(4, 0);
    for (var n = 0; n < 4; n++) {
      var s = (0x811c9dc5 ^ ((0x9e3779b9 * n) & 0xffffffff)) & 0xffffffff;
      for (var i = 0; i < VidlyConstants.payloadKey.length; i++) {
        s = _imul32(s ^ VidlyConstants.payloadKey.codeUnitAt(i), 0x1000193);
      }
      for (final b in nonce) {
        s = _imul32(s ^ b, 0x1000193);
      }
      state[n] = s;
    }

    var n0 = state[0];
    var n1 = state[1];
    var n2 = state[2];
    var n3 = state[3];
    var r = 0;

    for (var i = 0; i < data.length; i++) {
      if ((i & 3) == 0) {
        var e = (n0 + n1) & 0xffffffff;
        n0 = (n1 ^ (n1 >>> 9)) & 0xffffffff;
        n1 = (n2 + ((n2 << 3) & 0xffffffff)) & 0xffffffff;
        final rot = (((n2 << 21) & 0xffffffff) | (n2 >>> 11)) & 0xffffffff;
        n3 = (n3 + 1) & 0xffffffff;
        e = (e + n3) & 0xffffffff;
        n2 = (rot + e) & 0xffffffff;
        r = e;
      }
      data[i] ^= (r >>> ((i & 3) * 8)) & 0xff;
    }

    final decoded = jsonDecode(utf8.decode(data));
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Vidly: decrypted payload is not a JSON map');
    }
    return decoded;
  }

  static int _imul32(int a, int b) {
    final aLo = a & 0xffff;
    final aHi = (a >>> 16) & 0xffff;
    final bLo = b & 0xffff;
    final bHi = (b >>> 16) & 0xffff;
    return ((aLo * bLo) + (((aHi * bLo + aLo * bHi) & 0xffff) << 16)) &
        0xffffffff;
  }

  @override
  Future<ScrapeResult> scrapeMovie({
    required int tmdbId,
    required String title,
    required String releaseDate,
    String? imdbId,
  }) {
    _printLog('[Vidly] Scraping movie "$title" (TMDB: $tmdbId)');
    return _scrape(kind: 'movie', tmdbId: tmdbId);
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
    _printLog('[Vidly] Scraping TV "$title" S${season}E$episode (TMDB: $tmdbId)');
    return _scrape(
      kind: 'tv',
      tmdbId: tmdbId,
      season: season,
      episode: episode,
    );
  }

  Future<ScrapeResult> _scrape({
    required String kind,
    required int tmdbId,
    int? season,
    int? episode,
  }) async {
    final pageUrl = kind == 'tv'
        ? '${VidlyConstants.main}/tv/$tmdbId/$season/$episode'
        : '${VidlyConstants.main}/movie/$tmdbId';

    final vdrkSubsFuture = StreamValidator.fetchVdrkSubtitles(
      _dio,
      tmdbId: tmdbId,
      season: season,
      episode: episode,
      headers: {
        'User-Agent': VidlyConstants.userAgent,
        'Referer': '${VidlyConstants.main}/',
        'Origin': VidlyConstants.main,
      },
    );

    final pageResp = await _dio.get<dynamic>(
      pageUrl,
      options: Options(
        responseType: ResponseType.plain,
        headers: _pageHeaders,
        validateStatus: (_) => true,
      ),
    );
    if (pageResp.statusCode != 200 || pageResp.data == null) {
      throw Exception(
        'Vidly: embed page failed with status ${pageResp.statusCode}',
      );
    }

    final html = pageResp.data.toString();
    final sealedMatch = _sealedPattern.firstMatch(html);
    if (sealedMatch == null) {
      throw Exception('Vidly: missing sealed payload in page response');
    }

    final initialPayload = decryptSealed(sealedMatch.group(1)!);
    final token = _tokenPattern.firstMatch(html)?.group(1) ?? '';

    final initialProvider = _extractCurrentServer(initialPayload);
    final triedIds = <String>{if (initialProvider.id.isNotEmpty) initialProvider.id};

    final errors = <String>[];
    final initialResult = await _resolvePlayableResult(
      initialPayload,
      serverLabel: initialProvider.label,
      vdrkSubsFuture: vdrkSubsFuture,
      kind: kind,
      tmdbId: tmdbId,
      season: season,
      episode: episode,
      pageUrl: pageUrl,
    );
    if (initialResult != null) {
      return initialResult;
    }
    errors.add('${initialProvider.label}: no playable streams');

    if (token.isNotEmpty) {
      final servers = _extractServers(initialPayload);
      for (final server in servers) {
        if (triedIds.contains(server.id)) continue;
        triedIds.add(server.id);

        try {
          final payload = await _fetchServerSources(
            kind: kind,
            providerId: server.id,
            token: token,
            tmdbId: tmdbId,
            season: season,
            episode: episode,
            referer: pageUrl,
          );
          if (payload == null) {
            errors.add('${server.label}: empty response');
            continue;
          }

          final result = await _resolvePlayableResult(
            payload,
            serverLabel: server.label,
            vdrkSubsFuture: vdrkSubsFuture,
            kind: kind,
            tmdbId: tmdbId,
            season: season,
            episode: episode,
            pageUrl: pageUrl,
          );
          if (result != null) {
            return result;
          }
          errors.add('${server.label}: no playable streams');
        } catch (e) {
          errors.add('${server.label}: $e');
        }
      }
    }

    throw Exception(
      'Vidly: all servers failed (${errors.join('; ')})',
    );
  }

  Future<Map<String, dynamic>?> _fetchServerSources({
    required String kind,
    required String providerId,
    required String token,
    required int tmdbId,
    int? season,
    int? episode,
    required String referer,
  }) async {
    final query = <String, String>{
      'kind': kind,
      'provider': providerId,
      't': token,
      'tmdb': tmdbId.toString(),
      if (kind == 'tv' && season != null) 's': season.toString(),
      if (kind == 'tv' && episode != null) 'e': episode.toString(),
    };
    final uri = Uri.parse('${VidlyConstants.main}/api/sources').replace(
      queryParameters: query,
    );

    final resp = await _dio.get<dynamic>(
      uri.toString(),
      options: Options(
        responseType: ResponseType.plain,
        headers: {
          'User-Agent': VidlyConstants.userAgent,
          'Accept': '*/*',
          'Accept-Language': 'en-US,en;q=0.9',
          'Referer': referer,
        },
        validateStatus: (_) => true,
      ),
    );
    if (resp.statusCode != 200 || resp.data == null) {
      return null;
    }

    final body = resp.data.toString().trim();
    if (!body.startsWith('v1.')) {
      return null;
    }
    return decryptSealed(body);
  }

  Future<ScrapeResult?> _resolvePlayableResult(
    Map<String, dynamic> payload, {
    required String serverLabel,
    required Future<List<ScrapeSubtitle>> vdrkSubsFuture,
    required String kind,
    required int tmdbId,
    int? season,
    int? episode,
    required String pageUrl,
  }) async {
    final candidates = _extractStreams(payload);
    if (candidates.isEmpty) return null;

    final selected = _selectPreferredLanguageStreams(candidates);
    final playHeaders = <String, String>{
      'User-Agent': VidlyConstants.userAgent,
      'Referer': '${VidlyConstants.main}/',
      'Origin': VidlyConstants.main,
      ...selected.first.headers,
    };

    final verifiedSources = <ScrapeSource>[];
    for (var i = 0; i < selected.length; i++) {
      final candidate = selected[i];
      final candidateHeaders = <String, String>{
        'User-Agent': VidlyConstants.userAgent,
        'Referer': '${VidlyConstants.main}/',
        'Origin': VidlyConstants.main,
        ...candidate.headers,
      };
      if (await StreamValidator.isPlayable(
        _dio,
        candidate.url,
        headers: candidateHeaders,
      )) {
        // Keep the verified stream and any untested remaining qualities on this server.
        for (var j = i; j < selected.length; j++) {
          final item = selected[j];
          verifiedSources.add(
            ScrapeSource(url: item.url, quality: item.quality),
          );
        }
        break;
      }
    }

    if (verifiedSources.isEmpty) {
      return null;
    }

    final mergedSubs = await _collectSubtitles(
      selected,
      vdrkSubsFuture: vdrkSubsFuture,
      kind: kind,
      tmdbId: tmdbId,
      season: season,
      episode: episode,
      referer: pageUrl,
    );

    String? thumbnail;
    for (final s in selected) {
      if (s.thumbnails != null && s.thumbnails!.isNotEmpty) {
        thumbnail = s.thumbnails;
        break;
      }
    }

    _printLog(
      '[Vidly] Verified ${verifiedSources.length} stream(s) on $serverLabel: ${verifiedSources.first.url}',
    );
    return ScrapeResult(
      server: 'Vidly ($serverLabel)',
      sources: verifiedSources,
      subtitles: mergedSubs,
      thumbnail: thumbnail,
      headers: playHeaders,
    );
  }

  Future<List<ScrapeSubtitle>> _collectSubtitles(
    List<_VidlyStream> streams, {
    required Future<List<ScrapeSubtitle>> vdrkSubsFuture,
    required String kind,
    required int tmdbId,
    int? season,
    int? episode,
    required String referer,
  }) async {
    final seenUrls = <String>{};
    final out = <ScrapeSubtitle>[];

    void addSub(ScrapeSubtitle sub) {
      if (sub.url.isEmpty || seenUrls.contains(sub.url)) return;
      seenUrls.add(sub.url);
      out.add(sub);
    }

    for (final stream in streams) {
      for (final sub in stream.subtitles) {
        addSub(sub);
      }
    }

    final vdrkSubs = await vdrkSubsFuture;
    for (final sub in vdrkSubs) {
      addSub(sub);
    }

    if (out.isEmpty) {
      final apiSubs = await _fetchApiSubtitles(
        kind: kind,
        tmdbId: tmdbId,
        season: season,
        episode: episode,
        referer: referer,
      );
      for (final sub in apiSubs) {
        addSub(sub);
      }
    }

    return out;
  }

  Future<List<ScrapeSubtitle>> _fetchApiSubtitles({
    required String kind,
    required int tmdbId,
    int? season,
    int? episode,
    required String referer,
  }) async {
    try {
      final query = <String, String>{
        'kind': kind,
        'tmdb': tmdbId.toString(),
        if (kind == 'tv' && season != null) 's': season.toString(),
        if (kind == 'tv' && episode != null) 'e': episode.toString(),
      };
      final uri = Uri.parse('${VidlyConstants.main}/api/subtitles').replace(
        queryParameters: query,
      );
      final resp = await _dio.get<dynamic>(
        uri.toString(),
        options: Options(
          responseType: ResponseType.plain,
          headers: {
            'User-Agent': VidlyConstants.userAgent,
            'Accept': 'application/json, */*',
            'Referer': referer,
          },
          receiveTimeout: const Duration(seconds: 6),
          validateStatus: (_) => true,
        ),
      );
      if (resp.statusCode != 200 || resp.data == null) {
        return const [];
      }
      final decoded = resp.data is String
          ? jsonDecode(resp.data as String)
          : resp.data;
      if (decoded is! Map) return const [];
      return _parseSubtitleList(decoded['subtitles']);
    } catch (_) {
      return const [];
    }
  }

  _VidlyServer _extractCurrentServer(Map<String, dynamic> payload) {
    final provider = payload['provider'];
    if (provider is Map) {
      final id = provider['id']?.toString().trim() ?? '';
      final label = provider['label']?.toString().trim() ?? '';
      if (id.isNotEmpty) {
        return _VidlyServer(id: id, label: label.isNotEmpty ? label : id);
      }
    }
    return const _VidlyServer(id: 'singularity', label: 'Edge');
  }

  List<_VidlyServer> _extractServers(Map<String, dynamic> payload) {
    final raw = payload['servers'];
    final out = <_VidlyServer>[];
    if (raw is List) {
      for (final item in raw) {
        if (item is! Map) continue;
        final id = item['id']?.toString().trim() ?? '';
        if (id.isEmpty) continue;
        final label = item['label']?.toString().trim() ?? '';
        out.add(_VidlyServer(id: id, label: label.isNotEmpty ? label : id));
      }
    }
    if (out.isNotEmpty) return out;
    return [
      for (final id in VidlyConstants.fallbackServers)
        _VidlyServer(id: id, label: id),
    ];
  }

  List<_VidlyStream> _extractStreams(Map<String, dynamic> payload) {
    final raw = payload['streams'];
    if (raw is! List) return const [];

    final all = <_VidlyStream>[];
    for (final item in raw) {
      if (item is! Map) continue;
      final url = item['url']?.toString().trim() ?? '';
      if (!url.startsWith('http')) continue;
      final type = item['type']?.toString().trim().toLowerCase() ?? 'hls';
      final rawQuality = item['quality']?.toString().trim() ?? '';
      final quality = _normalizeQuality(rawQuality);
      final language = item['language']?.toString().trim() ?? '';
      final thumbs = item['thumbnails']?.toString().trim();

      all.add(
        _VidlyStream(
          url: url,
          type: type,
          quality: quality,
          language: language,
          thumbnails: (thumbs != null && thumbs.startsWith('http'))
              ? thumbs
              : null,
          headers: _cleanHeaders(item['headers']),
          subtitles: _parseSubtitleList(item['subtitles']),
        ),
      );
    }

    final nonDash = all.where((s) => s.type != 'dash').toList();
    return nonDash.isNotEmpty ? nonDash : all;
  }

  List<_VidlyStream> _selectPreferredLanguageStreams(
    List<_VidlyStream> streams,
  ) {
    final english = streams.where((s) {
      final lang = s.language.toLowerCase();
      return lang.contains('english') || lang == 'en';
    }).toList();
    if (english.isNotEmpty) {
      return english;
    }

    final unspecified = streams.where((s) => s.language.isEmpty).toList();
    if (unspecified.isNotEmpty) {
      return unspecified;
    }

    return streams;
  }

  String _normalizeQuality(String raw) {
    if (raw.isEmpty) return 'auto';
    if (raw.toLowerCase() == '4k') return '2160p';
    return raw;
  }

  List<ScrapeSubtitle> _parseSubtitleList(dynamic raw) {
    if (raw is! List) return const [];
    final subs = <ScrapeSubtitle>[];
    for (final item in raw) {
      if (item is! Map) continue;
      final url = (item['url'] ?? item['file'])?.toString().trim() ?? '';
      if (!url.startsWith('http')) continue;
      final label = (item['label'] ?? item['lang'])?.toString().trim();
      final lang = item['lang']?.toString().trim();
      subs.add(
        ScrapeSubtitle(
          url: url,
          label: (label != null && label.isNotEmpty) ? label : 'Unknown',
          lang: (lang != null && lang.isNotEmpty) ? lang : label,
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

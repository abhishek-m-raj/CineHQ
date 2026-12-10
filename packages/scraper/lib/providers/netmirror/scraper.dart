import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:scraper/core/base_scraper.dart';
import 'package:scraper/core/models/scrape_result.dart';
import 'package:scraper/core/utils/logging.dart';

import 'constants.dart';

class _SearchCandidate {
  final NetMirrorCatalog catalog;
  final String id;
  final String title;
  final int score;

  const _SearchCandidate({
    required this.catalog,
    required this.id,
    required this.title,
    required this.score,
  });
}

/// Scraper for NetMirror (Netflix / Prime Video / Hotstar via NewTV API).
class NetMirrorScraper extends BaseScraper {
  final Dio _dio;
  final void Function(String)? log;

  String? _apiBase;
  String? _userToken;

  NetMirrorScraper({Dio? dio, this.log})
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

  @override
  Future<ScrapeResult> scrapeMovie({
    required int tmdbId,
    required String title,
    required String releaseDate,
    String? imdbId,
  }) {
    final targetYear = _extractYear(releaseDate);
    _printLog('[NetMirror] Scraping movie "$title" (year: $targetYear)');
    return _scrape(
      title: title,
      targetYear: targetYear,
      isMovie: true,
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
    final targetYear = _extractYear(firstAirDate);
    _printLog(
      '[NetMirror] Scraping TV "$title" S${season}E$episode (year: $targetYear)',
    );
    return _scrape(
      title: title,
      targetYear: targetYear,
      isMovie: false,
      season: season,
      episode: episode,
    );
  }

  Future<ScrapeResult> _scrape({
    required String title,
    required String? targetYear,
    required bool isMovie,
    int? season,
    int? episode,
  }) async {
    final apiBase = await _resolveApiBase();
    final userToken = await _resolveUserToken(apiBase);

    final candidates = await _searchAllCatalogs(
      apiBase: apiBase,
      userToken: userToken,
      title: title,
    );
    if (candidates.isEmpty) {
      throw Exception('NetMirror: "$title" was not found on any catalog');
    }

    final errors = <String>[];
    for (final candidate in candidates.take(6)) {
      try {
        final post = await _fetchNewTvJson(
          apiBase: apiBase,
          path: '/newtv/post.php?id=${Uri.encodeQueryComponent(candidate.id)}',
          headers: {
            'Ott': candidate.catalog.ott,
            'Usertoken': userToken,
            'Lastep': '',
            'Recentplay': '',
          },
        );
        if (post is! Map<String, dynamic>) {
          continue;
        }

        if (!_matchesPostMetadata(
          post,
          isMovie: isMovie,
          targetYear: targetYear,
        )) {
          continue;
        }

        final String? playableId;
        if (isMovie) {
          final mainId = post['main_id']?.toString();
          playableId = (mainId != null && mainId.isNotEmpty)
              ? mainId
              : candidate.id;
        } else {
          playableId = await _resolveEpisodeId(
            apiBase: apiBase,
            catalog: candidate.catalog,
            userToken: userToken,
            post: post,
            season: season!,
            episode: episode!,
          );
        }

        if (playableId == null || playableId.isEmpty) {
          errors.add(
            '${candidate.catalog.label}: episode S${season}E$episode not found for ${candidate.title}',
          );
          continue;
        }

        return await _resolveStream(
          apiBase: apiBase,
          catalog: candidate.catalog,
          userToken: userToken,
          playableId: playableId,
        );
      } catch (e) {
        errors.add('${candidate.catalog.label} (${candidate.id}): $e');
      }
    }

    throw Exception(
      'NetMirror: no playable stream found for "$title"'
      '${errors.isEmpty ? '' : ' (${errors.join('; ')})'}',
    );
  }

  Map<String, String> _newTvHeaders([Map<String, String>? extra]) => {
    'User-Agent': NetMirrorConstants.newTvUserAgent,
    'X-Requested-With': NetMirrorConstants.xRequestedWith,
    'Accept': 'application/json, text/plain, */*',
    'Cache-Control': 'no-cache, no-store, must-revalidate',
    'Pragma': 'no-cache',
    'Expires': '0',
    ...?extra,
  };

  Future<dynamic> _fetchNewTvJson({
    required String apiBase,
    required String path,
    Map<String, String>? headers,
  }) async {
    final response = await _dio.get<dynamic>(
      '$apiBase$path',
      options: Options(
        responseType: ResponseType.plain,
        headers: _newTvHeaders(headers),
      ),
    );
    return _decodeJson(response.data);
  }

  Future<String> _resolveApiBase() async {
    if (_apiBase != null && _apiBase!.isNotEmpty) {
      return _apiBase!;
    }

    for (final domain in NetMirrorConstants.newTvDomains) {
      try {
        final json = await _fetchNewTvJson(
          apiBase: domain,
          path: '/checknewtv.php',
        );
        if (json is Map<String, dynamic>) {
          final tokenHash = json['token_hash']?.toString() ?? '';
          if (tokenHash.isNotEmpty) {
            final decoded = utf8
                .decode(base64.decode(tokenHash.trim()))
                .replaceAll(RegExp(r'/+$'), '');
            if (decoded.startsWith('http://') ||
                decoded.startsWith('https://')) {
              _apiBase = decoded;
              return decoded;
            }
          }
        }
      } catch (_) {}
    }

    throw Exception('NetMirror: could not resolve NewTV API base');
  }

  Future<String> _resolveUserToken(String apiBase) async {
    if (_userToken != null && _userToken!.isNotEmpty) {
      return _userToken!;
    }

    final json = await _fetchNewTvJson(
      apiBase: apiBase,
      path: '/newtv/otp.php',
      headers: const {'Otp': NetMirrorConstants.otpCode},
    );
    if (json is! Map<String, dynamic>) {
      throw Exception('NetMirror: invalid OTP verification response');
    }

    final status = json['status']?.toString().toLowerCase() ?? '';
    final userToken = json['usertoken']?.toString() ?? '';
    if (status != 'ok' || userToken.isEmpty) {
      throw Exception('NetMirror: OTP verification failed (status: $status)');
    }

    _userToken = userToken;
    _printLog('[NetMirror] Verified NewTV session via OTP');
    return userToken;
  }

  Future<List<_SearchCandidate>> _searchAllCatalogs({
    required String apiBase,
    required String userToken,
    required String title,
  }) async {
    final encodedQuery = Uri.encodeQueryComponent(title);
    final perCatalog = await Future.wait(
      NetMirrorConstants.catalogs.map((catalog) async {
        try {
          final json = await _fetchNewTvJson(
            apiBase: apiBase,
            path: '/newtv/search.php?s=$encodedQuery',
            headers: {'Ott': catalog.ott, 'Usertoken': userToken},
          );
          if (json is! Map<String, dynamic>) {
            return const <_SearchCandidate>[];
          }
          final rawResults = json['searchResult'];
          if (rawResults is! List) {
            return const <_SearchCandidate>[];
          }
          return _rankResults(
            catalog: catalog,
            rawResults: rawResults,
            targetTitle: title,
          );
        } catch (e) {
          _printLog('[NetMirror] Search failed on ${catalog.label}: $e');
          return const <_SearchCandidate>[];
        }
      }),
    );

    final all = perCatalog.expand((list) => list).toList();
    all.sort((a, b) => b.score.compareTo(a.score));
    return all;
  }

  List<_SearchCandidate> _rankResults({
    required NetMirrorCatalog catalog,
    required List<dynamic> rawResults,
    required String targetTitle,
  }) {
    final normalizedTarget = _normalizeTitle(targetTitle);
    final out = <_SearchCandidate>[];

    for (final item in rawResults) {
      if (item is! Map) continue;
      final id = item['id']?.toString() ?? '';
      final rawTitle = _decodeHtmlEntities(item['t']?.toString() ?? '');
      if (id.isEmpty || rawTitle.isEmpty) continue;

      final normalizedItem = _normalizeTitle(rawTitle);
      int score = 0;

      if (normalizedItem == normalizedTarget) {
        score += 100;
      } else if (normalizedItem.startsWith(normalizedTarget) ||
          normalizedTarget.startsWith(normalizedItem)) {
        score += 60;
      } else if (normalizedItem.contains(normalizedTarget)) {
        score += 40;
      } else {
        final overlap = _tokenOverlapScore(normalizedTarget, normalizedItem);
        if (overlap == 0) continue;
        score += overlap;
      }

      out.add(
        _SearchCandidate(
          catalog: catalog,
          id: id,
          title: rawTitle,
          score: score,
        ),
      );
    }

    return out;
  }

  bool _matchesPostMetadata(
    Map<String, dynamic> post, {
    required bool isMovie,
    required String? targetYear,
  }) {
    final postType = post['type']?.toString().toLowerCase();
    final hasSeasons =
        post['season'] is List && (post['season'] as List).isNotEmpty;
    final hasEpisodeObjs =
        post['episodes'] is List &&
        (post['episodes'] as List).any((e) => e is Map);

    if (isMovie) {
      if (postType == 't' || hasSeasons || hasEpisodeObjs) {
        return false;
      }
    } else {
      if (postType == 'm' && !hasSeasons && !hasEpisodeObjs) {
        return false;
      }
    }

    final postYear = _extractYear(
      post['year']?.toString() ?? post['released']?.toString(),
    );
    if (targetYear != null && postYear != null) {
      final diff = (int.parse(postYear) - int.parse(targetYear)).abs();
      if (diff > 2) return false;
    }

    return true;
  }

  Future<String?> _resolveEpisodeId({
    required String apiBase,
    required NetMirrorCatalog catalog,
    required String userToken,
    required Map<String, dynamic> post,
    required int season,
    required int episode,
  }) async {
    final rawSeasons = post['season'];
    if (rawSeasons is List && rawSeasons.isNotEmpty) {
      String? targetSeasonId;
      bool isSelectedSeason = false;
      for (final entry in rawSeasons) {
        if (entry is! Map) continue;
        final sNum = _extractInt(entry['s']?.toString());
        if (sNum == season) {
          targetSeasonId = entry['id']?.toString();
          isSelectedSeason = entry['selected'] == true;
          break;
        }
      }
      if (targetSeasonId == null || targetSeasonId.isEmpty) {
        return null;
      }

      var startPage = 1;
      if (isSelectedSeason && post['episodes'] is List) {
        final inlineMatched = _findEpisodeInList(
          post['episodes'] as List,
          episode: episode,
        );
        if (inlineMatched != null) return inlineMatched;

        final hasInlineNext = _isTruthyFlag(post['nextPageShow']);
        if (!hasInlineNext) return null;
        startPage = 2;
      }

      for (var page = startPage; page <= 10; page++) {
        final epJson = await _fetchNewTvJson(
          apiBase: apiBase,
          path:
              '/newtv/episodes.php?id=${Uri.encodeQueryComponent(targetSeasonId)}&page=$page',
          headers: {'Ott': catalog.ott, 'Usertoken': userToken},
        );
        if (epJson is! Map<String, dynamic>) break;

        final rawEps = epJson['episodes'];
        if (rawEps is List) {
          final matched = _findEpisodeInList(rawEps, episode: episode);
          if (matched != null) return matched;
        }

        if (!_isTruthyFlag(epJson['nextPageShow'])) break;
      }
      return null;
    }

    final inlineEps = post['episodes'];
    if (inlineEps is List) {
      return _findEpisodeInList(inlineEps, season: season, episode: episode);
    }
    return null;
  }

  String? _findEpisodeInList(
    List<dynamic> rawEpisodes, {
    int? season,
    required int episode,
  }) {
    for (final entry in rawEpisodes) {
      if (entry is! Map) continue;
      if (season != null) {
        final sNum = _extractSeasonFromEntry(entry);
        if (sNum != null && sNum != season) continue;
      }
      final epNum = _extractInt(entry['ep']?.toString());
      if (epNum == episode) {
        final id = entry['id']?.toString();
        if (id != null && id.isNotEmpty) return id;
      }
    }
    return null;
  }

  int? _extractSeasonFromEntry(Map<dynamic, dynamic> entry) {
    final direct = _extractInt(entry['s']?.toString());
    if (direct != null) return direct;
    final info = entry['info'];
    if (info is List) {
      for (final item in info) {
        final match = RegExp(r'\bS(\d+)\b', caseSensitive: false)
            .firstMatch(item?.toString() ?? '');
        if (match != null) {
          return int.tryParse(match.group(1)!);
        }
      }
    }
    return null;
  }

  Future<ScrapeResult> _resolveStream({
    required String apiBase,
    required NetMirrorCatalog catalog,
    required String userToken,
    required String playableId,
  }) async {
    final playerJson = await _fetchNewTvJson(
      apiBase: apiBase,
      path: '/newtv/player.php?id=${Uri.encodeQueryComponent(playableId)}',
      headers: {'Ott': catalog.ott, 'Usertoken': userToken},
    );
    if (playerJson is! Map<String, dynamic>) {
      throw Exception('NetMirror: invalid player response');
    }

    final status = playerJson['status']?.toString().toLowerCase() ?? '';
    final videoLink = playerJson['video_link']?.toString() ?? '';
    if (status != 'ok' || videoLink.isEmpty) {
      throw Exception('NetMirror: stream unavailable (status: $status)');
    }

    final referer = (playerJson['referer']?.toString().isNotEmpty ?? false)
        ? playerJson['referer'].toString()
        : NetMirrorConstants.main;

    // Downstream variant playlists and segments reject requests missing Referer, hd=on, and NewTV UA.
    final playHeaders = <String, String>{
      'Referer': referer,
      'Cookie': 'hd=on',
      'User-Agent': NetMirrorConstants.newTvUserAgent,
    };

    // Reject audio-only collection stubs and the 220884 rate-limit/OTP placeholder video.
    final masterResponse = await _dio.get<String>(
      videoLink,
      options: Options(
        responseType: ResponseType.plain,
        headers: playHeaders,
      ),
    );
    final masterBody = masterResponse.data ?? '';
    if (!masterBody.contains('#EXT-X-STREAM-INF') ||
        masterBody.contains('/files/220884/') ||
        masterBody.contains('in=unknown::ni')) {
      throw Exception('NetMirror: master playlist is not a playable stream');
    }

    _printLog(
      '[NetMirror] Resolved HLS stream on ${catalog.label}: $videoLink',
    );
    return ScrapeResult(
      server: 'NetMirror (${catalog.label})',
      sources: [ScrapeSource(url: videoLink, quality: 'auto')],
      subtitles: const [],
      headers: playHeaders,
    );
  }

  static bool _isTruthyFlag(dynamic value) =>
      value == true ||
      value == 1 ||
      value?.toString() == '1' ||
      value?.toString().toLowerCase() == 'true';

  static dynamic _decodeJson(dynamic raw) {
    if (raw == null) return null;
    if (raw is Map || raw is List) return raw;
    final text = raw.toString().trim();
    if (text.isEmpty) return null;
    try {
      return jsonDecode(text);
    } catch (_) {
      return null;
    }
  }

  static String? _extractYear(String? value) {
    if (value == null || value.isEmpty) return null;
    final match = RegExp(r'\b(19\d{2}|20\d{2})\b').firstMatch(value);
    return match?.group(1);
  }

  static int? _extractInt(String? value) {
    if (value == null || value.isEmpty) return null;
    final match = RegExp(r'\d+').firstMatch(value);
    return match != null ? int.tryParse(match.group(0)!) : null;
  }

  static String _decodeHtmlEntities(String input) => input
      .replaceAll('&amp;', '&')
      .replaceAll('&#34;', '"')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll('&apos;', "'");

  static String _normalizeTitle(String input) => input
      .toLowerCase()
      .replaceAll('&', ' and ')
      .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  static int _tokenOverlapScore(String target, String candidate) {
    final targetTokens = target.split(' ').where((t) => t.isNotEmpty).toSet();
    final candidateTokens = candidate
        .split(' ')
        .where((t) => t.isNotEmpty)
        .toSet();
    if (targetTokens.isEmpty || candidateTokens.isEmpty) return 0;
    final matches = targetTokens.intersection(candidateTokens).length;
    if (matches < targetTokens.length) return 0;
    return 25 - (candidateTokens.length - targetTokens.length).abs() * 3;
  }
}

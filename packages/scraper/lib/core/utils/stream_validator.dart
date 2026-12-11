import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:scraper/core/models/scrape_result.dart';

/// Shared HTTP stream validation and external subtitle lookup helpers.
class StreamValidator {
  static const String subVdrkBaseUrl = 'https://sub.vdrk.site';

  /// Verifies that [url] responds successfully (< 400) and does not return an HTML error page.
  static Future<bool> isPlayable(
    Dio dio,
    String url, {
    Map<String, String>? headers,
  }) async {
    try {
      final resp = await dio.get<ResponseBody>(
        url,
        options: Options(
          headers: {
            ...?headers,
            'Range': 'bytes=0-1023',
          },
          responseType: ResponseType.stream,
          receiveTimeout: const Duration(seconds: 6),
          sendTimeout: const Duration(seconds: 6),
          validateStatus: (_) => true,
        ),
      );
      final body = resp.data;
      final status = resp.statusCode ?? 0;
      if (status < 200 || status >= 400) {
        if (body != null) {
          await body.stream.listen((_) {}, cancelOnError: true).cancel();
        }
        return false;
      }

      if (body == null) return true;

      final chunks = <int>[];
      await for (final chunk in body.stream) {
        chunks.addAll(chunk);
        if (chunks.length >= 256) break;
      }
      if (chunks.isEmpty) return false;

      // Reject HTML error/block pages masquerading with 200 status.
      final head = utf8.decode(chunks.take(128).toList(), allowMalformed: true)
          .trimLeft()
          .toLowerCase();
      if (head.startsWith('<!doctype') || head.startsWith('<html')) {
        return false;
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Fetches VTT subtitles from `sub.vdrk.site` for the given TMDB title.
  static Future<List<ScrapeSubtitle>> fetchVdrkSubtitles(
    Dio dio, {
    required int tmdbId,
    int? season,
    int? episode,
    Map<String, String>? headers,
  }) async {
    final path = (season != null && episode != null)
        ? '/v2/tv/$tmdbId/$season/$episode'
        : '/v2/movie/$tmdbId';
    try {
      final resp = await dio.get<dynamic>(
        '$subVdrkBaseUrl$path',
        options: Options(
          responseType: ResponseType.plain,
          headers: headers,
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
      if (decoded is! List) return const [];

      final subs = <ScrapeSubtitle>[];
      for (final item in decoded) {
        if (item is! Map) continue;
        final file = item['file']?.toString() ?? '';
        final label = item['label']?.toString() ?? 'Unknown';
        if (file.isNotEmpty) {
          subs.add(ScrapeSubtitle(url: file, label: label, lang: label));
        }
      }
      return subs;
    } catch (_) {
      return const [];
    }
  }
}

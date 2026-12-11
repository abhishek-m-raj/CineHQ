import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scraper/core/provider/provider.dart';
import 'package:scraper/core/utils/aes_gcm.dart';
import 'package:scraper/providers/provider_scraper.dart';
import 'package:scraper/providers/vidnest/scraper.dart';
import 'package:scraper/providers/vidrock/constants.dart';
import 'package:scraper/providers/vidrock/scraper.dart';

typedef _MockResponder =
    Future<ResponseBody> Function(RequestOptions options);

class _FakeHttpClientAdapter implements HttpClientAdapter {
  final _MockResponder _responder;

  _FakeHttpClientAdapter(this._responder);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) => _responder(options);

  @override
  void close({bool force = false}) {}
}

ResponseBody _jsonResponse(Object body, {int statusCode = 200}) =>
    ResponseBody.fromString(
      jsonEncode(body),
      statusCode,
      headers: {
        Headers.contentTypeHeader: ['application/json; charset=utf-8'],
      },
    );

ResponseBody _textResponse(String body, {int statusCode = 200}) =>
    ResponseBody.fromString(body, statusCode);

void main() {
  group('AesGcm', () {
    test('decrypts AES-256-GCM payload and rejects tampered tag', () {
      final key = AesGcm.decodeHex(VidRockConstants.aesKeyHex);
      const valid =
          'ECEyQ1RldoeYqbrL2n152l6eJRKIzwiDdjCVhNzS5zSUF9bWX3OcBvO5czGzp3uJ3H8nNlSmcbQJgTwc7LxzonKkB9HzzQ';
      expect(
        AesGcm.decryptBase64UrlToUtf8(key: key, encodedPayload: valid),
        equals('https://planetaryodyssey.xyz/movie/ok.m3u8'),
      );

      final raw = AesGcm.decodeBase64Url(valid);
      raw[raw.length - 1] ^= 0xff;
      final tampered = base64UrlEncode(raw).replaceAll('=', '');
      expect(
        () => AesGcm.decryptBase64UrlToUtf8(key: key, encodedPayload: tampered),
        throwsFormatException,
      );
    });
  });

  group('Provider registration', () {
    test('registers VidRock and VidNest in ProviderScraperEngine', () {
      final engine = ProviderScraperEngine();
      final providers = engine.getProviders();
      expect(providers.any((p) => p.provider == Provider.vidrock), isTrue);
      expect(providers.any((p) => p.provider == Provider.vidnest), isTrue);
      expect(engine.getScraper(Provider.vidrock), isA<VidRockScraper>());
      expect(engine.getScraper(Provider.vidnest), isA<VidNestScraper>());
    });
  });

  group('VidRockScraper', () {
    test(
      'decrypts movie streams, skips 502 server, prefers English, and attaches subtitles',
      () async {
        final dio = Dio();
        dio.httpClientAdapter = _FakeHttpClientAdapter((options) async {
          final uri = options.uri.toString();

          if (uri == 'https://sub.vdrk.site/v2/movie/27205') {
            return _jsonResponse([
              {
                'label': 'English',
                'file': 'https://cache.vdrk.site/v3/movie/27205/English.vtt',
              },
            ]);
          }

          if (uri == 'https://vidrock.net/api/movie/27205') {
            return _jsonResponse({
              'Solara': {
                'url':
                    'IDFCU2R1hpeoucrbvA6EgA7t5WtUE_4DVIw_n48mEeswcgz16-8SnZuXuwNArDDekcThfgWnqe61KPeHig',
                'language': 'Tamil',
                'type': 'hls',
              },
              'Atlas': {
                'url':
                    'ABEiM0RVZneImaq7FDvPJlEEEmCMB-ZQH-KeXdF0GypU5YN-NZ24-46INYn3KakzfbYi74dv_GD18UZXML3SWmYe5SI',
                'language': 'English',
                'type': 'hls',
              },
              'Nova': {
                'url':
                    'ECEyQ1RldoeYqbrL2n152l6eJRKIzwiDdjCVhNzS5zSUF9bWX3OcBvO5czGzp3uJ3H8nNlSmcbQJgTwc7LxzonKkB9HzzQ',
                'language': 'English',
                'type': 'hls',
              },
            });
          }

          if (uri == 'https://cdn2.ngcloud.app/movie/dead.m3u8') {
            return _textResponse('Bad Gateway', statusCode: 502);
          }

          if (uri == 'https://planetaryodyssey.xyz/movie/ok.m3u8') {
            return _textResponse('#EXTM3U\n#EXT-X-STREAM-INF:BANDWIDTH=1000\n1080.m3u8');
          }

          return _textResponse('Not Found', statusCode: 404);
        });

        final scraper = VidRockScraper(dio: dio);
        final result = await scraper.scrapeMovie(
          tmdbId: 27205,
          title: 'Inception',
          releaseDate: '2010-07-16',
        );

        expect(result.server, equals('VidRock (Nova)'));
        expect(
          result.sources.single.url,
          equals('https://planetaryodyssey.xyz/movie/ok.m3u8'),
        );
        expect(result.subtitles.single.label, equals('English'));
        expect(result.headers['Referer'], equals('https://vidrock.net/'));
      },
    );

    test(
      'resolves hls2.vdrk.site JSON CDN array and unwraps proxy.vidrock.store',
      () async {
        final dio = Dio();
        dio.httpClientAdapter = _FakeHttpClientAdapter((options) async {
          final uri = options.uri.toString();

          if (uri == 'https://sub.vdrk.site/v2/tv/1396/1/1') {
            return _jsonResponse([]);
          }

          if (uri == 'https://vidrock.net/api/tv/1396/1/1') {
            return _jsonResponse({
              'CdnServer': {
                'url':
                    'MEFSY3SFlqe4ydrb5p-OdVyXoyp9MAGN24dtJSu1z2bFJZkobeig5v1wIqs7C9im49sAAp52Y9qi-0xxu1U',
                'language': 'English',
                'type': 'hls',
              },
            });
          }

          if (uri == 'https://hls2.vdrk.site/tv/1396/1/1') {
            return _jsonResponse([
              {
                'resolution': 1080,
                'url':
                    'https://proxy.vidrock.store/https%3A%2F%2Fcdn.example%2F1080.m3u8',
              },
            ]);
          }

          if (uri == 'https://cdn.example/1080.m3u8') {
            expect(options.headers['Referer'], equals('https://lok-lok.cc/'));
            return _textResponse('#EXTM3U\n#EXTINF:4,\nseg0.ts');
          }

          return _textResponse('Not Found', statusCode: 404);
        });

        final scraper = VidRockScraper(dio: dio);
        final result = await scraper.scrapeTVShow(
          tmdbId: 1396,
          title: 'Breaking Bad',
          season: 1,
          episode: 1,
          firstAirDate: '2008-01-20',
        );

        expect(result.server, equals('VidRock (CdnServer)'));
        expect(result.sources.single.url, equals('https://cdn.example/1080.m3u8'));
        expect(result.sources.single.quality, equals('1080p'));
      },
    );
  });

  group('VidNestScraper', () {
    test(
      'decrypts v2 encrypted payload, sends _n nonce, and falls over from 502 server',
      () async {
        final dio = Dio();
        dio.httpClientAdapter = _FakeHttpClientAdapter((options) async {
          final uri = options.uri.toString();

          if (uri == 'https://sub.vdrk.site/v2/movie/27205') {
            return _jsonResponse([]);
          }

          if (uri.startsWith('https://promox.vidnest.fun/yflix/movie/27205')) {
            expect(options.uri.queryParameters['_n'], isNotEmpty);
            return _textResponse('Bad Gateway', statusCode: 502);
          }

          if (uri.startsWith('https://promox.vidnest.fun/flixhq/movie/27205')) {
            expect(options.uri.queryParameters['_n'], isNotEmpty);
            return _jsonResponse({
              'v': 2,
              'n': 'nonce_test_1',
              'd':
                  'QFFic4SVprfI2er7E3Vv15CcHAqnvaRo9a4OrrpxPVP2tR6IZzvj8F_zOCfuSwSTfoima7EMfot7ZjR02-0CaN0cmmu6EkuIg2AwWVOnjcbBtdoAGGhjAc0sUfHTJOpNPaqd7E_xdGKgpxYhNDV9qUVntY5eD8KDDXiObrbp5_IQv33fyAOCWGs9GFyT3FvmWjTTCcyOuotwBC-YM7FvgaTZPEzOpPRlD2h71hHLb54goWYBgZgK4RBNlK_hMkYYSJLyQgymcFMtMDKrCRwriMoOBFNTsA',
            });
          }

          if (uri == 'https://ss-cf.earn-14.workers.dev/hls/master.m3u8') {
            return _textResponse('#EXTM3U\n#EXT-X-STREAM-INF:BANDWIDTH=1000\n720.m3u8');
          }

          return _textResponse('Not Found', statusCode: 404);
        });

        final scraper = VidNestScraper(dio: dio);
        final result = await scraper.scrapeMovie(
          tmdbId: 27205,
          title: 'Inception',
          releaseDate: '2010-07-16',
        );

        expect(result.server, equals('VidNest (Beta)'));
        expect(
          result.sources.single.url,
          equals('https://ss-cf.earn-14.workers.dev/hls/master.m3u8'),
        );
        expect(
          result.subtitles.single.url,
          equals('https://ss-cf.earn-14.workers.dev/sub/en.vtt'),
        );
      },
    );

    test(
      'parses multi-stream array, skips 404 stream, and falls back to vdrk subtitles',
      () async {
        final dio = Dio();
        dio.httpClientAdapter = _FakeHttpClientAdapter((options) async {
          final uri = options.uri.toString();

          if (uri == 'https://sub.vdrk.site/v2/tv/1396/1/1') {
            return _jsonResponse([
              {
                'label': 'English',
                'file': 'https://cache.vdrk.site/v3/tv/1396/1/1/en.vtt',
              },
            ]);
          }

          if (uri.startsWith('https://promox.vidnest.fun/yflix/tv/1396/1/1')) {
            return _textResponse('Not Found', statusCode: 404);
          }
          if (uri.startsWith('https://promox.vidnest.fun/flixhq/tv/1396/1/1')) {
            return _textResponse('Not Found', statusCode: 404);
          }

          if (uri.startsWith('https://promox.vidnest.fun/rogflix/tv/1396/1/1')) {
            return _jsonResponse({'url': 'https://dead.cdn/master.txt'});
          }
          if (uri == 'https://dead.cdn/master.txt') {
            return _textResponse('<html>404</html>', statusCode: 404);
          }

          if (uri.startsWith('https://promox.vidnest.fun/vidzee/tv/1396/1/1')) {
            return _jsonResponse({
              'streams': [
                {
                  'url': 'https://s1.streamflixserver.site/tv/1396/s01e01.mkv',
                  'language': 'English',
                  'quality': 'auto',
                  'headers': {'Referer': 'https://s1.streamflixserver.site/'},
                },
              ],
            });
          }

          if (uri == 'https://s1.streamflixserver.site/tv/1396/s01e01.mkv') {
            expect(
              options.headers['Referer'],
              equals('https://s1.streamflixserver.site/'),
            );
            return _textResponse('MKV_BYTES', statusCode: 206);
          }

          return _textResponse('Not Found', statusCode: 404);
        });

        final scraper = VidNestScraper(dio: dio);
        final result = await scraper.scrapeTVShow(
          tmdbId: 1396,
          title: 'Breaking Bad',
          season: 1,
          episode: 1,
          firstAirDate: '2008-01-20',
        );

        expect(result.server, equals('VidNest (Gama)'));
        expect(
          result.sources.single.url,
          equals('https://s1.streamflixserver.site/tv/1396/s01e01.mkv'),
        );
        expect(
          result.subtitles.single.url,
          equals('https://cache.vdrk.site/v3/tv/1396/1/1/en.vtt'),
        );
      },
    );
  });
}

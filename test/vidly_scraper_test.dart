import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scraper/core/provider/provider.dart';
import 'package:scraper/providers/provider_scraper.dart';
import 'package:scraper/providers/vidly/constants.dart';
import 'package:scraper/providers/vidly/scraper.dart';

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

int _imul32(int a, int b) {
  final aLo = a & 0xffff;
  final aHi = (a >>> 16) & 0xffff;
  final bLo = b & 0xffff;
  final bHi = (b >>> 16) & 0xffff;
  return ((aLo * bLo) + (((aHi * bLo + aLo * bHi) & 0xffff) << 16)) &
      0xffffffff;
}

String _sealPayload(Map<String, dynamic> payload) {
  final nonce = Uint8List.fromList(List<int>.generate(12, (i) => i + 1));
  final plain = Uint8List.fromList(utf8.encode(jsonEncode(payload)));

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
  for (var i = 0; i < plain.length; i++) {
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
    plain[i] ^= (r >>> ((i & 3) * 8)) & 0xff;
  }

  final combined = Uint8List(nonce.length + plain.length)
    ..setRange(0, nonce.length, nonce)
    ..setRange(nonce.length, nonce.length + plain.length, plain);
  return 'v1.${base64UrlEncode(combined).replaceAll('=', '')}';
}

void main() {
  group('Vidly decryption', () {
    test('decrypts v1 payload and rejects invalid prefix', () {
      final sealed = _sealPayload({
        'provider': {'id': 'singularity', 'label': 'Edge'},
        'streams': [
          {'url': 'https://cdn.example/master.m3u8', 'quality': '1080p'},
        ],
      });

      final decrypted = VidlyScraper.decryptSealed(sealed);
      expect(decrypted['provider']['id'], equals('singularity'));
      expect(
        decrypted['streams'][0]['url'],
        equals('https://cdn.example/master.m3u8'),
      );

      expect(
        () => VidlyScraper.decryptSealed('v2.invalid'),
        throwsFormatException,
      );
    });
  });

  group('Provider registration', () {
    test('registers Vidly in ProviderScraperEngine', () {
      final engine = ProviderScraperEngine();
      final providers = engine.getProviders();
      expect(providers.any((p) => p.provider == Provider.vidly), isTrue);
      expect(engine.getScraper(Provider.vidly), isA<VidlyScraper>());
    });
  });

  group('VidlyScraper', () {
    test(
      'scrapes movie from initial sealed payload, normalizes 4K, and attaches subtitles',
      () async {
        final sealed = _sealPayload({
          'provider': {'id': 'orbit', 'label': 'Orbit'},
          'servers': [
            {'id': 'orbit', 'label': 'Orbit'},
          ],
          'streams': [
            {
              'url': 'https://cdn.example/1080.m3u8',
              'type': 'hls',
              'quality': '1080p',
              'thumbnails': 'https://cdn.example/thumbs.vtt',
              'subtitles': [],
            },
            {
              'url': 'https://cdn.example/4k.m3u8',
              'type': 'hls',
              'quality': '4K',
              'thumbnails': 'https://cdn.example/thumbs.vtt',
              'subtitles': [],
            },
          ],
        });

        final dio = Dio();
        dio.httpClientAdapter = _FakeHttpClientAdapter((options) async {
          final uri = options.uri.toString();

          if (uri == 'https://vidly.pro/movie/550') {
            return _textResponse(
              '<script>self.__next_f.push([1,"{\\"sealed\\":\\"$sealed\\",\\"token\\":\\"tok123\\"}"])</script>',
            );
          }

          if (uri == 'https://sub.vdrk.site/v2/movie/550') {
            return _jsonResponse([
              {
                'label': 'English',
                'file': 'https://cache.vdrk.site/v3/movie/550/English.vtt',
              },
            ]);
          }

          if (uri == 'https://cdn.example/1080.m3u8') {
            expect(options.headers['Referer'], equals('https://vidly.pro/'));
            expect(options.headers['Origin'], equals('https://vidly.pro'));
            return _textResponse('#EXTM3U\n#EXT-X-VERSION:3\n');
          }

          return _textResponse('not found', statusCode: 404);
        });

        final scraper = VidlyScraper(dio: dio);
        final result = await scraper.scrapeMovie(
          tmdbId: 550,
          title: 'Fight Club',
          releaseDate: '1999-10-15',
        );

        expect(result.server, equals('Vidly (Orbit)'));
        expect(result.sources.length, equals(2));
        expect(result.sources[0].url, equals('https://cdn.example/1080.m3u8'));
        expect(result.sources[0].quality, equals('1080p'));
        expect(result.sources[1].quality, equals('2160p'));
        expect(result.thumbnail, equals('https://cdn.example/thumbs.vtt'));
        expect(result.subtitles.length, equals(1));
        expect(result.subtitles.first.label, equals('English'));
      },
    );

    test(
      'falls back to /api/sources for TV when initial server fails and prefers English streams',
      () async {
        final initialSealed = _sealPayload({
          'provider': {'id': 'evion', 'label': 'Edge'},
          'servers': [
            {'id': 'evion', 'label': 'Edge'},
            {'id': 'prism', 'label': 'Prism'},
          ],
          'streams': [
            {
              'url': 'https://dead.example/edge.m3u8',
              'type': 'hls',
              'quality': '1080p',
              'subtitles': [],
            },
          ],
        });

        final prismSealed = _sealPayload({
          'provider': {'id': 'prism', 'label': 'Prism'},
          'servers': [
            {'id': 'evion', 'label': 'Edge'},
            {'id': 'prism', 'label': 'Prism'},
          ],
          'streams': [
            {
              'url': 'https://cdn.example/ukr-360.m3u8',
              'type': 'hls',
              'quality': '360p',
              'language': 'Ukr',
              'subtitles': [],
            },
            {
              'url': 'https://cdn.example/en-1080.m3u8',
              'type': 'hls',
              'quality': '1080p',
              'language': 'English',
              'subtitles': [
                {
                  'url': 'https://cdn.example/subs/en.vtt',
                  'lang': 'en',
                  'label': 'English',
                },
              ],
            },
          ],
        });

        final dio = Dio();
        dio.httpClientAdapter = _FakeHttpClientAdapter((options) async {
          final uri = options.uri.toString();

          if (uri == 'https://vidly.pro/tv/1396/1/1') {
            return _textResponse(
              '{"sealed":"$initialSealed","token":"tvtok"}',
            );
          }

          if (uri == 'https://sub.vdrk.site/v2/tv/1396/1/1') {
            return _jsonResponse([]);
          }

          if (uri == 'https://dead.example/edge.m3u8') {
            return _textResponse('Bad Gateway', statusCode: 502);
          }

          if (options.uri.path == '/api/sources' &&
              options.uri.queryParameters['provider'] == 'prism' &&
              options.uri.queryParameters['kind'] == 'tv' &&
              options.uri.queryParameters['tmdb'] == '1396' &&
              options.uri.queryParameters['s'] == '1' &&
              options.uri.queryParameters['e'] == '1' &&
              options.uri.queryParameters['t'] == 'tvtok') {
            return _textResponse(prismSealed);
          }

          if (uri == 'https://cdn.example/en-1080.m3u8') {
            return _textResponse('#EXTM3U\n#EXT-X-VERSION:3\n');
          }

          return _textResponse('not found', statusCode: 404);
        });

        final scraper = VidlyScraper(dio: dio);
        final result = await scraper.scrapeTVShow(
          tmdbId: 1396,
          title: 'Breaking Bad',
          season: 1,
          episode: 1,
          firstAirDate: '2008-01-20',
        );

        expect(result.server, equals('Vidly (Prism)'));
        expect(result.sources.length, equals(1));
        expect(
          result.sources.single.url,
          equals('https://cdn.example/en-1080.m3u8'),
        );
        expect(result.sources.single.quality, equals('1080p'));
        expect(result.subtitles.length, equals(1));
        expect(
          result.subtitles.single.url,
          equals('https://cdn.example/subs/en.vtt'),
        );
      },
    );
  });
}

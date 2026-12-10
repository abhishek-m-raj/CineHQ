import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scraper/core/provider/provider.dart';
import 'package:scraper/providers/netmirror/constants.dart';
import 'package:scraper/providers/netmirror/scraper.dart';
import 'package:scraper/providers/provider_scraper.dart';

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

ResponseBody _jsonResponse(
  Object body, {
  int statusCode = 200,
  Map<String, List<String>>? headers,
}) => ResponseBody.fromString(
  jsonEncode(body),
  statusCode,
  headers: {
    Headers.contentTypeHeader: ['application/json; charset=utf-8'],
    ...?headers,
  },
);

ResponseBody _textResponse(
  String body, {
  int statusCode = 200,
  Map<String, List<String>>? headers,
}) => ResponseBody.fromString(body, statusCode, headers: headers ?? {});

void main() {
  group('NetMirror registration', () {
    test('registers NetMirror in providerSources and engine', () {
      final engine = ProviderScraperEngine();
      final providers = engine.getProviders();
      expect(providers.any((p) => p.provider == Provider.netmirror), isTrue);
      expect(
        engine.getScraper(Provider.netmirror),
        isA<NetMirrorScraper>(),
      );
    });
  });

  group('NetMirrorScraper', () {
    test(
      'authenticates via OTP 111111 and scrapes movie with NewTV playback headers',
      () async {
        final dio = Dio();
        dio.httpClientAdapter = _FakeHttpClientAdapter((options) async {
          final uri = options.uri.toString();

          if (uri == 'https://mobiledetects.com/checknewtv.php') {
            return _jsonResponse({
              'token_hash': base64Encode(utf8.encode('https://tv.imgcdn.kim')),
            });
          }

          if (uri == 'https://tv.imgcdn.kim/newtv/otp.php') {
            expect(options.headers['Otp'], equals('111111'));
            expect(
              options.headers['User-Agent'],
              equals(NetMirrorConstants.newTvUserAgent),
            );
            return _jsonResponse({
              'otp': '111111',
              'status': 'ok',
              'usertoken': 'tok_111111',
            });
          }

          if (uri.startsWith('https://tv.imgcdn.kim/newtv/search.php')) {
            expect(options.headers['Usertoken'], equals('tok_111111'));
            if (options.headers['Ott'] == 'nf') {
              return _jsonResponse({
                'searchResult': [
                  {'id': '70131314', 't': 'Inception'},
                ],
              });
            }
            return _jsonResponse({'searchResult': []});
          }

          if (uri == 'https://tv.imgcdn.kim/newtv/post.php?id=70131314') {
            expect(options.headers['Ott'], equals('nf'));
            expect(options.headers['Usertoken'], equals('tok_111111'));
            return _jsonResponse({
              'title': 'Inception',
              'year': '2010',
              'type': 'm',
              'main_id': '70131314',
              'season': null,
              'episodes': [null],
            });
          }

          if (uri == 'https://tv.imgcdn.kim/newtv/player.php?id=70131314') {
            expect(
              options.headers['User-Agent'],
              equals(NetMirrorConstants.newTvUserAgent),
            );
            expect(options.headers['Ott'], equals('nf'));
            expect(options.headers['Usertoken'], equals('tok_111111'));
            return _jsonResponse({
              'status': 'ok',
              'ott': 'nf',
              'video_link':
                  'https://tv.imgcdn.kim/newtv/hls/nf/70131314.m3u8?in=signed',
              'referer': 'https://net89.cc',
            });
          }

          if (uri ==
              'https://tv.imgcdn.kim/newtv/hls/nf/70131314.m3u8?in=signed') {
            expect(options.headers['Referer'], equals('https://net89.cc'));
            expect(options.headers['Cookie'], equals('hd=on'));
            return _textResponse(
              '#EXTM3U\n'
              '#EXT-X-STREAM-INF:BANDWIDTH=1000000,RESOLUTION=1920x1080\n'
              'https://s20.freecdn1.top/files/70131314/1080p/1080p.m3u8?in=real\n',
            );
          }

          return _textResponse('Not Found', statusCode: 404);
        });

        final scraper = NetMirrorScraper(dio: dio);
        final result = await scraper.scrapeMovie(
          tmdbId: 27205,
          title: 'Inception',
          releaseDate: '2010-07-16',
        );

        expect(result.server, equals('NetMirror (Netflix)'));
        expect(
          result.sources.single.url,
          equals('https://tv.imgcdn.kim/newtv/hls/nf/70131314.m3u8?in=signed'),
        );
        expect(result.headers['Referer'], equals('https://net89.cc'));
        expect(result.headers['Cookie'], equals('hd=on'));
        expect(
          result.headers['User-Agent'],
          equals(NetMirrorConstants.newTvUserAgent),
        );
      },
    );

    test(
      'scrapes TV episode across Prime Video with pagination and rejects 220884 placeholder',
      () async {
        final dio = Dio();
        dio.httpClientAdapter = _FakeHttpClientAdapter((options) async {
          final uri = options.uri.toString();

          if (uri == 'https://mobiledetects.com/checknewtv.php') {
            return _textResponse('error', statusCode: 502);
          }
          if (uri == 'https://mobidetect.art/checknewtv.php') {
            return _jsonResponse({
              'token_hash': base64Encode(utf8.encode('https://tv.imgcdn.kim')),
            });
          }

          if (uri == 'https://tv.imgcdn.kim/newtv/otp.php') {
            return _jsonResponse({
              'otp': '111111',
              'status': 'ok',
              'usertoken': 'tok_pv',
            });
          }

          if (uri.startsWith('https://tv.imgcdn.kim/newtv/search.php')) {
            final ott = options.headers['Ott'];
            if (ott == 'nf') {
              return _jsonResponse({
                'searchResult': [
                  {'id': '999999', 't': 'The Boys'},
                ],
              });
            }
            if (ott == 'pv') {
              return _jsonResponse({
                'searchResult': [
                  {'id': '0NSPK8CX', 't': 'The Boys'},
                  {'id': '0KRGHGZCHKS920ZQGY5LBRF7MA', 't': 'The Boys'},
                ],
              });
            }
            return _jsonResponse({'searchResult': []});
          }

          // Placeholder/unverified Netflix candidate returns 220884 -> must be rejected.
          if (uri == 'https://tv.imgcdn.kim/newtv/post.php?id=999999') {
            return _jsonResponse({
              'title': 'The Boys',
              'year': '2019',
              'type': 't',
              'season': [
                {'s': 'Season 1 (1 EP)', 'id': 'S1_BAD', 'selected': true},
              ],
              'episodes': [
                {'id': 'EP_BAD', 'ep': '2'},
              ],
              'nextPageShow': 0,
            });
          }

          // Movie with same name on PV should be skipped when scraping TV.
          if (uri == 'https://tv.imgcdn.kim/newtv/post.php?id=0NSPK8CX') {
            return _jsonResponse({
              'title': 'The Boys',
              'year': '2024',
              'type': 'm',
              'season': null,
            });
          }

          if (uri ==
              'https://tv.imgcdn.kim/newtv/post.php?id=0KRGHGZCHKS920ZQGY5LBRF7MA') {
            return _jsonResponse({
              'title': 'The Boys',
              'year': '2019',
              'type': 't',
              'season': [
                {'s': 'Season 1 (8 EP)', 'id': 'SEASON_1_ID', 'selected': false},
              ],
            });
          }

          if (uri.startsWith('https://tv.imgcdn.kim/newtv/episodes.php')) {
            final page = options.uri.queryParameters['page'];
            if (page == '1') {
              return _jsonResponse({
                'episodes': [
                  {'id': 'EP1_ID', 'ep': '1'},
                ],
                'nextPageShow': 1,
              });
            }
            return _jsonResponse({
              'episodes': [
                {'id': 'EP2_ID', 'ep': '2'},
              ],
              'nextPageShow': 0,
            });
          }

          if (uri == 'https://tv.imgcdn.kim/newtv/player.php?id=EP_BAD') {
            return _jsonResponse({
              'status': 'ok',
              'video_link': 'https://tv.imgcdn.kim/newtv/hls/nf/EP_BAD.m3u8',
              'referer': 'https://net89.cc',
            });
          }
          if (uri == 'https://tv.imgcdn.kim/newtv/hls/nf/EP_BAD.m3u8') {
            return _textResponse(
              '#EXTM3U\n'
              '#EXT-X-STREAM-INF:BANDWIDTH=1000000,RESOLUTION=1920x1080\n'
              'https://s0022.freecdn4.top/s21.freecdn4.top/files/220884/1080p/1080p.m3u8?in=unknown::ni::t\n',
            );
          }

          if (uri == 'https://tv.imgcdn.kim/newtv/player.php?id=EP2_ID') {
            expect(options.headers['Ott'], equals('pv'));
            return _jsonResponse({
              'status': 'ok',
              'video_link':
                  'https://tv.imgcdn.kim/newtv/hls/pv/EP2_ID.m3u8?in=signed',
              'referer': 'https://net89.cc',
            });
          }
          if (uri ==
              'https://tv.imgcdn.kim/newtv/hls/pv/EP2_ID.m3u8?in=signed') {
            return _textResponse(
              '#EXTM3U\n'
              '#EXT-X-STREAM-INF:BANDWIDTH=800000,RESOLUTION=1280x720\n'
              'https://s10.makhi22.top/files/EP2_ID/720p/720p.m3u8?in=real\n',
            );
          }

          return _textResponse('Not Found', statusCode: 404);
        });

        final scraper = NetMirrorScraper(dio: dio);
        final result = await scraper.scrapeTVShow(
          tmdbId: 76479,
          title: 'The Boys',
          season: 1,
          episode: 2,
          firstAirDate: '2019-07-26',
        );

        expect(result.server, equals('NetMirror (Prime Video)'));
        expect(
          result.sources.single.url,
          equals('https://tv.imgcdn.kim/newtv/hls/pv/EP2_ID.m3u8?in=signed'),
        );
      },
    );
  });
}

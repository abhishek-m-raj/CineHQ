import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:scraper/core/models/scrape_result.dart';
import 'package:scraper/core/utils/browser_scraper.dart';
import 'package:scraper/providers/vidsrcme/constants.dart';
import 'package:scraper/providers/vidsrcme/scraper.dart';
import 'package:scraper/providers/vidsrcme/vidsrcme.dart';

void main() {
  group('VidSrcMe configuration and mirror fallback', () {
    test('uses active vidsrc.sh domain and official mirrors', () {
      expect(VidSrcMeConstants.main, equals('https://vidsrc.sh'));
      expect(
        VidSrcMeConstants.mirrors,
        containsAll(['https://vidsrc2.ru', 'https://vidsrc.ir']),
      );
      expect(VidSrcMeConstants.icon, isNotEmpty);

      const info = VidSrcMeProviderInfo();
      expect(info.mainUrl.url, equals('https://vidsrc.sh'));
      expect(
        info.urls.map((s) => s.url).toList(),
        equals(['https://vidsrc2.ru', 'https://vidsrc.ir']),
      );
    });

    test('scrapeMovie falls back across mirrors when primary fails', () async {
      final attemptedUrls = <String>[];
      final scraper = VidSrcMeScraper(
        scrapeFn: (url, providerName, {log, timeout = const Duration(seconds: 20)}) async {
          attemptedUrls.add(url);
          if (url.startsWith('https://vidsrc.sh')) {
            throw Exception('Primary blocked');
          }
          return ScrapeResult(
            server: providerName,
            sources: const [
              ScrapeSource(url: 'https://cdn.example/master.m3u8', quality: 'auto'),
            ],
            subtitles: const [],
          );
        },
      );

      final result = await scraper.scrapeMovie(
        tmdbId: 1402181,
        title: 'Test Movie',
        releaseDate: '2025-01-01',
      );

      expect(attemptedUrls, equals([
        'https://vidsrc.sh/embed/movie/1402181',
        'https://vidsrc2.ru/embed/movie/1402181',
      ]));
      expect(result.sources.single.url, equals('https://cdn.example/master.m3u8'));
    });

    test('scrapeTVShow tries all mirrors and rethrows when all fail', () async {
      final attemptedUrls = <String>[];
      final scraper = VidSrcMeScraper(
        scrapeFn: (url, providerName, {log, timeout = const Duration(seconds: 20)}) async {
          attemptedUrls.add(url);
          throw StateError('Failed on $url');
        },
      );

      await expectLater(
        () => scraper.scrapeTVShow(
          tmdbId: 1399,
          title: 'Test Show',
          season: 1,
          episode: 2,
          firstAirDate: '2011-04-17',
        ),
        throwsA(isA<StateError>()),
      );

      expect(attemptedUrls, equals([
        'https://vidsrc.sh/embed/tv/1399/1/2',
        'https://vidsrc2.ru/embed/tv/1399/1/2',
        'https://vidsrc.ir/embed/tv/1399/1/2',
      ]));
    });
  });

  group('BrowserScraper URL and content-type guards', () {
    test('classifies stream, manifest, subtitle, and ignored URLs', () {
      expect(
        BrowserScraper.isManifestUrl('https://cdn.example.com/v1/master.m3u8?t=1'),
        isTrue,
      );
      expect(
        BrowserScraper.isStreamUrl('https://cdn.example.com/video/1080.mp4'),
        isTrue,
      );
      expect(
        BrowserScraper.isManifestUrl('https://cdn.example.com/video/1080.mp4'),
        isFalse,
      );
      expect(
        BrowserScraper.isSubtitleUrl('https://cdn.example.com/subs/en.vtt'),
        isTrue,
      );
      expect(
        BrowserScraper.isIgnoredUrl('https://cdn.example.com/seg-1.ts'),
        isTrue,
      );
      expect(
        BrowserScraper.isIgnoredUrl('https://vidsrc.sh/assets/disable-devtool.js'),
        isTrue,
      );
    });

    test('isSameSiteOrAllowedMainFrame allows same site and blocks ad redirects', () {
      final initial = Uri.parse('https://vidsrc.sh/embed/movie/1402181');
      expect(
        BrowserScraper.isSameSiteOrAllowedMainFrame(
          initial,
          Uri.parse('https://vidsrc.sh/embed/tv/1399/1/1'),
        ),
        isTrue,
      );
      expect(
        BrowserScraper.isSameSiteOrAllowedMainFrame(
          initial,
          Uri.parse('https://sub.vidsrc.sh/player'),
        ),
        isTrue,
      );
      expect(
        BrowserScraper.isSameSiteOrAllowedMainFrame(
          Uri.parse('https://www.2embed.cc/embed/609681'),
          Uri.parse('https://2embed.cc/embed/609681'),
        ),
        isTrue,
      );
      expect(
        BrowserScraper.isSameSiteOrAllowedMainFrame(
          initial,
          Uri.parse('https://lakberendezom.com/go/3456821'),
        ),
        isFalse,
      );
      expect(
        BrowserScraper.isSameSiteOrAllowedMainFrame(
          initial,
          Uri.parse('about:blank'),
        ),
        isFalse,
      );
    });

    test('isNonMediaContentType rejects HTML/text/JSON and allows video/binary', () {
      expect(BrowserScraper.isNonMediaContentType('text/html; charset=utf-8'), isTrue);
      expect(BrowserScraper.isNonMediaContentType('application/xhtml+xml'), isTrue);
      expect(BrowserScraper.isNonMediaContentType('text/plain'), isTrue);
      expect(BrowserScraper.isNonMediaContentType('application/json'), isTrue);
      expect(BrowserScraper.isNonMediaContentType('image/png'), isTrue);

      expect(BrowserScraper.isNonMediaContentType('video/mp4'), isFalse);
      expect(BrowserScraper.isNonMediaContentType('application/octet-stream'), isFalse);
      expect(BrowserScraper.isNonMediaContentType(null), isFalse);
      expect(BrowserScraper.isNonMediaContentType(''), isFalse);
    });
  });

  group('BrowserScraper.validateStreamCandidate', () {
    late HttpServer server;

    setUp(() async {
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((request) async {
        final path = request.uri.path;
        if (path == '/style/13.mp4') {
          request.response.statusCode = HttpStatus.ok;
          request.response.headers.contentType = ContentType.html;
          if (request.method != 'HEAD') {
            request.response.write('<html><body>Not a video</body></html>');
          }
        } else if (path == '/real.mp4') {
          request.response.statusCode = HttpStatus.ok;
          request.response.headers.contentType = ContentType('video', 'mp4');
          if (request.method != 'HEAD') {
            request.response.add([0, 0, 0, 24]);
          }
        } else if (path == '/no-head.mp4') {
          if (request.method == 'HEAD') {
            request.response.statusCode = HttpStatus.methodNotAllowed;
          } else {
            request.response.statusCode = HttpStatus.partialContent;
            request.response.headers.contentType = ContentType('video', 'mp4');
            request.response.add([0]);
          }
        } else {
          request.response.statusCode = HttpStatus.notFound;
        }
        await request.response.close();
      });
    });

    tearDown(() async {
      await server.close(force: true);
    });

    test('rejects fake .mp4 serving text/html', () async {
      final url = 'http://127.0.0.1:${server.port}/style/13.mp4';
      expect(await BrowserScraper.validateStreamCandidate(url), isFalse);
    });

    test('rejects missing 404 .mp4', () async {
      final url = 'http://127.0.0.1:${server.port}/missing.mp4';
      expect(await BrowserScraper.validateStreamCandidate(url), isFalse);
    });

    test('accepts real video/mp4 via HEAD', () async {
      final url = 'http://127.0.0.1:${server.port}/real.mp4';
      expect(await BrowserScraper.validateStreamCandidate(url), isTrue);
    });

    test('falls back to ranged GET when HEAD returns 405', () async {
      final url = 'http://127.0.0.1:${server.port}/no-head.mp4';
      expect(await BrowserScraper.validateStreamCandidate(url), isTrue);
    });
  });
}

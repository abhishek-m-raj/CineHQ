import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:scraper/core/models/scrape_result.dart';
import 'package:zikzak_inappwebview/zikzak_inappwebview.dart';
import 'logging.dart';

class BrowserScraper {
  static final RegExp _ignoredAssetPattern = RegExp(
    r'(?:^|/)(?:init\.[^/?#]+|seg[-_]?[^/?#]*\.(?:m4s|ts))(?:\?|$)|'
    r'\.(?:ts|m4s|key|png|jpe?g|webp|gif|svg|ico|woff2?|ttf|css|js)(?:[?#]|$)',
    caseSensitive: false,
  );

  static final RegExp _subtitleUrlPattern = RegExp(
    r'\.(?:vtt|srt)(?:[?#]|$)',
    caseSensitive: false,
  );

  static final RegExp _manifestUrlPattern = RegExp(
    r'\.(?:m3u8|mpd)(?:[?#]|$)|(?:^|[/?=&])m3u8(?:[/?=&]|$)|/stream/mpd(?:[/?#]|$)',
    caseSensitive: false,
  );

  static final RegExp _mp4UrlPattern = RegExp(
    r'\.mp4(?:[?#]|$)',
    caseSensitive: false,
  );

  static bool isHttpUrl(String url) {
    final lower = url.toLowerCase();
    return lower.startsWith('http://') || lower.startsWith('https://');
  }

  static bool isIgnoredUrl(String url) {
    if (!isHttpUrl(url)) return true;
    final lower = url.toLowerCase();
    if (lower.contains('disable-devtool') ||
        lower.contains('doubleclick.net') ||
        lower.contains('googlesyndication')) {
      return true;
    }
    return _ignoredAssetPattern.hasMatch(url);
  }

  static bool isSubtitleUrl(String url) =>
      !isIgnoredUrl(url) && _subtitleUrlPattern.hasMatch(url);

  static bool isManifestUrl(String url) =>
      !isIgnoredUrl(url) && _manifestUrlPattern.hasMatch(url);

  static bool isStreamUrl(String url) =>
      !isIgnoredUrl(url) &&
      (_manifestUrlPattern.hasMatch(url) || _mp4UrlPattern.hasMatch(url));

  static bool isNonMediaContentType(String? contentType) {
    if (contentType == null) return false;
    final mime = contentType.split(';').first.trim().toLowerCase();
    if (mime.isEmpty) return false;
    return mime.startsWith('text/') ||
        mime.startsWith('image/') ||
        mime == 'application/xhtml+xml' ||
        mime == 'application/json' ||
        mime == 'application/javascript' ||
        mime == 'application/x-javascript' ||
        mime == 'application/ecmascript';
  }

  static String _stripWww(String host) =>
      host.startsWith('www.') ? host.substring(4) : host;

  static bool isSameSiteOrAllowedMainFrame(Uri initialUri, Uri targetUri) {
    final scheme = targetUri.scheme.toLowerCase();
    if (scheme != 'http' && scheme != 'https') return false;
    final initialHost = _stripWww(initialUri.host.toLowerCase());
    final targetHost = _stripWww(targetUri.host.toLowerCase());
    if (initialHost.isEmpty || targetHost.isEmpty) return false;
    return targetHost == initialHost ||
        targetHost.endsWith('.$initialHost') ||
        initialHost.endsWith('.$targetHost');
  }

  @visibleForTesting
  static Future<bool> validateStreamCandidate(
    String url, {
    Map<String, String>? headers,
    Dio? dio,
  }) async {
    final ownDio = dio == null;
    final client = dio ??
        Dio(
          BaseOptions(
            connectTimeout: const Duration(seconds: 5),
            receiveTimeout: const Duration(seconds: 5),
            followRedirects: true,
            validateStatus: (_) => true,
          ),
        );

    try {
      final requestHeaders = <String, dynamic>{...?headers};

      Response<dynamic> resp = await client.head<dynamic>(
        url,
        options: Options(headers: requestHeaders),
      );

      if (resp.statusCode == 403 ||
          resp.statusCode == 405 ||
          resp.statusCode == 501) {
        resp = await client.get<ResponseBody>(
          url,
          options: Options(
            headers: {...requestHeaders, 'Range': 'bytes=0-0'},
            responseType: ResponseType.stream,
          ),
        );
        final body = resp.data;
        if (body is ResponseBody) {
          final sub = body.stream.listen((_) {}, cancelOnError: true);
          await sub.cancel();
        }
      }

      final status = resp.statusCode;
      if (status != null && (status == 404 || status == 410 || status >= 500)) {
        return false;
      }

      final contentType = resp.headers.value(Headers.contentTypeHeader);
      if (isNonMediaContentType(contentType)) {
        return false;
      }

      return true;
    } catch (_) {
      return true;
    } finally {
      if (ownDio) {
        client.close(force: true);
      }
    }
  }

  static Future<ScrapeResult> scrape(
    String url,
    String providerName, {
    void Function(String)? log,
    bool wrapInIframe = false,
    Duration timeout = const Duration(seconds: 30),
  }) async {
    final completer = Completer<ScrapeResult>();
    HeadlessInAppWebView? headlessWebView;
    Timer? timeoutTimer;
    Timer? pollTimer;
    bool cleanedUp = false;
    bool isValidatingCandidate = false;

    final List<ScrapeSubtitle> foundSubtitles = [];
    final Set<String> rejectedStreamUrls = {};
    String? foundStreamUrl;
    String? foundStreamOrigin;
    String? foundStreamReferer;

    void logInfo(String msg) {
      log?.call(msg);
      LoggerService.logInfo(msg);
    }

    void logDebug(String msg) {
      log?.call(msg);
      LoggerService.logDebug(msg);
    }

    void logWarning(String msg) {
      log?.call(msg);
      LoggerService.logWarning(msg);
    }

    void logError(String msg, [Object? error, StackTrace? stack]) {
      log?.call(msg);
      LoggerService.logError(msg, error, stack);
    }

    void addSubtitle(String subUrl, {String? label, String? lang}) {
      if (subUrl.isEmpty || !isHttpUrl(subUrl)) return;
      String inferredLang = (lang != null && lang.isNotEmpty) ? lang : 'Unknown';
      if (inferredLang == 'Unknown') {
        final langMatch = RegExp(
          r'(?:^|[/_.-])([a-zA-Z]{2,3})\.(?:vtt|srt)',
        ).firstMatch(subUrl);
        if (langMatch != null) {
          inferredLang = langMatch.group(1)!;
        }
      }
      final inferredLabel = (label != null && label.isNotEmpty)
          ? label
          : inferredLang;

      final existingIndex = foundSubtitles.indexWhere((s) => s.url == subUrl);
      if (existingIndex == -1) {
        logDebug(
          '[$providerName][WebView] Subtitle discovered: $inferredLabel ($inferredLang) -> $subUrl',
        );
        foundSubtitles.add(
          ScrapeSubtitle(url: subUrl, label: inferredLabel, lang: inferredLang),
        );
      } else if (label != null &&
          label.isNotEmpty &&
          foundSubtitles[existingIndex].label == 'Unknown') {
        foundSubtitles[existingIndex] = ScrapeSubtitle(
          url: subUrl,
          label: label,
          lang: inferredLang,
        );
      }
    }

    void onStreamDiscovered(
      String streamUrl, {
      String? origin,
      String? referer,
    }) {
      if (streamUrl.isEmpty ||
          isIgnoredUrl(streamUrl) ||
          rejectedStreamUrls.contains(streamUrl)) {
        return;
      }

      final bool isManifest = isManifestUrl(streamUrl);
      final bool alreadyHasManifest =
          foundStreamUrl != null && isManifestUrl(foundStreamUrl!);

      // Prefer adaptive manifests (.m3u8/.mpd) over raw .mp4 files.
      if (foundStreamUrl == null || (isManifest && !alreadyHasManifest)) {
        foundStreamUrl = streamUrl;
        if (origin != null && origin.isNotEmpty && origin != 'null') {
          foundStreamOrigin = origin;
        }
        if (referer != null && referer.isNotEmpty) {
          foundStreamReferer = referer;
        }
        logInfo(
          '[$providerName][WebView] Playable stream discovered: $foundStreamUrl',
        );
      }
    }

    final interceptorScript = UserScript(
      source: '''
      (function() {
        if (window.__cinehqHookInstalled) return;
        window.__cinehqHookInstalled = true;

        try {
          window.open = function() { return null; };
        } catch(e) {}

        // Neutralize anti-devtools scripts that blank or redirect the page in headless WebViews.
        try {
          Object.defineProperty(window, 'DisableDevtool', {
            configurable: true,
            get: function() { return function() {}; },
            set: function() {}
          });
        } catch(e) {}

        // Block popunder form submissions targeting a new window/tab.
        try {
          var origFormSubmit = HTMLFormElement.prototype.submit;
          HTMLFormElement.prototype.submit = function() {
            var target = (this.getAttribute('target') || this.target || '').toLowerCase();
            if (target === '_blank') return;
            return origFormSubmit.apply(this, arguments);
          };
        } catch(e) {}

        function sendToFlutter(payload) {
          try {
            var bridge = window.zikzak_inappwebview || window.flutter_inappwebview;
            if (bridge && typeof bridge.callHandler === 'function') {
              bridge.callHandler('ScraperHandler', JSON.stringify(payload));
            }
          } catch(e) {}
        }

        function resolveHttpUrl(rawUrl) {
          if (!rawUrl || typeof rawUrl !== 'string') return '';
          var trimmed = rawUrl.trim();
          if (!trimmed || trimmed.startsWith('blob:') || trimmed.startsWith('data:') || trimmed.startsWith('javascript:')) {
            return '';
          }
          try {
            var abs = new URL(trimmed, window.location.href).href;
            if (abs.startsWith('http://') || abs.startsWith('https://')) {
              return abs;
            }
          } catch(e) {}
          return '';
        }

        function isIgnoredAsset(u) {
          var lower = u.toLowerCase();
          return /\\/(?:init\\.[^/?#]+|seg[-_]?[^/?#]*\\.(?:m4s|ts))(?:\\?|\$)|\\.(?:ts|m4s|key|png|jpe?g|webp|gif|svg|ico|woff2?|ttf|css|js)(?:[?#]|\$)/.test(lower) ||
            lower.includes('disable-devtool') ||
            lower.includes('doubleclick.net') ||
            lower.includes('googlesyndication');
        }

        function isRejectedContentType(ct) {
          if (!ct) return false;
          var mime = ct.split(';')[0].trim().toLowerCase();
          if (!mime) return false;
          return mime.startsWith('text/') ||
            mime.startsWith('image/') ||
            mime === 'application/xhtml+xml' ||
            mime === 'application/json' ||
            mime === 'application/javascript' ||
            mime === 'application/x-javascript' ||
            mime === 'application/ecmascript';
        }

        function classifyUrl(rawUrl, contentType, allowMp4) {
          var abs = resolveHttpUrl(rawUrl);
          if (!abs || isIgnoredAsset(abs)) return null;
          var lower = abs.toLowerCase();
          var ct = (contentType || '').toLowerCase();

          if (/\\.(?:vtt|srt)(?:[?#]|\$)/.test(lower) || ct.includes('text/vtt') || ct.includes('x-subrip')) {
            return { kind: 'subtitle', url: abs };
          }
          if (isRejectedContentType(ct)) {
            return null;
          }
          if (/\\.(?:m3u8|mpd)(?:[?#]|\$)|(?:^|[/?=&])m3u8(?:[/?=&]|\$)|\\/stream\\/mpd(?:[/?#]|\$)/.test(lower) ||
              ct.includes('mpegurl') || ct.includes('dash+xml')) {
            return { kind: 'stream', url: abs };
          }
          if (allowMp4 && (/\\.mp4(?:[?#]|\$)/.test(lower) || ct.includes('video/mp4'))) {
            return { kind: 'stream', url: abs };
          }
          return null;
        }

        function notifyUrl(rawUrl, contentType, extra, allowMp4) {
          var match = classifyUrl(rawUrl, contentType, allowMp4 !== false);
          if (!match) return;
          sendToFlutter(Object.assign({
            kind: match.kind,
            url: match.url,
            origin: window.location.origin,
            referer: window.location.href
          }, extra || {}));
        }

        var originalFetch = window.fetch;
        if (typeof originalFetch === 'function') {
          window.fetch = async function() {
            var reqUrl = '';
            try {
              reqUrl = (typeof arguments[0] === 'string') ? arguments[0] : (arguments[0] && arguments[0].url) || '';
              // Defer raw .mp4 classification until response headers confirm it is not HTML.
              notifyUrl(reqUrl, '', null, false);
            } catch(e) {}
            var resp = await originalFetch.apply(this, arguments);
            try {
              var ct = (resp && resp.headers && resp.headers.get('content-type')) || '';
              notifyUrl((resp && resp.url) || reqUrl, ct, null, true);
            } catch(e) {}
            return resp;
          };
        }

        var originalOpen = XMLHttpRequest.prototype.open;
        XMLHttpRequest.prototype.open = function(method, reqUrl) {
          try {
            var urlStr = reqUrl ? String(reqUrl) : '';
            notifyUrl(urlStr, '', null, false);
            this.addEventListener('readystatechange', function() {
              if (this.readyState === 2 || this.readyState === 4) {
                try {
                  var ct = this.getResponseHeader('content-type') || '';
                  notifyUrl(this.responseURL || urlStr, ct, null, true);
                } catch(e) {}
              }
            });
          } catch(e) {}
          return originalOpen.apply(this, arguments);
        };

        try {
          var srcDesc = Object.getOwnPropertyDescriptor(HTMLMediaElement.prototype, 'src');
          if (srcDesc && srcDesc.set) {
            Object.defineProperty(HTMLMediaElement.prototype, 'src', {
              configurable: true,
              get: srcDesc.get,
              set: function(val) {
                notifyUrl(val ? String(val) : '', '');
                return srcDesc.set.call(this, val);
              }
            });
          }
        } catch(e) {}

        function scanMediaDom() {
          try {
            document.querySelectorAll('video, source').forEach(function(el) {
              var s = el.currentSrc || el.src || el.getAttribute('src');
              if (s) notifyUrl(s, '');
            });
            document.querySelectorAll('track').forEach(function(el) {
              var s = el.src || el.getAttribute('src');
              if (s) {
                notifyUrl(s, '', {
                  label: el.label || el.getAttribute('label') || '',
                  lang: el.srclang || el.getAttribute('srclang') || ''
                });
              }
            });
          } catch(e) {}
        }

        if (typeof MutationObserver !== 'undefined') {
          var obs = new MutationObserver(scanMediaDom);
          var startObs = function() {
            if (document.documentElement) {
              obs.observe(document.documentElement, {
                childList: true,
                subtree: true,
                attributes: true,
                attributeFilter: ['src']
              });
            }
          };
          if (document.documentElement) startObs();
          else document.addEventListener('DOMContentLoaded', startObs, { once: true });
        }
        setInterval(scanMediaDom, 1000);
      })();
      ''',
      injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
      forMainFrameOnly: false,
    );

    final autoPlayScript = UserScript(
      source: '''
      (function() {
        var selectors = '.jw-bigplay, #bigPlay, #pl_but, #play_button, .playbtnx, .plyr__control--overlaid, .play-button, .vjs-big-play-button, [aria-label*="Play" i]';
        function tryClickPlay() {
          try {
            var videos = document.querySelectorAll('video');
            for (var i = 0; i < videos.length; i++) {
              if (!videos[i].paused && videos[i].currentTime > 0) return;
            }
            var btn = document.querySelector(selectors);
            if (btn) btn.click();
          } catch(e) {}
        }
        setTimeout(tryClickPlay, 800);
        setTimeout(tryClickPlay, 2500);
      })();
      ''',
      injectionTime: UserScriptInjectionTime.AT_DOCUMENT_END,
      forMainFrameOnly: false,
    );

    void cleanup() {
      if (cleanedUp) return;
      cleanedUp = true;
      timeoutTimer?.cancel();
      pollTimer?.cancel();
      logDebug(
        '[$providerName][WebView] Cleaning up timers and disposing webview process',
      );
      final viewToDispose = headlessWebView;
      headlessWebView = null;
      if (viewToDispose != null) {
        Future.microtask(() async {
          try {
            await viewToDispose.dispose();
          } catch (e) {
            logDebug(
              '[$providerName][WebView] Exception during webview dispose: $e',
            );
          }
        });
      }
    }

    void handleDiscoveredMessage(String raw) {
      if (raw.isEmpty) return;
      if (raw.startsWith('{')) {
        try {
          final decoded = jsonDecode(raw);
          if (decoded is Map<String, dynamic>) {
            final kind = decoded['kind']?.toString();
            final targetUrl = decoded['url']?.toString() ?? '';
            if (kind == 'subtitle') {
              addSubtitle(
                targetUrl,
                label: decoded['label']?.toString(),
                lang: decoded['lang']?.toString(),
              );
            } else if (kind == 'stream') {
              onStreamDiscovered(
                targetUrl,
                origin: decoded['origin']?.toString(),
                referer: decoded['referer']?.toString(),
              );
            }
            return;
          }
        } catch (_) {}
      }

      if (isSubtitleUrl(raw)) {
        addSubtitle(raw);
      } else if (isStreamUrl(raw)) {
        onStreamDiscovered(raw);
      }
    }

    final parsedTargetUri = Uri.parse(url);
    final initialUrlRequest = wrapInIframe
        ? null
        : URLRequest(url: WebUri(url));
    final initialData = wrapInIframe
        ? InAppWebViewInitialData(
            data:
                "<html><body style='margin:0;padding:0;background:black;'><iframe id='player' src='$url' width='100%' height='100%' allow='autoplay; fullscreen; picture-in-picture' frameborder='0'></iframe></body></html>",
            // Keep baseUrl distinct from the iframe src so browsers do not
            // suppress the iframe as a self-referencing recursion loop.
            baseUrl: WebUri('${parsedTargetUri.origin}/__scraper__'),
          )
        : null;

    headlessWebView = HeadlessInAppWebView(
      initialUrlRequest: initialUrlRequest,
      initialData: initialData,
      initialSettings: InAppWebViewSettings(
        javaScriptEnabled: true,
        mediaPlaybackRequiresUserGesture: false,
        allowsInlineMediaPlayback: true,
        useOnLoadResource: true,
        useShouldOverrideUrlLoading: true,
        javaScriptCanOpenWindowsAutomatically: false,
        supportMultipleWindows: true,
        isInspectable: kDebugMode,
      ),
      initialUserScripts: UnmodifiableListView([
        interceptorScript,
        autoPlayScript,
      ]),
      onWebViewCreated: (controller) {
        logDebug(
          '[$providerName][WebView Lifecycle] WebViewController created successfully',
        );
        controller.addJavaScriptHandler(
          handlerName: 'ScraperHandler',
          callback: (args) {
            if (args.isEmpty) return;
            handleDiscoveredMessage(args.first.toString());
          },
        );
      },
      shouldOverrideUrlLoading: (controller, navigationAction) async {
        final targetUrl = navigationAction.request.url?.toString() ?? '';
        final lower = targetUrl.toLowerCase();
        if (lower.contains('disable-devtool')) {
          return NavigationActionPolicy.CANCEL;
        }
        if (navigationAction.isForMainFrame == true && targetUrl.isNotEmpty) {
          final targetUri = Uri.tryParse(targetUrl);
          if (targetUri == null ||
              !isSameSiteOrAllowedMainFrame(parsedTargetUri, targetUri)) {
            logDebug(
              '[$providerName][WebView] Blocked main-frame redirect to: $targetUrl',
            );
            return NavigationActionPolicy.CANCEL;
          }
        }
        return NavigationActionPolicy.ALLOW;
      },
      onCreateWindow: (controller, createWindowAction) async => false,
      onConsoleMessage: (controller, consoleMessage) {
        final level = consoleMessage.messageLevel?.name ?? 'LOG';
        logDebug(
          '[$providerName][WebView Console $level] ${consoleMessage.message}',
        );
      },
      onLoadResource: (controller, resource) {
        final reqUrl = resource.url.toString();
        if (isSubtitleUrl(reqUrl)) {
          addSubtitle(reqUrl);
        } else if (isStreamUrl(reqUrl)) {
          onStreamDiscovered(reqUrl);
        }
      },
      onReceivedError: (controller, request, error) {
        logWarning(
          '[$providerName][WebView Error] [${error.type}] ${error.description} on ${request.url}',
        );
      },
      onLoadStop: (controller, loadedUrl) {
        logDebug(
          '[$providerName][WebView] Main frame load completed at $loadedUrl',
        );
      },
    );

    pollTimer = Timer.periodic(const Duration(milliseconds: 500), (
      timer,
    ) async {
      if (foundStreamUrl == null ||
          isValidatingCandidate ||
          completer.isCompleted ||
          cleanedUp) {
        return;
      }

      final candidateUrl = foundStreamUrl!;
      final candidateOrigin = foundStreamOrigin;
      final candidateReferer = foundStreamReferer;

      String ua = '';
      try {
        final res = await headlessWebView?.webViewController
            ?.evaluateJavascript(source: 'navigator.userAgent')
            .timeout(const Duration(seconds: 2), onTimeout: () => null);
        if (res != null) {
          ua = res.toString();
          if (ua.startsWith('"') && ua.endsWith('"') && ua.length >= 2) {
            ua = ua.substring(1, ua.length - 1);
          }
        }
      } catch (_) {}

      if (completer.isCompleted || cleanedUp) return;

      final effectiveReferer = candidateReferer ?? url;
      final effectiveOrigin =
          candidateOrigin ?? Uri.parse(effectiveReferer).origin;

      final headers = <String, String>{
        'Referer': effectiveReferer,
        'Origin': effectiveOrigin,
      };
      if (ua.isNotEmpty && ua != 'null') {
        headers['User-Agent'] = ua;
      }

      if (!isManifestUrl(candidateUrl)) {
        isValidatingCandidate = true;
        final isValid = await validateStreamCandidate(
          candidateUrl,
          headers: headers,
        );
        isValidatingCandidate = false;

        if (completer.isCompleted || cleanedUp) return;

        if (!isValid) {
          logWarning(
            '[$providerName][WebView] Rejected non-media stream candidate: $candidateUrl',
          );
          rejectedStreamUrls.add(candidateUrl);
          if (foundStreamUrl == candidateUrl) {
            foundStreamUrl = null;
            foundStreamOrigin = null;
            foundStreamReferer = null;
          }
          return;
        }

        if (foundStreamUrl != null &&
            foundStreamUrl != candidateUrl &&
            isManifestUrl(foundStreamUrl!)) {
          return;
        }
      }

      timer.cancel();
      timeoutTimer?.cancel();

      completer.complete(
        ScrapeResult(
          server: providerName,
          sources: [ScrapeSource(url: candidateUrl, quality: 'auto')],
          subtitles: foundSubtitles,
          headers: headers,
        ),
      );

      cleanup();
    });

    timeoutTimer = Timer(timeout, () {
      if (!completer.isCompleted) {
        cleanup();
        completer.completeError(
          TimeoutException(
            'Timeout waiting for stream on $providerName ($url)',
          ),
        );
      }
    });

    try {
      logInfo(
        '[$providerName][WebView] Initializing HeadlessInAppWebView (mode: ${wrapInIframe ? 'iframe' : 'direct'}, timeout: ${timeout.inSeconds}s) for URL: $url',
      );
      await headlessWebView?.run();
    } catch (e, stack) {
      if (!completer.isCompleted) {
        cleanup();
        logError(
          '[$providerName][WebView] Failed to initialize HeadlessInAppWebView: $e',
          e,
          stack,
        );
        completer.completeError(e);
      }
    }
    return completer.future;
  }
}

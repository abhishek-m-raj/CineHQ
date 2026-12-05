import 'dart:async';
import 'dart:collection';
import 'dart:convert';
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

  static bool _isHttpUrl(String url) {
    final lower = url.toLowerCase();
    return lower.startsWith('http://') || lower.startsWith('https://');
  }

  static bool _isIgnoredUrl(String url) {
    if (!_isHttpUrl(url)) return true;
    final lower = url.toLowerCase();
    if (lower.contains('disable-devtool') ||
        lower.contains('doubleclick.net') ||
        lower.contains('googlesyndication')) {
      return true;
    }
    return _ignoredAssetPattern.hasMatch(url);
  }

  static bool _isSubtitleUrl(String url) =>
      !_isIgnoredUrl(url) && _subtitleUrlPattern.hasMatch(url);

  static bool _isManifestUrl(String url) =>
      !_isIgnoredUrl(url) && _manifestUrlPattern.hasMatch(url);

  static bool _isStreamUrl(String url) =>
      !_isIgnoredUrl(url) &&
      (_manifestUrlPattern.hasMatch(url) || _mp4UrlPattern.hasMatch(url));

  static Future<ScrapeResult> scrape(
    String url,
    String providerName, {
    void Function(String)? log,
    bool wrapInIframe = false,
  }) async {
    final completer = Completer<ScrapeResult>();
    HeadlessInAppWebView? headlessWebView;
    Timer? timeoutTimer;
    Timer? pollTimer;
    bool cleanedUp = false;

    final List<ScrapeSubtitle> foundSubtitles = [];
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
      if (subUrl.isEmpty || !_isHttpUrl(subUrl)) return;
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
      if (streamUrl.isEmpty || _isIgnoredUrl(streamUrl)) return;

      final bool isManifest = _isManifestUrl(streamUrl);
      final bool alreadyHasManifest =
          foundStreamUrl != null && _isManifestUrl(foundStreamUrl!);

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

        function classifyUrl(rawUrl, contentType) {
          var abs = resolveHttpUrl(rawUrl);
          if (!abs || isIgnoredAsset(abs)) return null;
          var lower = abs.toLowerCase();
          var ct = (contentType || '').toLowerCase();

          if (/\\.(?:vtt|srt)(?:[?#]|\$)/.test(lower) || ct.includes('text/vtt') || ct.includes('x-subrip')) {
            return { kind: 'subtitle', url: abs };
          }
          if (/\\.(?:m3u8|mpd)(?:[?#]|\$)|(?:^|[/?=&])m3u8(?:[/?=&]|\$)|\\/stream\\/mpd(?:[/?#]|\$)|\\.mp4(?:[?#]|\$)/.test(lower) ||
              ct.includes('mpegurl') || ct.includes('dash+xml') || ct.includes('video/mp4')) {
            return { kind: 'stream', url: abs };
          }
          return null;
        }

        function notifyUrl(rawUrl, contentType, extra) {
          var match = classifyUrl(rawUrl, contentType);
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
              notifyUrl(reqUrl, '');
            } catch(e) {}
            var resp = await originalFetch.apply(this, arguments);
            try {
              var ct = (resp && resp.headers && resp.headers.get('content-type')) || '';
              notifyUrl((resp && resp.url) || reqUrl, ct);
            } catch(e) {}
            return resp;
          };
        }

        var originalOpen = XMLHttpRequest.prototype.open;
        XMLHttpRequest.prototype.open = function(method, reqUrl) {
          try {
            var urlStr = reqUrl ? String(reqUrl) : '';
            notifyUrl(urlStr, '');
            this.addEventListener('readystatechange', function() {
              if (this.readyState === 2 || this.readyState === 4) {
                try {
                  var ct = this.getResponseHeader('content-type') || '';
                  notifyUrl(this.responseURL || urlStr, ct);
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

      if (_isSubtitleUrl(raw)) {
        addSubtitle(raw);
      } else if (_isStreamUrl(raw)) {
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
        if (_isSubtitleUrl(reqUrl)) {
          addSubtitle(reqUrl);
        } else if (_isStreamUrl(reqUrl)) {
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
      if (foundStreamUrl != null) {
        timer.cancel();
        timeoutTimer?.cancel();
        if (!completer.isCompleted) {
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

          if (completer.isCompleted) return;

          final effectiveReferer = foundStreamReferer ?? url;
          final effectiveOrigin =
              foundStreamOrigin ?? Uri.parse(effectiveReferer).origin;

          final headers = <String, String>{
            'Referer': effectiveReferer,
            'Origin': effectiveOrigin,
          };
          if (ua.isNotEmpty && ua != 'null') {
            headers['User-Agent'] = ua;
          }

          completer.complete(
            ScrapeResult(
              server: providerName,
              sources: [ScrapeSource(url: foundStreamUrl!, quality: 'auto')],
              subtitles: foundSubtitles,
              headers: headers,
            ),
          );

          cleanup();
        }
      }
    });

    timeoutTimer = Timer(const Duration(seconds: 30), () {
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
        '[$providerName][WebView] Initializing HeadlessInAppWebView (mode: ${wrapInIframe ? 'iframe' : 'direct'}, timeout: 30s) for URL: $url',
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

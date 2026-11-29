import 'dart:async';
import 'dart:collection';
import 'package:flutter/foundation.dart';
import 'package:scraper/core/models/scrape_result.dart';
import 'package:zikzak_inappwebview/zikzak_inappwebview.dart';
import 'logging.dart';

class BrowserScraper {
  static Future<ScrapeResult> scrape(
    String url,
    String providerName, {
    void Function(String)? log,
  }) async {
    final completer = Completer<ScrapeResult>();
    HeadlessInAppWebView? headlessWebView;
    Timer? timeoutTimer;
    Timer? pollTimer;

    final List<ScrapeSubtitle> foundSubtitles = [];
    String? foundStreamUrl;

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
      if (subUrl.isEmpty) return;
      String inferredLang = lang ?? 'Unknown';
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

    void onStreamDiscovered(String streamUrl) {
      if (foundStreamUrl == null && streamUrl.isNotEmpty) {
        foundStreamUrl = streamUrl;
        logInfo(
          '[$providerName][WebView] Playable stream manifest discovered: $foundStreamUrl',
        );
      }
    }

    final userScript = UserScript(
      source: '''
      (function() {
        function notifyFlutter(type, reqUrl) {
          if (reqUrl && typeof reqUrl === 'string') {
            if (reqUrl.includes('.m3u8') || reqUrl.includes('.mp4') || reqUrl.includes('.mpd') || reqUrl.includes('.vtt') || reqUrl.includes('.srt')) {
              window.flutter_inappwebview.callHandler('ScraperHandler', reqUrl);
            }
          }
        }

        const originalFetch = window.fetch;
        window.fetch = async function() {
          try {
            const reqUrl = (typeof arguments[0] === 'string') ? arguments[0] : (arguments[0]?.url || '');
            notifyFlutter('fetch', reqUrl);
          } catch(e) {}
          return originalFetch.apply(this, arguments);
        };

        const originalOpen = XMLHttpRequest.prototype.open;
        XMLHttpRequest.prototype.open = function(method, url) {
          try {
            notifyFlutter('xhr', url);
          } catch(e) {}
          return originalOpen.apply(this, arguments);
        };
      })();
      ''',
      injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
      forMainFrameOnly: false,
    );

    void cleanup() {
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

    headlessWebView = HeadlessInAppWebView(
      initialData: InAppWebViewInitialData(
        data:
            "<html><body style='margin:0;padding:0;background:black;'><iframe id='player' src='$url' width='100%' height='100%' allow='autoplay; fullscreen' frameborder='0'></iframe></body></html>",
        baseUrl: WebUri(url),
      ),
      initialSettings: InAppWebViewSettings(
        javaScriptEnabled: true,
        mediaPlaybackRequiresUserGesture: false,
        allowsInlineMediaPlayback: true,
        useShouldInterceptRequest: true,
        useShouldInterceptFetchRequest: true,
        useShouldInterceptAjaxRequest: true,
        isInspectable: kDebugMode,
      ),
      initialUserScripts: UnmodifiableListView([userScript]),
      onWebViewCreated: (controller) {
        logDebug(
          '[$providerName][WebView Lifecycle] WebViewController created successfully',
        );
        controller.addJavaScriptHandler(
          handlerName: 'ScraperHandler',
          callback: (args) {
            if (args.isEmpty) return;
            final String reqUrl = args.first.toString();

            if (reqUrl.contains('.vtt') || reqUrl.contains('.srt')) {
              addSubtitle(reqUrl);
            } else if (reqUrl.contains('.m3u8') ||
                reqUrl.contains('.mp4') ||
                reqUrl.contains('.mpd')) {
              onStreamDiscovered(reqUrl);
            }
          },
        );
      },
      onConsoleMessage: (controller, consoleMessage) {
        final level = consoleMessage.messageLevel?.name ?? 'LOG';
        logDebug(
          '[$providerName][WebView Console $level] ${consoleMessage.message}',
        );
      },
      onLoadResource: (controller, resource) {
        final reqUrl = resource.url.toString();
        if (reqUrl.contains('.vtt') || reqUrl.contains('.srt')) {
          addSubtitle(reqUrl);
        } else if (reqUrl.contains('.m3u8') ||
            reqUrl.contains('.mp4') ||
            reqUrl.contains('.mpd')) {
          onStreamDiscovered(reqUrl);
        }
      },
      onReceivedError: (controller, request, error) {
        logWarning(
          '[$providerName][WebView Error] [${error.type}] ${error.description} on ${request.url}',
        );
      },
      onLoadStop: (controller, loadedUrl) async {
        logDebug(
          '[$providerName][WebView] Main frame load completed at $loadedUrl',
        );
        try {
          await controller.evaluateJavascript(
            source: '''
             setTimeout(() => {
               const iframe = document.getElementById('player');
               if (iframe && iframe.contentWindow) {
                 const doc = iframe.contentWindow.document;
                 const playBtn = doc.querySelector('.jw-bigplay, #bigPlay, .plyr__control--overlaid, .play-button, .vjs-big-play-button');
                 if (playBtn) playBtn.click();
                 else doc.body.click();
               }
             }, 1000);
           ''',
          );
        } catch (_) {}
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
            ua =
                await headlessWebView?.webViewController?.evaluateJavascript(
                  source: "navigator.userAgent",
                ) ??
                '';
          } catch (_) {}

          final headers = {
            'Referer': url,
            'Origin': Uri.parse(url).origin,
            'User-Agent': ua.toString(),
          };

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
        '[$providerName][WebView] Initializing HeadlessInAppWebView (mode: iframe wrapper, timeout: 30s) for URL: $url',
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

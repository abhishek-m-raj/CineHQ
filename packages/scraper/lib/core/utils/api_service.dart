import 'dart:async';

import 'package:dio/dio.dart' as dio_pkg;
import 'package:flutter/foundation.dart';
import 'package:get_it/get_it.dart';
import 'package:zikzak_inappwebview/zikzak_inappwebview.dart';

import 'logging.dart';

class Response {
  final int statusCode;
  final String body;

  const Response({required this.statusCode, required this.body});
}

typedef ClientException = dio_pkg.DioException;

class ApiService {
  final dio_pkg.Dio _dio;

  ApiService(this._dio);

  Future<Response> fetch(
    String url, {
    Map<String, String>? headers,
    bool proxy = false,
    bool cfBypass = false,
  }) async {
    if (cfBypass && !kIsWeb) {
      try {
        return await _fetchWithCfBypass(url, headers: headers);
      } catch (_) {
        // Fall through to regular Dio
      }
    }

    final Map<String, String> finalHeaders = Map.from(headers ?? {});
    if (!finalHeaders.keys.any((k) => k.toLowerCase() == 'user-agent')) {
      finalHeaders['User-Agent'] =
          'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/122.0.0.0 Safari/537.36';
    }

    final dio_pkg.Response<String> resp = await _dio.get<String>(
      url,
      options: dio_pkg.Options(
        headers: finalHeaders,
        responseType: dio_pkg.ResponseType.plain,
      ),
    );
    return Response(statusCode: resp.statusCode ?? 0, body: resp.data ?? '');
  }

  Future<Response> _fetchWithCfBypass(
    String url, {
    Map<String, String>? headers,
  }) async {
    final completer = Completer<Response>();
    HeadlessInAppWebView? webView;

    LoggerService.logInfo(
      '[ApiService][CF Bypass] Launching headless webview process for: $url',
    );

    webView = HeadlessInAppWebView(
      initialUrlRequest: URLRequest(url: WebUri(url), headers: headers),
      initialSettings: InAppWebViewSettings(
        javaScriptEnabled: true,
        isInspectable: kDebugMode,
      ),
      onWebViewCreated: (controller) {
        LoggerService.logDebug(
          '[ApiService][CF Bypass] Webview process initialized',
        );
      },
      onLoadStart: (controller, loadedUrl) {
        LoggerService.logDebug(
          '[ApiService][CF Bypass] Load started: $loadedUrl',
        );
      },
      onTitleChanged: (controller, title) {
        LoggerService.logDebug(
          '[ApiService][CF Bypass] Page title updated: "$title"',
        );
      },
      onProgressChanged: (controller, progress) {
        if (progress == 100) {
          LoggerService.logDebug(
            '[ApiService][CF Bypass] Page load completed (100%)',
          );
        }
      },
      onConsoleMessage: (controller, consoleMessage) {
        LoggerService.logDebug(
          '[ApiService][CF Bypass] [Console ${consoleMessage.messageLevel?.name ?? "LOG"}] ${consoleMessage.message}',
        );
      },
      onLoadStop: (controller, loadedUrl) async {
        if (completer.isCompleted) return;
        final title = await controller.getTitle() ?? '';
        LoggerService.logDebug(
          '[ApiService][CF Bypass] Load finished at $loadedUrl (Title: "$title")',
        );
        if (title == 'Just a moment...') {
          LoggerService.logInfo(
            '[ApiService][CF Bypass] Cloudflare challenge active ("Just a moment..."). Awaiting resolution...',
          );
          return;
        }
        final body =
            await controller.evaluateJavascript(
                  source: 'document.body.innerText',
                )
                as String? ??
            '';
        LoggerService.logInfo(
          '[ApiService][CF Bypass] Cloudflare challenge resolved successfully (${body.length} bytes)',
        );
        completer.complete(Response(statusCode: 200, body: body));
      },
      onReceivedError: (controller, request, error) {
        LoggerService.logWarning(
          '[ApiService][CF Bypass] Webview error: [${error.type}] ${error.description} on ${request.url}',
        );
        if (!completer.isCompleted) {
          completer.completeError(
            Exception('WebView error: ${error.description}'),
          );
        }
      },
      onReceivedHttpError: (controller, request, errorResponse) {
        LoggerService.logWarning(
          '[ApiService][CF Bypass] HTTP error: ${errorResponse.statusCode} ${errorResponse.reasonPhrase ?? ""} on ${request.url}',
        );
      },
    );

    LoggerService.logDebug('[ApiService][CF Bypass] Running webview instance');
    await webView.run();

    try {
      return await completer.future.timeout(
        const Duration(seconds: 30),
        onTimeout: () {
          LoggerService.logError(
            '[ApiService][CF Bypass] Cloudflare bypass timed out after 30s for $url',
          );
          throw Exception('CF bypass timed out for $url');
        },
      );
    } finally {
      LoggerService.logDebug(
        '[ApiService][CF Bypass] Disposing webview process',
      );
      await webView.dispose();
    }
  }

  Future<Response> submit(
    String url, {
    Map<String, String>? headers,
    Object? body,
    bool cfBypass = false,
  }) async {
    final Map<String, String> finalHeaders = Map.from(headers ?? {});
    if (!finalHeaders.keys.any((k) => k.toLowerCase() == 'user-agent')) {
      finalHeaders['User-Agent'] =
          'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/122.0.0.0 Safari/537.36';
    }

    final dio_pkg.Response<String> resp = await _dio.post<String>(
      url,
      data: body,
      options: dio_pkg.Options(
        headers: finalHeaders,
        responseType: dio_pkg.ResponseType.plain,
      ),
    );
    return Response(statusCode: resp.statusCode ?? 0, body: resp.data ?? '');
  }

  static Future<Response> get(
    String url, {
    Map<String, String>? headers,
    bool proxy = false,
    bool cfBypass = false,
  }) => GetIt.instance<ApiService>().fetch(
    url,
    headers: headers,
    proxy: proxy,
    cfBypass: cfBypass,
  );

  static Future<Response> post(
    String url, {
    Map<String, String>? headers,
    Object? body,
    bool cfBypass = false,
  }) => GetIt.instance<ApiService>().submit(
    url,
    headers: headers,
    body: body,
    cfBypass: cfBypass,
  );
}

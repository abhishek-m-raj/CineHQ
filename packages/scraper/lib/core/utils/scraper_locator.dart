import 'package:dio/dio.dart';
import 'package:get_it/get_it.dart';
import 'package:talker/talker.dart';
import 'api_service.dart';
import 'logging.dart' as logging;

class ScraperLocator {
  static bool _initialized = false;

  static Future<void> setup({Talker? talker, Dio? dio}) async {
    if (_initialized) return;
    _initialized = true;

    if (talker != null) logging.talker = talker;

    final clientDio = dio ?? Dio(BaseOptions(validateStatus: (_) => true));

    if (!GetIt.instance.isRegistered<ApiService>()) {
      GetIt.instance.registerSingleton<ApiService>(ApiService(clientDio));
    }
  }
}

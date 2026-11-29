import 'package:talker/talker.dart';

Talker talker = Talker(
  settings: TalkerSettings(
    enabled: true,
    useHistory: true,
    maxHistoryItems: 500,
    useConsoleLogs: true,
  ),
);

Talker get log => talker;

class LoggerService {
  static dynamic logInfo(String msg) {
    talker.info(msg);
  }

  static dynamic logDebug(String msg) {
    talker.debug(msg);
  }

  static dynamic logWarning(String msg) {
    talker.warning(msg);
  }

  static dynamic logError(String msg, [Object? exception, StackTrace? stack]) {
    talker.error(msg, exception, stack);
  }
}

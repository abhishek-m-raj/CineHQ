import 'package:flutter_test/flutter_test.dart';
import 'package:scraper/core/utils/logging.dart';
import 'package:scraper/scraper.dart';
import 'package:talker_flutter/talker_flutter.dart';

void main() {
  group('WebView & Scraper Logging Tests', () {
    late Talker testTalker;

    setUp(() {
      testTalker = Talker(
        settings: TalkerSettings(
          enabled: true,
          useHistory: true,
          maxHistoryItems: 100,
          useConsoleLogs: false,
        ),
      );
      talker = testTalker;
    });

    test(
      'LoggerService dispatches logs to Talker correctly across all levels',
      () {
        LoggerService.logInfo('Test info log');
        LoggerService.logDebug('Test debug log');
        LoggerService.logWarning('Test warning log');
        LoggerService.logError(
          'Test error log',
          Exception('sample error'),
          StackTrace.empty,
        );

        final logs = testTalker.history;
        expect(logs.any((l) => l.message == 'Test info log'), isTrue);
        expect(logs.any((l) => l.message == 'Test debug log'), isTrue);
        expect(logs.any((l) => l.message == 'Test warning log'), isTrue);
        expect(logs.any((l) => l.message == 'Test error log'), isTrue);
      },
    );

    test(
      'Scraper constructor binds custom talker instance to logging pipeline',
      () {
        final customTalker = Talker(
          settings: TalkerSettings(
            enabled: true,
            useHistory: true,
            maxHistoryItems: 50,
          ),
        );
        Scraper(talker: customTalker);

        expect(talker, equals(customTalker));
        LoggerService.logInfo('Scraper bound talker verification');
        expect(
          customTalker.history.any(
            (l) => l.message == 'Scraper bound talker verification',
          ),
          isTrue,
        );
      },
    );
  });
}

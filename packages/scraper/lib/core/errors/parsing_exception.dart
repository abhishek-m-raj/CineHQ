class ScraperParsingException implements Exception {
  final String message;

  ScraperParsingException([this.message = 'Failed to parse content']);

  @override
  String toString() {
    return 'ScraperParsingException: $message';
  }
}

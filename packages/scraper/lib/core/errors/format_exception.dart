class ScraperFormatException implements Exception {
  final String message;

  ScraperFormatException([this.message = 'Invalid format']);

  @override
  String toString() {
    return 'ScraperFormatException: $message';
  }
}

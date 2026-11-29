class ScraperNotFoundException implements Exception {
  final String message;

  ScraperNotFoundException([this.message = '404 not found']);

  @override
  String toString() {
    return 'ScraperNotFoundException: $message';
  }
}

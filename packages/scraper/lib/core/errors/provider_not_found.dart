class ScraperProviderNotFoundException implements Exception {
  final String message;

  ScraperProviderNotFoundException([this.message = 'Provider not found.']);

  @override
  String toString() {
    return 'ScraperProviderNotFoundException: $message';
  }
}

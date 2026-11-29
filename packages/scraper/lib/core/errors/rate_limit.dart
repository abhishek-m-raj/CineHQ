class ScraperRateLimitException implements Exception {
  final String message;

  ScraperRateLimitException([this.message = 'Rate limit exceeded']);

  @override
  String toString() => "ScraperRateLimitException: $message";
}

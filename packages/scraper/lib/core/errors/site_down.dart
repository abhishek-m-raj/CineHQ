class ScraperSiteDownException implements Exception {
  final String message;

  ScraperSiteDownException([this.message = "The site is currently down. Please try again later."]);

  @override
  String toString() => "ScraperSiteDownException: $message";
}

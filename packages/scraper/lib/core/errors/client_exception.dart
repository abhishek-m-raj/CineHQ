class ScraperClientException implements Exception {
  final String message;

  ScraperClientException([this.message = 'Client not correct']);

  @override
  String toString() {
    return 'ScraperClientException: $message';
  }
}

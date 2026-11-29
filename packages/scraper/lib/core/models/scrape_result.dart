class ScrapeResult {
  final String server;
  final List<ScrapeSource> sources;
  final List<ScrapeSubtitle> subtitles;
  final String? thumbnail;
  final Map<String, String> headers;

  const ScrapeResult({
    required this.server,
    required this.sources,
    required this.subtitles,
    this.thumbnail,
    this.headers = const {},
  });
}

class ScrapeSource {
  final String url;
  final String? quality;

  const ScrapeSource({
    required this.url,
    this.quality,
  });
}

class ScrapeSubtitle {
  final String url;
  final String? label;
  final String? lang;

  const ScrapeSubtitle({
    required this.url,
    this.label,
    this.lang,
  });
}

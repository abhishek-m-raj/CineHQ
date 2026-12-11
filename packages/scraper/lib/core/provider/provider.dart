import 'package:scraper/providers/provider_scraper.dart';
import '../errors/provider_not_found.dart';
import 'provider_info.dart';

enum Provider {
  vidking("vidking"),
  netmirror("netmirror"),
  vidsrcme("vidsrcme"),
  vidlink("vidlink"),
  cinesrc("cinesrc"),
  shuttletv("shuttletv"),
  vidrock("vidrock"),
  vidnest("vidnest");

  final String id;
  const Provider(this.id);

  ProviderInfo get info {
    try {
      return providerSources[this] ?? (throw Exception());
    } catch (e) {
      throw ScraperProviderNotFoundException(
        'Provider not found: $this. Available providers: ${providerSources.keys.join(', ')}',
      );
    }
  }

  @override
  String toString() {
    return info.name;
  }
}

import 'package:scraper/core/common/enums.dart';
import 'package:scraper/core/common/provider_site.dart';
import 'package:scraper/core/provider/provider.dart';
import 'package:scraper/core/provider/provider_info.dart';
import 'constants.dart';

class TwoEmbedProviderInfo extends MonoSrcProviderInfo {
  const TwoEmbedProviderInfo({
    super.name = "2Embed",
    super.provider = Provider.twoembed,
    super.iconUrl = TwoEmbedConstants.icon,
    super.status = ProviderStatus.online,
    super.mapping = ProviderMapping.tmdb,
    super.ranking = 2,
    super.mainUrl = const ProviderSite.main(TwoEmbedConstants.main, latency: 300),
    super.urls = const [],
    super.features = const ["Wide movie/TV database", "Multiple mirror servers"],
    super.siteLatency = 300,
  });
}

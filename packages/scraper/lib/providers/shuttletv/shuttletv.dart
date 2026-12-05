import 'package:scraper/core/common/enums.dart';
import 'package:scraper/core/common/provider_site.dart';
import 'package:scraper/core/provider/provider.dart';
import 'package:scraper/core/provider/provider_info.dart';
import 'constants.dart';

class ShuttleTVProviderInfo extends MonoSrcProviderInfo {
  const ShuttleTVProviderInfo({
    super.name = "ShuttleTV",
    super.provider = Provider.shuttletv,
    super.iconUrl = ShuttleTVConstants.icon,
    super.status = ProviderStatus.online,
    super.mapping = ProviderMapping.tmdb,
    super.ranking = 6,
    super.mainUrl = const ProviderSite.main(ShuttleTVConstants.main, latency: 350),
    super.urls = const [],
    super.features = const ["Wide catalog", "Multiple servers"],
    super.siteLatency = 350,
  });
}

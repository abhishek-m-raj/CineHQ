import 'package:scraper/core/common/enums.dart';
import 'package:scraper/core/common/provider_site.dart';
import 'package:scraper/core/provider/provider.dart';
import 'package:scraper/core/provider/provider_info.dart';
import 'constants.dart';

class VidLinkProviderInfo extends MonoSrcProviderInfo {
  const VidLinkProviderInfo({
    super.name = "VidLink",
    super.provider = Provider.vidlink,
    super.iconUrl = VidLinkConstants.icon,
    super.status = ProviderStatus.online,
    super.mapping = ProviderMapping.tmdb,
    super.ranking = 4,
    super.mainUrl = const ProviderSite.main(VidLinkConstants.main, latency: 200),
    super.urls = const [],
    super.features = const ["High Quality", "Fast playback"],
    super.siteLatency = 200,
  });
}

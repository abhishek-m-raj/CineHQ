import 'package:scraper/core/common/enums.dart';
import 'package:scraper/core/common/provider_site.dart';
import 'package:scraper/core/provider/provider.dart';
import 'package:scraper/core/provider/provider_info.dart';

import 'constants.dart';

class VidRockProviderInfo extends MultiSrcProviderInfo {
  const VidRockProviderInfo({
    super.name = 'VidRock',
    super.provider = Provider.vidrock,
    super.iconUrl = VidRockConstants.icon,
    super.status = ProviderStatus.online,
    super.mapping = ProviderMapping.tmdb,
    super.ranking = 7,
    super.mainUrl = const ProviderSite.main(
      VidRockConstants.main,
      latency: 220,
    ),
    super.urls = const [],
    super.features = const [
      'Multiple HLS servers',
      'Auto subtitles',
      'Multi-language audio',
    ],
    super.siteLatency = 220,
  });
}

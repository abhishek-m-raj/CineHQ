import 'package:scraper/core/common/enums.dart';
import 'package:scraper/core/common/provider_site.dart';
import 'package:scraper/core/provider/provider.dart';
import 'package:scraper/core/provider/provider_info.dart';

import 'constants.dart';

class VidlyProviderInfo extends MultiSrcProviderInfo {
  const VidlyProviderInfo({
    super.name = 'Vidly',
    super.provider = Provider.vidly,
    super.iconUrl = VidlyConstants.icon,
    super.status = ProviderStatus.online,
    super.mapping = ProviderMapping.tmdb,
    super.ranking = 9,
    super.mainUrl = const ProviderSite.main(
      VidlyConstants.main,
      latency: 220,
    ),
    super.urls = const [],
    super.features = const [
      'Multiple HLS servers',
      'Up to 4K quality',
      'Auto subtitles',
    ],
    super.siteLatency = 220,
  });
}

import 'package:scraper/core/common/enums.dart';
import 'package:scraper/core/common/provider_site.dart';
import 'package:scraper/core/provider/provider.dart';
import 'package:scraper/core/provider/provider_info.dart';

import 'constants.dart';

class VidNestProviderInfo extends MultiSrcProviderInfo {
  const VidNestProviderInfo({
    super.name = 'VidNest',
    super.provider = Provider.vidnest,
    super.iconUrl = VidNestConstants.icon,
    super.status = ProviderStatus.online,
    super.mapping = ProviderMapping.tmdb,
    super.ranking = 8,
    super.mainUrl = const ProviderSite.main(
      VidNestConstants.main,
      latency: 250,
    ),
    super.urls = const [],
    super.features = const [
      'Multi-server failover',
      'Direct HLS & MKV streams',
      'Auto subtitles',
    ],
    super.siteLatency = 250,
  });
}

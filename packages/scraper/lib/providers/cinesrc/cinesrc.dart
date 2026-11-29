import 'package:scraper/core/common/enums.dart';
import 'package:scraper/core/common/provider_site.dart';
import 'package:scraper/core/provider/provider.dart';
import 'package:scraper/core/provider/provider_info.dart';
import 'constants.dart';

class CineSrcProviderInfo extends MonoSrcProviderInfo {
  const CineSrcProviderInfo({
    super.name = "CineSrc",
    super.provider = Provider.cinesrc,
    super.iconUrl = CineSrcConstants.icon,
    super.status = ProviderStatus.online,
    super.mapping = ProviderMapping.tmdb,
    super.ranking = 5,
    super.mainUrl = const ProviderSite.main(CineSrcConstants.main, latency: 280),
    super.urls = const [],
    super.features = const ["CineSrc Streams", "Auto subtitles"],
    super.siteLatency = 280,
  });
}

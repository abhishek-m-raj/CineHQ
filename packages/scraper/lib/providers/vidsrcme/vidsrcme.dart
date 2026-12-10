import 'package:scraper/core/common/enums.dart';
import 'package:scraper/core/common/provider_site.dart';
import 'package:scraper/core/provider/provider.dart';
import 'package:scraper/core/provider/provider_info.dart';
import 'constants.dart';

class VidSrcMeProviderInfo extends MonoSrcProviderInfo {
  const VidSrcMeProviderInfo({
    super.name = "VidSrc",
    super.provider = Provider.vidsrcme,
    super.iconUrl = VidSrcMeConstants.icon,
    super.status = ProviderStatus.online,
    super.mapping = ProviderMapping.tmdb,
    super.ranking = 3,
    super.mainUrl = const ProviderSite.main(VidSrcMeConstants.main, latency: 250),
    super.urls = const [
      ProviderSite.mirror("https://vidsrc2.ru", latency: 300),
      ProviderSite.mirror("https://vidsrc.ir", latency: 300),
    ],
    super.features = const ["Fast server", "Subtitles supported"],
    super.siteLatency = 250,
  });
}

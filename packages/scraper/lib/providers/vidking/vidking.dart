import 'package:scraper/core/common/enums.dart';
import 'package:scraper/core/common/provider_site.dart';
import 'package:scraper/core/provider/provider.dart';
import 'package:scraper/core/provider/provider_info.dart';
import 'constants.dart';

class VidkingProviderInfo extends MultiSrcProviderInfo {
  const VidkingProviderInfo({
    super.name = "VidKing",
    super.provider = Provider.vidking,
    super.iconUrl = VidkingConstants.icon,
    super.status = ProviderStatus.online,
    super.mapping = ProviderMapping.tmdb,
    super.ranking = 1,
    super.mainUrl = const ProviderSite.main(VidkingConstants.main, latency: 150),
    super.urls = const [],
    super.features = const ["Fast HLS Streams", "Multi-mirror failover", "Auto Subtitles", "4K/1080p"],
    super.siteLatency = 150,
  });
}

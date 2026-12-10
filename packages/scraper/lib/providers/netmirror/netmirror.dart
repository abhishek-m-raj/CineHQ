import 'package:scraper/core/common/enums.dart';
import 'package:scraper/core/common/provider_site.dart';
import 'package:scraper/core/provider/provider.dart';
import 'package:scraper/core/provider/provider_info.dart';
import 'constants.dart';

class NetMirrorProviderInfo extends MultiSrcProviderInfo {
  const NetMirrorProviderInfo({
    super.name = 'NetMirror',
    super.provider = Provider.netmirror,
    super.iconUrl = NetMirrorConstants.icon,
    super.status = ProviderStatus.online,
    super.mapping = ProviderMapping.search,
    super.ranking = 2,
    super.mainUrl = const ProviderSite.main(
      NetMirrorConstants.main,
      latency: 200,
    ),
    super.urls = const [],
    super.features = const [
      'Netflix / Prime / Hotstar catalogs',
      'Fast direct HLS streams',
      'Multi-audio & embedded subtitles',
    ],
    super.siteLatency = 200,
  });
}

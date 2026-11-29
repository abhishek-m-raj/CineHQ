import 'package:equatable/equatable.dart';
import 'package:scraper/core/provider/provider.dart';
import '../common/enums.dart';
import '../common/provider_site.dart';

class ProviderInfo extends Equatable {
  final String name;
  final Provider provider;
  final String iconUrl;
  final String description;
  final List<String> features;
  final ProviderStatus status;
  final ProviderMapping? mapping;
  final int ranking;
  final ProviderSite mainUrl;
  final List<ProviderSite> urls;
  final bool needServersFetch;
  final double siteLatency;

  const ProviderInfo({
    required this.name,
    required this.provider,
    required this.iconUrl,
    this.description = "",
    this.features = const [],
    required this.status,
    this.mapping,
    required this.ranking,
    required this.mainUrl,
    this.urls = const [],
    this.needServersFetch = false,
    required this.siteLatency,
  });

  @override
  List<Object?> get props => [
        name,
        iconUrl,
        description,
        features,
        status,
        mapping,
        ranking,
        mainUrl,
        urls,
        needServersFetch,
        siteLatency,
      ];

  double get reliability {
    const double latencyWeight = 0.4;
    const double rankingWeight = 0.6;

    final double normalizedLatency = (siteLatency / 500).clamp(0.0, 1.0);
    final double latencyScore = 1.0 - normalizedLatency;

    return ((ranking / 100) * rankingWeight) + (latencyScore * latencyWeight);
  }
}

class MonoSrcProviderInfo extends ProviderInfo {
  const MonoSrcProviderInfo({
    required super.name,
    required super.provider,
    required super.iconUrl,
    super.description = "",
    super.features = const [],
    required super.status,
    required super.mapping,
    required super.ranking,
    required super.mainUrl,
    super.urls,
    super.needServersFetch,
    required super.siteLatency,
  });
}

class MultiSrcProviderInfo extends ProviderInfo {
  const MultiSrcProviderInfo({
    required super.name,
    required super.iconUrl,
    required super.provider,
    super.description = "",
    super.features = const [],
    required super.status,
    required super.mapping,
    required super.ranking,
    required super.mainUrl,
    super.urls,
    super.needServersFetch,
    required super.siteLatency,
  });
}

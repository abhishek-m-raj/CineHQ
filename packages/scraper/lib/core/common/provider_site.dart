import 'package:equatable/equatable.dart';
import 'enums.dart';

class ProviderSite extends Equatable {
  final String url;
  final ProviderSiteType type;
  final double? latency;

  const ProviderSite.main(this.url, {this.type = ProviderSiteType.main, this.latency});

  const ProviderSite.mirror(this.url, {this.type = ProviderSiteType.mirror, this.latency});

  @override
  List<Object?> get props => [url, type, latency];
}

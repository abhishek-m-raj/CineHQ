class NetMirrorCatalog {
  final String ott;
  final String label;

  const NetMirrorCatalog({
    required this.ott,
    required this.label,
  });
}

class NetMirrorConstants {
  static const String main = 'https://net52.cc';
  static const String icon = 'https://imgcdn.kim/poster/v/placeholder.jpg';

  static const String otpCode = '111111';
  static const String xRequestedWith = 'NetmirrorNewTV v1.0';

  /// Fingerprinted User-Agent required by NetMirror's NewTV API and HLS endpoints.
  static const String newTvUserAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:136.0) Gecko/20100101 Firefox/136.0 /OS.GatuNewTV v1.0';

  static const List<String> newTvDomains = [
    'https://mobiledetects.com',
    'https://mobidetect.art',
    'https://mobidetect.cc',
    'https://mobidetect.live',
    'https://mobidetect.site',
  ];

  static const List<NetMirrorCatalog> catalogs = [
    NetMirrorCatalog(ott: 'nf', label: 'Netflix'),
    NetMirrorCatalog(ott: 'pv', label: 'Prime Video'),
    NetMirrorCatalog(ott: 'hs', label: 'Hotstar'),
  ];
}

class VidNestServer {
  final String name;
  final String slug;

  const VidNestServer({required this.name, required this.slug});
}

class VidNestConstants {
  static const String main = 'https://vidnest.fun';
  static const String apiBase = 'https://promox.vidnest.fun';
  static const String icon = 'https://vidnest.fun/favicon.ico';

  static const String v2Secret =
      'K3p8vQ2mX9rL5wZ0fN7bG1sH4tJ6dC9_y8S3wM1nQ5pL2';

  static const String userAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/137.0.0.0 Safari/537.36';

  static const List<VidNestServer> servers = [
    VidNestServer(name: 'Catflix', slug: 'yflix'),
    VidNestServer(name: 'Beta', slug: 'flixhq'),
    VidNestServer(name: 'Filxer', slug: 'rogflix'),
    VidNestServer(name: 'Gama', slug: 'vidzee'),
    VidNestServer(name: 'Lamda', slug: 'ophim'),
    VidNestServer(name: 'Delta', slug: 'allmovies'),
  ];
}

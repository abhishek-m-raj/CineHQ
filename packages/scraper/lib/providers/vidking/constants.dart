class VidkingConstants {
  static const String main = "https://www.vidking.net";
  static const String apiUrl = "https://api.speedracelight.com";
  static const String icon = "https://www.vidking.net/favicon.ico";

  static const List<Map<String, String>> servers = [
    {'name': 'Hydrogen', 'endpoint': 'cdn/sources-with-title'},
    {'name': 'Titanium', 'endpoint': 'tejo/sources-with-title'},
    {'name': 'Oxygen', 'endpoint': 'neon2/sources-with-title'},
    {'name': 'Lithium', 'endpoint': 'downloader2/sources-with-title'},
    {'name': 'Helium', 'endpoint': '1movies/sources-with-title'},
  ];

  static Map<String, String> get headers => {
        'User-Agent':
            'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/122.0.0.0 Safari/537.36',
        'Accept': 'application/json, text/plain, */*',
        'Accept-Language': 'en-US,en;q=0.9',
        'Origin': main,
        'Referer': '$main/',
        'Sec-Fetch-Dest': 'empty',
        'Sec-Fetch-Mode': 'cors',
        'Sec-Fetch-Site': 'cross-site',
        'Connection': 'keep-alive',
      };
}

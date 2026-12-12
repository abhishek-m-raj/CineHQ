import '../../../movies/domain/entities/genre.dart';
import 'browse_filter.dart';

class BrowseOption<T> {
  final T value;
  final String label;
  final String? shortBadge;
  final String? nativeLabel;

  const BrowseOption({
    required this.value,
    required this.label,
    this.shortBadge,
    this.nativeLabel,
  });
}

class BrowseProviderOption {
  final int id;
  final String apiParam;
  final String name;
  final String shortCode;
  final int brandColorValue;

  const BrowseProviderOption({
    required this.id,
    required this.apiParam,
    required this.name,
    required this.shortCode,
    required this.brandColorValue,
  });
}

class BrowseYearRangeOption {
  final String id;
  final String label;
  final String? startDate;
  final String? endDate;

  const BrowseYearRangeOption({
    required this.id,
    required this.label,
    this.startDate,
    this.endDate,
  });
}

class BrowseCatalog {
  static const List<Genre> defaultMovieGenres = [
    Genre(id: 28, name: 'Action'),
    Genre(id: 12, name: 'Adventure'),
    Genre(id: 16, name: 'Animation'),
    Genre(id: 35, name: 'Comedy'),
    Genre(id: 80, name: 'Crime'),
    Genre(id: 99, name: 'Documentary'),
    Genre(id: 18, name: 'Drama'),
    Genre(id: 10751, name: 'Family'),
    Genre(id: 14, name: 'Fantasy'),
    Genre(id: 36, name: 'History'),
    Genre(id: 27, name: 'Horror'),
    Genre(id: 10402, name: 'Music'),
    Genre(id: 9648, name: 'Mystery'),
    Genre(id: 10749, name: 'Romance'),
    Genre(id: 878, name: 'Sci-Fi'),
    Genre(id: 53, name: 'Thriller'),
    Genre(id: 10752, name: 'War'),
    Genre(id: 37, name: 'Western'),
  ];

  static const List<Genre> defaultTvGenres = [
    Genre(id: 10759, name: 'Action & Adventure'),
    Genre(id: 16, name: 'Animation'),
    Genre(id: 35, name: 'Comedy'),
    Genre(id: 80, name: 'Crime'),
    Genre(id: 99, name: 'Documentary'),
    Genre(id: 18, name: 'Drama'),
    Genre(id: 10751, name: 'Family'),
    Genre(id: 10762, name: 'Kids'),
    Genre(id: 9648, name: 'Mystery'),
    Genre(id: 10763, name: 'News'),
    Genre(id: 10764, name: 'Reality'),
    Genre(id: 10765, name: 'Sci-Fi & Fantasy'),
    Genre(id: 10766, name: 'Soap'),
    Genre(id: 10767, name: 'Talk'),
    Genre(id: 10768, name: 'War & Politics'),
    Genre(id: 37, name: 'Western'),
  ];

  static List<Genre> defaultGenresFor(BrowseMediaType mediaType) =>
      mediaType == BrowseMediaType.movies ? defaultMovieGenres : defaultTvGenres;

  static const List<BrowseOption<String>> languages = [
    BrowseOption(value: 'en', label: 'English', shortBadge: 'EN', nativeLabel: 'English'),
    BrowseOption(value: 'hi', label: 'Hindi', shortBadge: 'HI', nativeLabel: 'हिन्दी'),
    BrowseOption(value: 'ko', label: 'Korean', shortBadge: 'KO', nativeLabel: '한국어'),
    BrowseOption(value: 'ja', label: 'Japanese', shortBadge: 'JA', nativeLabel: '日本語'),
    BrowseOption(value: 'es', label: 'Spanish', shortBadge: 'ES', nativeLabel: 'Español'),
    BrowseOption(value: 'fr', label: 'French', shortBadge: 'FR', nativeLabel: 'Français'),
    BrowseOption(value: 'ta', label: 'Tamil', shortBadge: 'TA', nativeLabel: 'தமிழ்'),
    BrowseOption(value: 'te', label: 'Telugu', shortBadge: 'TE', nativeLabel: 'తెలుగు'),
    BrowseOption(value: 'ml', label: 'Malayalam', shortBadge: 'ML', nativeLabel: 'മലയാളം'),
    BrowseOption(value: 'zh', label: 'Mandarin', shortBadge: 'ZH', nativeLabel: '中文'),
    BrowseOption(value: 'de', label: 'German', shortBadge: 'DE', nativeLabel: 'Deutsch'),
    BrowseOption(value: 'it', label: 'Italian', shortBadge: 'IT', nativeLabel: 'Italiano'),
    BrowseOption(value: 'pt', label: 'Portuguese', shortBadge: 'PT', nativeLabel: 'Português'),
    BrowseOption(value: 'tr', label: 'Turkish', shortBadge: 'TR', nativeLabel: 'Türkçe'),
    BrowseOption(value: 'th', label: 'Thai', shortBadge: 'TH', nativeLabel: 'ไทย'),
    BrowseOption(value: 'ar', label: 'Arabic', shortBadge: 'AR', nativeLabel: 'العربية'),
    BrowseOption(value: 'id', label: 'Indonesian', shortBadge: 'ID', nativeLabel: 'Bahasa'),
    BrowseOption(value: 'pl', label: 'Polish', shortBadge: 'PL', nativeLabel: 'Polski'),
  ];

  static const List<BrowseOption<String>> countries = [
    BrowseOption(value: 'US', label: 'United States', shortBadge: 'US'),
    BrowseOption(value: 'IN', label: 'India', shortBadge: 'IN'),
    BrowseOption(value: 'GB', label: 'United Kingdom', shortBadge: 'GB'),
    BrowseOption(value: 'KR', label: 'South Korea', shortBadge: 'KR'),
    BrowseOption(value: 'JP', label: 'Japan', shortBadge: 'JP'),
    BrowseOption(value: 'FR', label: 'France', shortBadge: 'FR'),
    BrowseOption(value: 'ES', label: 'Spain', shortBadge: 'ES'),
    BrowseOption(value: 'DE', label: 'Germany', shortBadge: 'DE'),
    BrowseOption(value: 'CA', label: 'Canada', shortBadge: 'CA'),
    BrowseOption(value: 'AU', label: 'Australia', shortBadge: 'AU'),
    BrowseOption(value: 'IT', label: 'Italy', shortBadge: 'IT'),
    BrowseOption(value: 'CN', label: 'China', shortBadge: 'CN'),
    BrowseOption(value: 'BR', label: 'Brazil', shortBadge: 'BR'),
    BrowseOption(value: 'MX', label: 'Mexico', shortBadge: 'MX'),
    BrowseOption(value: 'TR', label: 'Turkey', shortBadge: 'TR'),
    BrowseOption(value: 'TH', label: 'Thailand', shortBadge: 'TH'),
    BrowseOption(value: 'SE', label: 'Sweden', shortBadge: 'SE'),
    BrowseOption(value: 'DK', label: 'Denmark', shortBadge: 'DK'),
  ];

  static const List<BrowseProviderOption> watchProviders = [
    BrowseProviderOption(id: 8, apiParam: '8', name: 'Netflix', shortCode: 'NF', brandColorValue: 0xFFE50914),
    BrowseProviderOption(id: 9, apiParam: '9|119', name: 'Prime Video', shortCode: 'PV', brandColorValue: 0xFF00A8E1),
    BrowseProviderOption(id: 337, apiParam: '337|122', name: 'Disney+ / Hotstar', shortCode: 'D+', brandColorValue: 0xFF1D4ED8),
    BrowseProviderOption(id: 350, apiParam: '350', name: 'Apple TV+', shortCode: 'TV+', brandColorValue: 0xFFE4E4E7),
    BrowseProviderOption(id: 1899, apiParam: '1899|384', name: 'Max', shortCode: 'MAX', brandColorValue: 0xFF2563EB),
    BrowseProviderOption(id: 15, apiParam: '15', name: 'Hulu', shortCode: 'HL', brandColorValue: 0xFF1CE783),
    BrowseProviderOption(id: 531, apiParam: '531', name: 'Paramount+', shortCode: 'P+', brandColorValue: 0xFF0064FF),
    BrowseProviderOption(id: 283, apiParam: '283', name: 'Crunchyroll', shortCode: 'CR', brandColorValue: 0xFFF47521),
    BrowseProviderOption(id: 386, apiParam: '386', name: 'Peacock', shortCode: 'PK', brandColorValue: 0xFFEAB308),
    BrowseProviderOption(id: 11, apiParam: '11', name: 'MUBI', shortCode: 'MB', brandColorValue: 0xFF3B82F6),
  ];

  static const List<BrowseYearRangeOption> yearRanges = [
    BrowseYearRangeOption(id: '2026', label: '2026', startDate: '2026-01-01', endDate: '2026-12-31'),
    BrowseYearRangeOption(id: '2025', label: '2025', startDate: '2025-01-01', endDate: '2025-12-31'),
    BrowseYearRangeOption(id: '2024', label: '2024', startDate: '2024-01-01', endDate: '2024-12-31'),
    BrowseYearRangeOption(id: '2023', label: '2023', startDate: '2023-01-01', endDate: '2023-12-31'),
    BrowseYearRangeOption(id: '2020s', label: '2020s', startDate: '2020-01-01', endDate: '2029-12-31'),
    BrowseYearRangeOption(id: '2010s', label: '2010s', startDate: '2010-01-01', endDate: '2019-12-31'),
    BrowseYearRangeOption(id: '2000s', label: '2000s', startDate: '2000-01-01', endDate: '2009-12-31'),
    BrowseYearRangeOption(id: '1990s', label: '1990s', startDate: '1990-01-01', endDate: '1999-12-31'),
    BrowseYearRangeOption(id: 'classic', label: 'Classics (<1990)', endDate: '1989-12-31'),
  ];

  static const List<BrowseOption<double>> ratingOptions = [
    BrowseOption(value: 8.5, label: '8.5+ Masterpieces', shortBadge: '8.5+'),
    BrowseOption(value: 8.0, label: '8.0+ Acclaimed', shortBadge: '8.0+'),
    BrowseOption(value: 7.5, label: '7.5+ Great', shortBadge: '7.5+'),
    BrowseOption(value: 7.0, label: '7.0+ Good', shortBadge: '7.0+'),
    BrowseOption(value: 6.0, label: '6.0+ Watchable', shortBadge: '6.0+'),
  ];

  static String? languageLabel(String? code) {
    if (code == null || code.isEmpty) return null;
    if (code.contains('|')) {
      return code
          .split('|')
          .map((c) => languageLabel(c) ?? c.toUpperCase())
          .join(', ');
    }
    for (final lang in languages) {
      if (lang.value == code) return lang.label;
    }
    return code.toUpperCase();
  }

  static String? countryLabel(String? code) {
    if (code == null || code.isEmpty) return null;
    if (code.contains('|')) {
      return code
          .split('|')
          .map((c) => countryLabel(c) ?? c.toUpperCase())
          .join(', ');
    }
    for (final country in countries) {
      if (country.value == code) return country.label;
    }
    return code.toUpperCase();
  }

  static BrowseProviderOption? providerById(int? id) {
    if (id == null) return null;
    for (final provider in watchProviders) {
      if (provider.id == id) return provider;
    }
    return null;
  }

  static BrowseYearRangeOption? yearRangeById(String? id) {
    if (id == null) return null;
    for (final range in yearRanges) {
      if (range.id == id) return range;
    }
    return null;
  }
}

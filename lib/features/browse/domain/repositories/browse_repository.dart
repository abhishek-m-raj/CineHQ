import '../../../movies/domain/entities/genre.dart';
import '../entities/browse_filter.dart';
import '../entities/browse_page_result.dart';

abstract class BrowseRepository {
  Future<BrowsePageResult> discover(BrowseFilter filter, {int page = 1});
  Future<List<Genre>> getGenres(BrowseMediaType mediaType);
}

import 'package:dio/dio.dart';

import '../../../../core/errors/failure.dart';
import '../../../movies/domain/entities/genre.dart';
import '../../domain/entities/browse_filter.dart';
import '../../domain/entities/browse_page_result.dart';
import '../../domain/repositories/browse_repository.dart';
import '../datasources/browse_remote_data_source.dart';

class BrowseRepositoryImpl implements BrowseRepository {
  final BrowseRemoteDataSource _remoteDataSource;

  BrowseRepositoryImpl(this._remoteDataSource);

  @override
  Future<BrowsePageResult> discover(BrowseFilter filter, {int page = 1}) async {
    try {
      return await _remoteDataSource.discover(filter, page: page);
    } on DioException catch (e) {
      throw ServerFailure(_handleDioError(e));
    } catch (e) {
      throw ServerFailure(e.toString());
    }
  }

  @override
  Future<List<Genre>> getGenres(BrowseMediaType mediaType) async {
    try {
      return await _remoteDataSource.getGenres(mediaType);
    } on DioException catch (e) {
      throw ServerFailure(_handleDioError(e));
    } catch (e) {
      throw ServerFailure(e.toString());
    }
  }

  String _handleDioError(DioException error) {
    if (error.response?.statusCode == 401) {
      return 'Invalid API Key. Please verify your TMDB credentials in settings.';
    }
    if (error.response?.statusCode == 404) {
      return 'Request URL or resource not found.';
    }
    if (error.type == DioExceptionType.connectionTimeout ||
        error.type == DioExceptionType.receiveTimeout) {
      return 'Connection timed out. Please check your internet connectivity.';
    }

    final errorMsg = error.toString().toLowerCase();
    if (errorMsg.contains('connection reset') ||
        errorMsg.contains('connection closed') ||
        errorMsg.contains('broken pipe')) {
      return 'Connection reset by peer. This may be due to local ISP blocks, firewall rules, or DNS censorship on TMDB. Please try connecting via a VPN or switching networks.';
    }
    return error.message ?? 'An unexpected network error occurred.';
  }
}

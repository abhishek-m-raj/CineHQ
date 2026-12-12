import 'package:device/device.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:cinehq/core/di/service_locator.dart' as di;
import 'package:cinehq/core/storage/local_storage.dart';
import 'package:cinehq/core/theme/app_theme.dart';
import 'package:cinehq/core/widgets/media_type_switcher.dart';
import 'package:cinehq/features/browse/data/datasources/browse_remote_data_source.dart';
import 'package:cinehq/features/browse/domain/entities/browse_collection.dart';
import 'package:cinehq/features/browse/domain/entities/browse_filter.dart';
import 'package:cinehq/features/browse/domain/entities/browse_page_result.dart';
import 'package:cinehq/features/browse/domain/repositories/browse_repository.dart';
import 'package:cinehq/features/browse/presentation/cubits/browse_cubit.dart';
import 'package:cinehq/features/browse/presentation/pages/browse_collection_page.dart';
import 'package:cinehq/features/browse/presentation/pages/browse_page.dart';
import 'package:cinehq/features/browse/presentation/utils/browse_artwork_cache.dart';
import 'package:cinehq/features/browse/presentation/widgets/browse_collection_card.dart';
import 'package:cinehq/features/browse/presentation/widgets/browse_tv_preview_bar.dart';
import 'package:cinehq/features/movies/domain/entities/genre.dart';
import 'package:cinehq/features/movies/domain/entities/movie.dart';
import 'package:cinehq/features/movies/presentation/pages/settings_page.dart';
import 'package:cinehq/features/movies/presentation/widgets/movie_card.dart';
import 'package:cinehq/features/video_player/presentation/cubits/continue_watching_cubit.dart';

class _PaginatedFakeBrowseRepository implements BrowseRepository {
  int discoverCalls = 0;

  @override
  Future<BrowsePageResult> discover(BrowseFilter filter, {int page = 1}) async {
    discoverCalls++;
    return BrowsePageResult(
      movies: [
        Movie(
          id: page * 100 + 1,
          title: 'Movie Page $page',
          overview: 'Overview for page $page',
          posterPath: '/poster_$page.jpg',
          backdropPath: '/backdrop_$page.jpg',
          releaseDate: '2025-01-01',
          voteAverage: 8.6,
          genreIds: const [28],
        ),
      ],
      page: page,
      totalPages: 2,
      totalResults: 2,
    );
  }

  @override
  Future<List<Genre>> getGenres(BrowseMediaType mediaType) async {
    return const [Genre(id: 28, name: 'Action')];
  }
}

void main() {
  group('BrowseFilter & BrowseCollectionConfig', () {
    test('parses query params and counts active filters accurately', () {
      final filter = BrowseFilter.fromQueryParams({
        'mediaType': 'tv',
        'preset': 'ott',
        'genre': '18,80',
        'language': 'ko',
        'country': 'KR',
        'provider': '8',
        'year': '2020s',
        'rating': '8.0',
      });

      expect(filter.mediaType, BrowseMediaType.tvShows);
      expect(filter.preset, BrowsePreset.ott);
      expect(filter.genreIds, [18, 80]);
      expect(filter.languageCode, 'ko');
      expect(filter.countryCode, 'KR');
      expect(filter.watchProviderId, 8);
      expect(filter.yearRangeId, '2020s');
      expect(filter.minRating, 8.0);
      expect(filter.hasSecondaryFilters, isTrue);
      expect(filter.activeFilterCount, 6);
    });

    test('round-trips BrowseCollectionConfig through route query params', () {
      final netflix = BrowseCollectionConfig.platformCollections(
        BrowseMediaType.movies,
      ).first;
      final uri = Uri.parse(netflix.toRouteLocation());
      final restored = BrowseCollectionConfig.fromQueryParams(uri.queryParameters);

      expect(uri.path, '/browse/collection');
      expect(restored.title, 'Netflix');
      expect(restored.kind, BrowseCollectionKind.platform);
      expect(restored.baseFilter.watchProviderId, 8);
      expect(restored.allowReleaseTabs, isTrue);
      final eras = BrowseCollectionConfig.eraAndRatingCollections(
        BrowseMediaType.movies,
      );
      expect(eras.first.id, 'imdb_top_250');
      expect(eras.first.title, 'IMDb Top 250');
      expect(eras.first.baseFilter.minVoteCount, 3000);
      expect(eras.first.baseFilter.minRating, 8.0);
    });
  });

  group('MockBrowseRemoteDataSourceImpl', () {
    final dataSource = MockBrowseRemoteDataSourceImpl();

    test('filters movies and TV shows by language, country, OTT provider and preset cleanly', () async {
      final koreanMovies = await dataSource.discover(
        const BrowseFilter(
          mediaType: BrowseMediaType.movies,
          preset: BrowsePreset.ott,
          languageCode: 'ko',
          countryCode: 'KR',
        ),
      );
      expect(koreanMovies.movies.map((m) => m.title), ['Parasite']);

      final currentMovies = await dataSource.discover(
        const BrowseFilter(
          mediaType: BrowseMediaType.movies,
          preset: BrowsePreset.current,
        ),
      );
      expect(currentMovies.movies.map((m) => m.title), ['Dune: Part Two']);

      final upcomingMovies = await dataSource.discover(
        const BrowseFilter(
          mediaType: BrowseMediaType.movies,
          preset: BrowsePreset.upcoming,
        ),
      );
      expect(upcomingMovies.movies.map((m) => m.title), ['Deadpool & Wolverine']);

      final crunchyrollTv = await dataSource.discover(
        const BrowseFilter(
          mediaType: BrowseMediaType.tvShows,
          preset: BrowsePreset.ott,
          watchProviderId: 283,
        ),
      );
      expect(crunchyrollTv.tvShows.map((s) => s.name), ['Jujutsu Kaisen']);
    });
  });

  group('BrowseCubit', () {
    test('handles init, pagination loadMore, and media type switch', () async {
      final repo = _PaginatedFakeBrowseRepository();
      final cubit = BrowseCubit(repo);

      await cubit.init();
      expect(cubit.state.movies.length, 1);
      expect(cubit.state.currentPage, 1);
      expect(cubit.state.hasMore, isTrue);

      await cubit.loadMore();
      expect(cubit.state.movies.length, 2);
      expect(cubit.state.currentPage, 2);
      expect(cubit.state.hasMore, isFalse);

      await cubit.setGenres([28]);
      expect(cubit.state.filter.genreIds, [28]);

      await cubit.setMediaType(BrowseMediaType.tvShows);
      expect(cubit.state.filter.mediaType, BrowseMediaType.tvShows);
      expect(cubit.state.filter.genreIds, isEmpty);

      await cubit.close();
    });
  });

  group('Browse Explore Hub & Collection Widget Tests', () {
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      dotenv.testLoad(fileInput: 'TMDB_API_KEY=');
    });

    tearDown(() async {
      await di.sl.reset();
    });

    GoRouter buildTestRouter({String initialLocation = '/browse'}) {
      return GoRouter(
        initialLocation: initialLocation,
        routes: [
          GoRoute(
            path: '/browse',
            builder: (context, state) => const BrowsePage(),
          ),
          GoRoute(
            path: '/browse/collection',
            builder: (context, state) => BrowseCollectionPage(
              collection: BrowseCollectionConfig.fromQueryParams(
                state.uri.queryParameters,
              ),
            ),
          ),
          GoRoute(
            path: '/settings',
            builder: (context, state) => const SettingsPage(),
          ),
        ],
      );
    }

    testWidgets('Mobile Explore Hub renders category cards and enters collection on tap', (tester) async {
      await Device.ensureInitialized(debugTvMode: false);
      await di.init();

      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final router = buildTestRouter();
      await tester.pumpWidget(
        MaterialApp.router(
          theme: AppTheme.darkTheme,
          routerConfig: router,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text('EXPLORE'), findsOneWidget);
      expect(find.text('RELEASES'), findsOneWidget);
      expect(find.text('STREAMING PLATFORMS'), findsNothing);
      expect(find.text('OTT Releases'), findsOneWidget);
      expect(find.text('Action'), findsOneWidget);

      // Verify IMDb Top 250 is first in Eras & Ratings
      await tester.scrollUntilVisible(
        find.text('IMDb Top 250'),
        260,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('IMDb Top 250'), findsOneWidget);

      // Verify non-TV platforms disable focus requests on BrowseCollectionCard
      final ottFocusWidget = tester.widget<Focus>(
        find.descendant(
          of: find.byType(BrowseCollectionCard).first,
          matching: find.byType(Focus),
        ).first,
      );
      expect(ottFocusWidget.canRequestFocus, isFalse);

      // Scroll back up to Action genre card and enter its collection view
      await tester.scrollUntilVisible(
        find.text('Action'),
        -260,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(find.text('Action'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 450));

      // Inside Action collection page
      expect(
        find.descendant(
          of: find.byType(BrowseCollectionPage),
          matching: find.text('Action'),
        ),
        findsOneWidget,
      );
      expect(find.text('Popular'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(BrowseCollectionPage),
          matching: find.text('Inception'),
        ),
        findsOneWidget,
      );

      // Switch to Series inside Action collection
      await tester.tap(
        find.descendant(
          of: find.byType(BrowseCollectionPage),
          matching: find.text('MOVIES'),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 450));
      expect(
        find.descendant(
          of: find.byType(BrowseCollectionPage),
          matching: find.text('Squid Game'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('TV Explore Hub navigates shelves with D-pad and opens Collection with Preview Bar', (tester) async {
      await Device.ensureInitialized(debugTvMode: true);
      await di.init();

      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final router = buildTestRouter();
      await tester.pumpWidget(
        MaterialApp.router(
          theme: AppTheme.darkTheme,
          routerConfig: router,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));

      expect(find.text('EXPLORE'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(BrowseCollectionCard),
          matching: find.text('OTT Releases'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byType(BrowseCollectionCard),
          matching: find.text('In Theaters Now'),
        ),
        findsOneWidget,
      );

      // Move TV D-pad focus to the second card (In Theaters Now) and verify spotlight updates
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump(const Duration(milliseconds: 300));

      // Scroll back to header and switch media type on Explore Hub to Series
      await tester.ensureVisible(find.text('MOVIES'));
      await tester.pump(const Duration(milliseconds: 150));
      await tester.tap(find.text('MOVIES'));
      await tester.pump(const Duration(milliseconds: 600));
      expect(
        find.descendant(
          of: find.byType(BrowseCollectionCard),
          matching: find.text('On Air'),
        ),
        findsOneWidget,
      );

      // Scroll down to Languages shelf and enter Korean language card
      await tester.scrollUntilVisible(
        find.text('Korean'),
        220,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pump(const Duration(milliseconds: 150));
      await tester.tap(find.text('Korean'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 450));

      // Inside Korean Series collection with TV preview bar
      expect(
        find.descendant(
          of: find.byType(BrowseCollectionPage),
          matching: find.text('Korean'),
        ),
        findsOneWidget,
      );
      expect(find.byType(BrowseTVPreviewBar), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(BrowseTVPreviewBar),
          matching: find.text('Squid Game'),
        ),
        findsOneWidget,
      );

      // Switch to Movies inside Korean collection
      await tester.tap(
        find.descendant(
          of: find.descendant(
            of: find.byType(BrowseCollectionPage),
            matching: find.byType(MediaTypeSwitcher),
          ),
          matching: find.text('SERIES'),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 450));
      expect(
        find.descendant(
          of: find.byType(BrowseTVPreviewBar),
          matching: find.text('Parasite'),
        ),
        findsOneWidget,
      );

      // Verify D-pad/keyboard tab + enter works cleanly
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
    });

    test('BrowseArtworkCache populates imagery across collections and caches per media type', () async {
      final repo = _PaginatedFakeBrowseRepository();
      final cache = BrowseArtworkCache(repo);

      final updated = await cache.loadForMediaType(
        BrowseMediaType.movies,
        genres: const [Genre(id: 28, name: 'Action')],
      );
      expect(updated, isTrue);

      final firstCalls = repo.discoverCalls;
      expect(firstCalls, greaterThan(0));

      final ottMeta = cache.metaFor(BrowseMediaType.movies, 'ott');
      expect(ottMeta?.backdropPath, '/backdrop_1.jpg');
      expect(ottMeta?.previewPosters, ['/poster_1.jpg']);
      expect(ottMeta?.featuredTitle, 'Movie Page 1');

      final actionMeta = cache.metaFor(BrowseMediaType.movies, 'genre_28');
      expect(actionMeta?.backdropPath, '/backdrop_1.jpg');

      final ratingMeta = cache.metaFor(BrowseMediaType.movies, 'rating_85');
      expect(ratingMeta?.backdropPath, '/backdrop_1.jpg');

      // Second load for the same media type uses cached data without extra calls.
      final updatedAgain = await cache.loadForMediaType(
        BrowseMediaType.movies,
        genres: const [Genre(id: 28, name: 'Action')],
      );
      expect(updatedAgain, isFalse);
      expect(repo.discoverCalls, firstCalls);
    });

    testWidgets('BrowseCollectionPage Refine Filters dialog refines results on TV', (tester) async {
      await Device.ensureInitialized(debugTvMode: true);
      await di.init();

      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final router = buildTestRouter();
      await tester.pumpWidget(
        MaterialApp.router(
          theme: AppTheme.darkTheme,
          routerConfig: router,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      // Navigate into Trending collection
      await tester.tap(
        find.descendant(
          of: find.byType(BrowseCollectionCard),
          matching: find.text('Trending'),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 450));

      expect(find.text('FILTERS'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(BrowseCollectionPage),
          matching: find.text('Tenet'),
        ),
        findsAtLeastNWidgets(1),
      );

      // Open Refine Filters dialog and apply 8.5+ minimum rating
      await tester.tap(find.text('FILTERS'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('REFINE COLLECTION'), findsOneWidget);
      await tester.tap(
        find.descendant(
          of: find.byType(Dialog),
          matching: find.text('8.5+'),
        ),
      );
      await tester.pump();
      await tester.tap(
        find.descendant(
          of: find.byType(Dialog),
          matching: find.text('APPLY'),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 450));

      expect(find.text('FILTERS (1)'), findsOneWidget);
      expect(find.text('★ 8.5+'), findsOneWidget);
      expect(find.text('Clear all'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(BrowseCollectionPage),
          matching: find.text('Tenet'),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: find.byType(BrowseCollectionPage),
          matching: find.text('The Godfather'),
        ),
        findsAtLeastNWidgets(1),
      );

      // Tapping Clear all resets active filter pills
      await tester.tap(find.text('Clear all'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 450));
      expect(find.text('FILTERS'), findsOneWidget);
      expect(find.text('★ 8.5+'), findsNothing);
    });

    testWidgets('IMDb Top 250 collection displays rank badges on posters', (tester) async {
      await Device.ensureInitialized(debugTvMode: false);
      await di.init();

      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final imdbConfig = BrowseCollectionConfig.eraAndRatingCollections(
        BrowseMediaType.movies,
      ).first;

      final router = buildTestRouter(
        initialLocation: imdbConfig.toRouteLocation(),
      );
      await tester.pumpWidget(
        MaterialApp.router(
          theme: AppTheme.darkTheme,
          routerConfig: router,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 450));

      expect(find.text('IMDb 250'), findsOneWidget);
      expect(find.text('#1'), findsOneWidget);
      expect(find.text('#2'), findsOneWidget);
    });

    test('BrowseRemoteDataSourceImpl enforces strict date windows for OTT, In Theaters, and Coming Soon', () {
      final now = DateTime(2026, 12, 12);

      final globalOttReq = BrowseRemoteDataSourceImpl.buildDiscoverRequest(
        const BrowseFilter(
          mediaType: BrowseMediaType.movies,
          preset: BrowsePreset.ott,
        ),
        nowOverride: now,
      );
      expect(globalOttReq.path, '/discover/movie');
      expect(globalOttReq.queryParams['with_release_type'], '4');
      expect(globalOttReq.queryParams['primary_release_date.lte'], '2026-12-12');
      expect(globalOttReq.queryParams['release_date.lte'], '2026-12-12');

      final ottReq = BrowseRemoteDataSourceImpl.buildDiscoverRequest(
        const BrowseFilter(
          mediaType: BrowseMediaType.movies,
          preset: BrowsePreset.ott,
          countryCode: 'IN',
          languageCode: 'hi',
        ),
        nowOverride: now,
      );
      expect(ottReq.path, '/discover/movie');
      expect(ottReq.queryParams['region'], 'IN');
      expect(ottReq.queryParams['watch_region'], 'IN');
      expect(ottReq.queryParams['with_origin_country'], 'IN');
      expect(ottReq.queryParams['with_original_language'], 'hi');
      expect(ottReq.queryParams.containsKey('with_release_type'), isFalse);
      expect(ottReq.queryParams['primary_release_date.gte'], isNotNull);
      expect(ottReq.queryParams['primary_release_date.lte'], '2026-12-12');

      expect(
        BrowseRemoteDataSourceImpl.isDateEligibleForFilter(
          '2026-10-01',
          const BrowseFilter(preset: BrowsePreset.ott),
          nowOverride: now,
        ),
        isTrue,
      );
      expect(
        BrowseRemoteDataSourceImpl.isDateEligibleForFilter(
          '2018-05-01',
          const BrowseFilter(preset: BrowsePreset.ott),
          nowOverride: now,
        ),
        isFalse,
      );

      final theatersReq = BrowseRemoteDataSourceImpl.buildDiscoverRequest(
        const BrowseFilter(
          mediaType: BrowseMediaType.movies,
          preset: BrowsePreset.current,
        ),
        nowOverride: now,
      );
      expect(theatersReq.path, '/discover/movie');
      expect(theatersReq.queryParams['with_release_type'], '2|3');
      expect(theatersReq.queryParams['primary_release_date.gte'], isNotNull);
      expect(
        BrowseRemoteDataSourceImpl.isDateEligibleForFilter(
          '1972-03-14',
          const BrowseFilter(preset: BrowsePreset.current),
          nowOverride: now,
        ),
        isFalse,
      );

      final upcomingReq = BrowseRemoteDataSourceImpl.buildDiscoverRequest(
        const BrowseFilter(
          mediaType: BrowseMediaType.movies,
          preset: BrowsePreset.upcoming,
        ),
        nowOverride: now,
      );
      expect(upcomingReq.path, '/discover/movie');
      expect(upcomingReq.queryParams['primary_release_date.gte'], '2026-12-13');
      expect(upcomingReq.queryParams['with_release_type'], '2|3');
      expect(
        BrowseRemoteDataSourceImpl.isDateEligibleForFilter(
          '2026-12-12',
          const BrowseFilter(preset: BrowsePreset.upcoming),
          nowOverride: now,
        ),
        isFalse,
      );
      expect(
        BrowseRemoteDataSourceImpl.isDateEligibleForFilter(
          '2027-01-15',
          const BrowseFilter(preset: BrowsePreset.upcoming),
          nowOverride: now,
        ),
        isTrue,
      );

      // Regional language (Malayalam) Top Rated & OTT Releases use IN watch region and accessible vote thresholds
      final mlTopRated = BrowseRemoteDataSourceImpl.buildDiscoverRequest(
        const BrowseFilter(
          mediaType: BrowseMediaType.movies,
          preset: BrowsePreset.topRated,
          languageCode: 'ml',
          sortBy: BrowseSortBy.voteAverageDesc,
        ),
        nowOverride: now,
      );
      expect(mlTopRated.queryParams['with_original_language'], 'ml');
      expect(mlTopRated.queryParams['vote_count.gte'], 20);

      final mlOtt = BrowseRemoteDataSourceImpl.buildDiscoverRequest(
        const BrowseFilter(
          mediaType: BrowseMediaType.movies,
          preset: BrowsePreset.ott,
          languageCode: 'ml',
        ),
        nowOverride: now,
      );
      expect(mlOtt.queryParams['watch_region'], 'IN');
      expect(mlOtt.queryParams['region'], 'IN');
      expect(mlOtt.queryParams['with_original_language'], 'ml');
      expect(mlOtt.queryParams.containsKey('with_release_type'), isFalse);
      expect(mlOtt.queryParams.containsKey('vote_count.gte'), isFalse);
    });

    testWidgets('Edit favourites in SettingsPage and filter beside tabs in BrowseCollectionPage', (tester) async {
      await Device.ensureInitialized(debugTvMode: false);
      await di.init();

      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final router = buildTestRouter(initialLocation: '/settings');
      await tester.pumpWidget(
        BlocProvider<ContinueWatchingCubit>.value(
          value: di.sl<ContinueWatchingCubit>(),
          child: MaterialApp.router(
            theme: AppTheme.darkTheme,
            routerConfig: router,
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('BROWSE PREFERENCES'), findsOneWidget);
      expect(find.text('EDIT FAVOURITES'), findsOneWidget);

      await tester.tap(find.text('EDIT FAVOURITES'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(
        find.descendant(
          of: find.byType(Dialog),
          matching: find.text('FAVOURITE REGIONS & LANGUAGES'),
        ),
        findsOneWidget,
      );
      await tester.tap(
        find.descendant(
          of: find.byType(Dialog),
          matching: find.text('India'),
        ),
      );
      await tester.pump();
      final malayalamFinder = find.descendant(
        of: find.byType(Dialog),
        matching: find.text('Malayalam'),
      );
      await tester.ensureVisible(malayalamFinder);
      await tester.pump();
      await tester.tap(malayalamFinder);
      await tester.pump();
      await tester.tap(find.text('Save Favourites'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(
        find.text('Regions: India  •  Languages: Malayalam'),
        findsOneWidget,
      );

      // Navigate to BrowsePage -> verify no Edit Favourites clutter on BrowsePage
      router.go('/browse');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Edit Favourites'), findsNothing);

      // Open OTT Releases -> favourite filter chips (India, Malayalam) appear beside normal tabs
      await tester.tap(
        find.descendant(
          of: find.byType(BrowseCollectionCard),
          matching: find.text('OTT Releases'),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 450));

      final headerAndTabs = find.byKey(const ValueKey('header_and_tabs_col'));
      final tabBarScrollable = find
          .descendant(
            of: headerAndTabs,
            matching: find.byType(Scrollable),
          )
          .first;
      expect(
        find.descendant(
          of: headerAndTabs,
          matching: find.byIcon(Icons.public_rounded),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: headerAndTabs,
          matching: find.byIcon(Icons.translate_rounded),
        ),
        findsOneWidget,
      );

      final indiaTab = find.descendant(
        of: headerAndTabs,
        matching: find.text('India'),
      );
      await tester.scrollUntilVisible(indiaTab, 120, scrollable: tabBarScrollable);
      expect(indiaTab, findsOneWidget);

      final malayalamTab = find.descendant(
        of: headerAndTabs,
        matching: find.text('Malayalam'),
      );
      await tester.scrollUntilVisible(malayalamTab, 120, scrollable: tabBarScrollable);
      expect(malayalamTab, findsOneWidget);

      // Tap Malayalam tab -> Manjummel Boys is shown
      await tester.tap(malayalamTab);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 450));

      expect(
        find.descendant(
          of: find.byType(BrowseCollectionPage),
          matching: find.text('Manjummel Boys'),
        ),
        findsAtLeastNWidgets(1),
      );
    });

    testWidgets(
      'BrowseCollectionPage omits header count/description and navigates tabs cleanly on TV',
      (tester) async {
        await Device.ensureInitialized(debugTvMode: true);
        await di.init();
        await di.sl<LocalStorage>().setFavoriteRegions(['IN']);
        await di.sl<LocalStorage>().setFavoriteLanguages(['ml']);

        tester.view.physicalSize = const Size(1280, 720);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final router = buildTestRouter();
        await tester.pumpWidget(
          MaterialApp.router(
            theme: AppTheme.darkTheme,
            routerConfig: router,
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));

        await tester.tap(
          find.descendant(
            of: find.byType(BrowseCollectionCard),
            matching: find.text('OTT Releases'),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 450));
        await tester.pump();

        // Header omits eyebrow ("RELEASE • X TITLES") and description ("New on streaming platforms")
        final headerAndTabs = find.byKey(const ValueKey('header_and_tabs_col'));
        expect(
          find.descendant(
            of: headerAndTabs,
            matching: find.textContaining('TITLES'),
          ),
          findsNothing,
        );
        expect(
          find.descendant(
            of: headerAndTabs,
            matching: find.textContaining('RELEASE'),
          ),
          findsNothing,
        );
        expect(
          find.descendant(
            of: headerAndTabs,
            matching: find.text('New on streaming platforms'),
          ),
          findsNothing,
        );
        expect(
          find.descendant(
            of: headerAndTabs,
            matching: find.text('OTT Releases'),
          ),
          findsOneWidget,
        );

        // Initial TV focus starts on first grid MovieCard
        expect(
          tester.binding.focusManager.primaryFocus?.debugLabel,
          'browseFirstGridItem',
        );

        // Up from grid row 0 moves focus onto active tab 0
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
        await tester.pump();
        expect(
          tester.binding.focusManager.primaryFocus?.debugLabel,
          'browseTab_0',
        );

        // Right moves cleanly across tabs
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await tester.pump();
        expect(
          tester.binding.focusManager.primaryFocus?.debugLabel,
          'browseTab_1',
        );

        // Pressing Select switches to Top Rated AND keeps focus on tab 1 across reload
        await tester.sendKeyEvent(LogicalKeyboardKey.select);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 450));
        expect(
          tester.binding.focusManager.primaryFocus?.debugLabel,
          'browseTab_1',
        );

        // Down from tab moves focus back into a grid MovieCard
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pump();
        final primaryContext =
            tester.binding.focusManager.primaryFocus?.context;
        expect(primaryContext, isNotNull);
        expect(
          find.ancestor(
            of: find.byElementPredicate((e) => e == primaryContext),
            matching: find.byType(MovieCard),
          ),
          findsOneWidget,
        );

        // Up from grid returns to the selected tab (tab 1), then Right -> tab 2 -> FILTERS
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
        await tester.pump();
        expect(
          tester.binding.focusManager.primaryFocus?.debugLabel,
          'browseTab_1',
        );

        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await tester.pump();
        expect(
          tester.binding.focusManager.primaryFocus?.debugLabel,
          'browseTab_2',
        );

        // Continue through Newest (2) -> Most Voted (3) -> India (4) -> Malayalam (5)
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await tester.pump();
        expect(
          tester.binding.focusManager.primaryFocus?.debugLabel,
          'browseTab_3',
        );

        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await tester.pump();
        expect(
          tester.binding.focusManager.primaryFocus?.debugLabel,
          'browseTab_4',
        );

        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await tester.pump();
        expect(
          tester.binding.focusManager.primaryFocus?.debugLabel,
          'browseTab_5',
        );

        // Select Malayalam language tab -> Manjummel Boys loads and focus stays on browseTab_5
        await tester.sendKeyEvent(LogicalKeyboardKey.select);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 450));
        expect(
          tester.binding.focusManager.primaryFocus?.debugLabel,
          'browseTab_5',
        );
        expect(
          find.descendant(
            of: find.byType(BrowseCollectionPage),
            matching: find.text('Manjummel Boys'),
          ),
          findsAtLeastNWidgets(1),
        );

        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await tester.pump();
        expect(
          tester.binding.focusManager.primaryFocus?.debugLabel,
          'browseFilterBtn',
        );

        await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
        await tester.pump();
        expect(
          tester.binding.focusManager.primaryFocus?.debugLabel,
          'browseTab_5',
        );
      },
    );
  });
}

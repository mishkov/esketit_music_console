import 'package:esketit_music_console/domain/catalog_submission.dart';
import 'package:esketit_music_console/errors/http_app_error.dart';
import 'package:esketit_music_console/ui/catalog_submission/review_queue_screen.dart';
import 'package:esketit_music_console/ui/catalog_submission/album_cover_preview.dart';
import 'package:esketit_music_console/ui/catalog_submission/staged_audio_player.dart';
import 'package:esketit_music_console/ui/catalog_submission/submission_type_badge.dart';
import 'package:esketit_music_console/use_case/catalog_submission/catalog_submission_repository.dart';
import 'package:esketit_music_console/use_case/track/storage/tracks_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:url_launcher/link.dart';

void main() {
  for (final (kind, width, outdated) in [
    ('author', 1200.0, false),
    ('album', 420.0, true),
  ]) {
    testWidgets('compares $kind updates and gates approval', (tester) async {
      tester.view.physicalSize = Size(width, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repository = _MetadataReviewRepository(kind, outdated);
      await tester.pumpWidget(
        RepositoryProvider<CatalogSubmissionRepository>.value(
          value: repository,
          child: const MaterialApp(
            home: Scaffold(body: ReviewQueueScreen(reviewerId: 8)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('start-review-7')));
      await tester.pumpAndSettle();

      final before = find.text('Before $kind');
      final after = find.text('After $kind');
      expect(before, findsOneWidget);
      expect(after, findsOneWidget);
      expect(
        tester.getTopLeft(before).dy,
        outdated
            ? lessThan(tester.getTopLeft(after).dy)
            : tester.getTopLeft(after).dy,
      );
      final approve = find.byKey(const ValueKey('approve-10'));
      if (outdated) {
        expect(approve, findsNothing);
        expect(
          find.byKey(const ValueKey('request-changes-10')),
          findsOneWidget,
        );
        expect(find.byKey(const ValueKey('reject-10')), findsOneWidget);
        await tester.tap(find.text('View latest published data'));
        await tester.pumpAndSettle();
        expect(find.text('Current album'), findsOneWidget);
      } else {
        expect(approve, findsOneWidget);
        await tester.tap(approve);
        await tester.pumpAndSettle();
        expect(repository.approveCalls, 1);
      }
      expect(tester.takeException(), isNull);
    });
  }

  for (final outdated in [false, true]) {
    testWidgets(
      'album order comparison and review actions, outdated: $outdated',
      (tester) async {
        tester.view.physicalSize = const Size(1200, 1000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final repository = _OrderReviewRepository(outdated: outdated);
        await tester.pumpWidget(
          MultiRepositoryProvider(
            providers: [
              RepositoryProvider<CatalogSubmissionRepository>.value(
                value: repository,
              ),
              RepositoryProvider<TracksStorage>.value(
                value: _FakePhotoStorage(),
              ),
            ],
            child: const MaterialApp(
              home: Scaffold(body: ReviewQueueScreen(reviewerId: 8)),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('start-review-7')));
        await tester.pumpAndSettle();

        expect(find.text('Blue Sky'), findsOneWidget);
        final cover = tester.widget<AlbumCoverPreview>(
          find.byType(AlbumCoverPreview),
        );
        expect(cover.url, 'https://example.com/blue-sky.jpg');
        final before = find.byKey(const ValueKey('track-order-before'));
        final after = find.byKey(const ValueKey('track-order-after'));
        expect(
          tester.getTopRight(before).dx,
          lessThan(tester.getTopLeft(after).dx),
        );
        expect(find.text('Current'), findsNothing);
        expect(find.text('Proposed'), findsNothing);
        expect(
          find
              .descendant(of: before, matching: find.byType(Text))
              .evaluate()
              .map((e) => (e.widget as Text).data),
          ['Before', '1.', 'I love you (#1)', '4.', 'Brick Heart (#2)'],
        );
        expect(
          find
              .descendant(of: after, matching: find.byType(Text))
              .evaluate()
              .map((e) => (e.widget as Text).data),
          ['After', '1.', 'Brick Heart (#2)', '10.', 'I love you (#1)'],
        );
        expect(
          find.byKey(const ValueKey('approve-10')),
          outdated ? findsNothing : findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('outdated-track-order-message')),
          outdated ? findsOneWidget : findsNothing,
        );
        expect(
          tester
              .widget<FilledButton>(
                find.byKey(const ValueKey('request-changes-10')),
              )
              .onPressed,
          isNotNull,
        );
        expect(
          tester
              .widget<FilledButton>(find.byKey(const ValueKey('reject-10')))
              .onPressed,
          isNotNull,
        );
        if (outdated) {
          await tester.tap(find.byKey(const ValueKey('request-changes-10')));
          await tester.pumpAndSettle();
          await tester.enterText(
            find.byKey(const ValueKey('review-feedback-message')),
            'Refresh the album order',
          );
          await tester.tap(
            find.widgetWithText(FilledButton, 'Request changes').last,
          );
          await tester.pumpAndSettle();
          expect(repository.requestChangesCalls, 1);
          expect(repository.approveCalls, 0);
        }
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final width in [1200.0, 400.0]) {
    testWidgets('opens source metadata URL in a new tab at width $width', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const channel = MethodChannel('plugins.flutter.io/url_launcher');
      final launches = <MethodCall>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        call,
      ) async {
        launches.add(call);
        return true;
      });
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          null,
        ),
      );

      await tester.pumpWidget(
        RepositoryProvider<CatalogSubmissionRepository>.value(
          value: _FakeReviewRepository(),
          child: const MaterialApp(
            home: Scaffold(body: ReviewQueueScreen(reviewerId: 8)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('start-review-7')));
      await tester.pumpAndSettle();

      final card = find.byKey(const ValueKey('source-metadata-card'));
      await tester.scrollUntilVisible(
        card,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      final linkFinder = find.descendant(of: card, matching: find.byType(Link));
      final link = tester.widget<Link>(linkFinder);
      const url = 'https://music.youtube.com/watch?v=abc123';
      expect(link.uri, Uri.parse(url));
      expect(link.target, LinkTarget.blank);
      expect(
        find.descendant(of: card, matching: find.text('—')),
        findsNWidgets(2),
      );
      expect(
        find.descendant(of: card, matching: find.byType(DataTable)),
        width < 640 ? findsNothing : findsOneWidget,
      );

      final urlText = find.descendant(of: card, matching: find.text(url));
      await Scrollable.ensureVisible(tester.element(urlText), alignment: 0.3);
      await tester.pumpAndSettle();
      await tester.tap(urlText);
      await tester.pumpAndSettle();
      expect(launches, hasLength(1));
      expect(launches.single.method, 'launch');
      expect(launches.single.arguments['url'], url);
      expect(launches.single.arguments['useWebView'], isFalse);
      expect(launches.single.arguments['useSafariVC'], isFalse);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'shows dependency conflict after author feedback and keeps the album open',
    (tester) async {
      const message =
          'catalog submission has unresolved dependencies: review album and authors first';
      final repository = _DependencyConflictRepository()
        ..approveError = const HttpAppError(
          message: 'Request failed',
          path: '/catalog-reviews/submissions/11/approve',
          statusCode: 409,
          responseBody: '$message\n',
        );
      await tester.pumpWidget(
        MultiRepositoryProvider(
          providers: [
            RepositoryProvider<CatalogSubmissionRepository>.value(
              value: repository,
            ),
            RepositoryProvider<TracksStorage>.value(value: _FakePhotoStorage()),
          ],
          child: const MaterialApp(
            home: Scaffold(body: ReviewQueueScreen(reviewerId: 8)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('start-review-7')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('request-changes-12')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('review-feedback-message')),
        'Fix the author',
      );
      await tester.tap(
        find.widgetWithText(FilledButton, 'Request changes').last,
      );
      await tester.pumpAndSettle();
      expect(repository.requestChangesCalls, 1);
      expect(find.byKey(const ValueKey('approve-11')), findsOneWidget);

      for (var attempt = 0; attempt < 2; attempt++) {
        await tester.tap(find.byKey(const ValueKey('approve-11')));
        await tester.pumpAndSettle();

        expect(find.byType(AlertDialog), findsOneWidget);
        expect(find.text('Review failed'), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text(message),
          ),
          findsOneWidget,
        );
        expect(find.byKey(const ValueKey('start-review-7')), findsNothing);
        expect(find.text('Submission #11'), findsOneWidget);

        await tester.tap(find.widgetWithText(TextButton, 'OK'));
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsNothing);
        expect(
          tester
              .widget<FilledButton>(find.byKey(const ValueKey('approve-11')))
              .onPressed,
          isNotNull,
        );
      }
      expect(repository.approveCalls, 2);

      repository.approveError = null;
      await tester.tap(find.byKey(const ValueKey('approve-11')));
      await tester.pumpAndSettle();
      expect(repository.approveCalls, 3);
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text(message), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  for (final statusCode in [409, 500]) {
    testWidgets(
      'shows decision error $statusCode even when the lease is lost',
      (tester) async {
        final repository =
            _FakeReviewRepository(entityType: CatalogSubmissionEntityType.album)
              ..approveError = HttpAppError(
                message: 'Request failed',
                path: '/approve',
                statusCode: statusCode,
                responseBody: 'Server review error',
              )
              ..loseLeaseAfterApproval = statusCode == 409;
        await tester.pumpWidget(
          RepositoryProvider<CatalogSubmissionRepository>.value(
            value: repository,
            child: const MaterialApp(
              home: Scaffold(body: ReviewQueueScreen(reviewerId: 8)),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('start-review-7')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('approve-10')));
        await tester.pumpAndSettle();

        expect(find.byType(AlertDialog), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text('Server review error'),
          ),
          findsOneWidget,
        );
        await tester.tap(find.widgetWithText(TextButton, 'OK'));
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsNothing);
        expect(
          find.byKey(const ValueKey('start-review-7')),
          statusCode == 409 ? findsOneWidget : findsNothing,
        );
        expect(
          find.byKey(const ValueKey('approve-10')),
          statusCode == 409 ? findsNothing : findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final entityType in CatalogSubmissionEntityType.values.where(
    (type) =>
        type != CatalogSubmissionEntityType.trackUpdate &&
        !type.isMetadataUpdate,
  )) {
    testWidgets('shows separate external links for ${entityType.label}', (
      tester,
    ) async {
      await tester.pumpWidget(
        MultiRepositoryProvider(
          providers: [
            RepositoryProvider<CatalogSubmissionRepository>.value(
              value: _FakeReviewRepository(entityType: entityType),
            ),
            RepositoryProvider<TracksStorage>.value(value: _FakePhotoStorage()),
          ],
          child: const MaterialApp(
            home: Scaffold(body: ReviewQueueScreen(reviewerId: 8)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('start-review-7')));
      await tester.pumpAndSettle();

      final card = find.byKey(
        const ValueKey('external-links-information-card'),
      );
      await tester.scrollUntilVisible(
        card,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(card, findsOneWidget);
      expect(
        find.descendant(of: card, matching: find.text('Streaming link')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: card, matching: find.text('https://example.com')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: card, matching: find.text('Recorded live')),
        findsNothing,
      );
    });
  }

  testWidgets(
    'shows author name and navigable photos without unsupported blocks',
    (tester) async {
      await tester.pumpWidget(
        MultiRepositoryProvider(
          providers: [
            RepositoryProvider<CatalogSubmissionRepository>.value(
              value: _FakeAuthorReviewRepository(),
            ),
            RepositoryProvider<TracksStorage>.value(value: _FakePhotoStorage()),
          ],
          child: const MaterialApp(
            home: Scaffold(body: ReviewQueueScreen(reviewerId: 8)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('start-review-7')));
      await tester.pumpAndSettle();

      final card = find.byKey(const ValueKey('author-information-card'));
      expect(card, findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('review-navigation-header')),
          matching: find.text('Author'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: card, matching: find.text('The Full Author Name')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('additional-info-card')), findsNothing);
      expect(find.byKey(const ValueKey('source-metadata-card')), findsNothing);
      expect(find.byKey(const ValueKey('track-preview-card')), findsNothing);
      expect(find.text('1 of 2'), findsOneWidget);
      expect(
        tester
            .widget<Image>(find.byKey(const ValueKey('author-photo-image')))
            .image,
        isA<NetworkImage>().having(
          (image) => image.url,
          'url',
          'https://example.com/first.jpg',
        ),
      );

      await tester.tap(find.byKey(const ValueKey('next-author-photo')));
      await tester.pumpAndSettle();
      expect(find.text('2 of 2'), findsOneWidget);
      expect(
        (tester
                    .widget<Image>(
                      find.byKey(const ValueKey('author-photo-image')),
                    )
                    .image
                as NetworkImage)
            .url,
        'https://example.com/second.jpg',
      );
      await tester.tap(find.byKey(const ValueKey('open-author-photo')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('full-screen-author-photo')),
        findsOneWidget,
      );
      await tester.tap(
        find.byKey(const ValueKey('previous-full-screen-author-photo')),
      );
      await tester.pumpAndSettle();
      expect(find.text('1 of 2'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('close-author-photo')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('full-screen-author-photo')),
        findsNothing,
      );
    },
  );

  for (final status in [
    CatalogSubmissionStatus.pendingReview,
    CatalogSubmissionStatus.changesRequested,
  ]) {
    testWidgets('separates author JSON and history for ${status.label}', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1200, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final isPending = status == CatalogSubmissionStatus.pendingReview;
      final feedback = isPending
          ? <CatalogSubmissionFeedback>[]
          : [
              CatalogSubmissionFeedback(
                id: 1,
                submissionId: 12,
                kind: CatalogSubmissionStatus.changesRequested,
                message: 'Use another photo',
                ratingPenalty: 1,
                createdAt: DateTime(2026, 10, 1, 23, 50),
              ),
            ];
      await tester.pumpWidget(
        MultiRepositoryProvider(
          providers: [
            RepositoryProvider<CatalogSubmissionRepository>.value(
              value: _FakeAuthorReviewRepository(
                status: status,
                feedback: feedback,
              ),
            ),
            RepositoryProvider<TracksStorage>.value(value: _FakePhotoStorage()),
          ],
          child: const MaterialApp(
            home: Scaffold(body: ReviewQueueScreen(reviewerId: 8)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('start-review-7')));
      await tester.pumpAndSettle();

      final rawJson = find.byKey(const ValueKey('raw-json-card-12'));
      final history = find.byKey(const ValueKey('history-card-12'));
      expect(rawJson, findsOneWidget);
      expect(history, findsOneWidget);
      expect(find.byKey(const ValueKey('review-submission-12')), findsNothing);
      expect(find.text('The Full Author Name'), findsOneWidget);
      expect(
        find.descendant(of: rawJson, matching: find.text('Raw JSON')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: history, matching: find.text('History')),
        findsOneWidget,
      );
      expect(
        tester.getBottomLeft(rawJson).dy,
        lessThan(tester.getTopLeft(history).dy),
      );
      expect(
        find.descendant(of: history, matching: find.byType(ExpansionTile)),
        findsNothing,
      );
      if (isPending) {
        expect(find.text('No feedback history.'), findsOneWidget);
        expect(find.byKey(const ValueKey('approve-12')), findsOneWidget);
      } else {
        expect(
          find.descendant(
            of: history,
            matching: find.text('Use another photo'),
          ),
          findsOneWidget,
        );
        expect(
          find.text('Changes requested · penalty 1 · 2026-10-01 23:50'),
          findsOneWidget,
        );
        expect(
          find.text(
            'Context only — only pending submissions can receive a decision.',
          ),
          findsOneWidget,
        );
        expect(find.byKey(const ValueKey('review-decision-bar')), findsNothing);
      }

      expect(find.textContaining('"currentName"'), findsNothing);
      await tester.tap(find.text('Raw JSON'));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: rawJson,
          matching: find.textContaining('"currentName"'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: history,
          matching: find.textContaining('"currentName"'),
        ),
        findsNothing,
      );
      await tester.tap(find.text('Raw JSON'));
      await tester.pumpAndSettle();
      expect(find.textContaining('"currentName"'), findsNothing);
    });
  }

  testWidgets('wraps source metadata within the card at desktop width', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      RepositoryProvider<CatalogSubmissionRepository>.value(
        value: _FakeReviewRepository(),
        child: const MaterialApp(
          home: Scaffold(body: ReviewQueueScreen(reviewerId: 8)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('start-review-7')));
    await tester.pumpAndSettle();

    final card = find.byKey(const ValueKey('source-metadata-card'));
    await tester.scrollUntilVisible(
      card,
      200,
      scrollable: find.byType(Scrollable).first,
    );

    final url = find.text('https://music.youtube.com/watch?v=abc123');
    expect(
      find.descendant(
        of: card,
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is Scrollable &&
              (widget.axisDirection == AxisDirection.left ||
                  widget.axisDirection == AxisDirection.right),
        ),
      ),
      findsNothing,
    );
    expect(tester.getSize(url).height, greaterThan(24));
    expect(tester.getTopRight(url).dx, lessThan(tester.getTopRight(card).dx));
  });

  testWidgets(
    'stacks source metadata without horizontal overflow on narrow screens',
    (tester) async {
      tester.view.physicalSize = const Size(400, 600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        RepositoryProvider<CatalogSubmissionRepository>.value(
          value: _FakeReviewRepository(),
          child: const MaterialApp(
            home: Scaffold(body: ReviewQueueScreen(reviewerId: 8)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('start-review-7')));
      await tester.pumpAndSettle();

      final card = find.byKey(const ValueKey('source-metadata-card'));
      await tester.scrollUntilVisible(
        card,
        200,
        scrollable: find.byType(Scrollable).first,
      );

      expect(
        find.descendant(of: card, matching: find.byType(DataTable)),
        findsNothing,
      );
      expect(
        find.descendant(
          of: card,
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is Scrollable &&
                (widget.axisDirection == AxisDirection.left ||
                    widget.axisDirection == AxisDirection.right),
          ),
        ),
        findsNothing,
      );
      expect(
        find.descendant(of: card, matching: find.text('Provider')),
        findsNWidgets(2),
      );
      expect(
        find.text('https://music.youtube.com/watch?v=abc123'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'keeps the track preview player alive while it is scrolled away',
    (tester) async {
      tester.view.physicalSize = const Size(800, 400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final repository = _FakeReviewRepository(includeSecondSubmission: true);
      await tester.pumpWidget(
        RepositoryProvider<CatalogSubmissionRepository>.value(
          value: repository,
          child: const MaterialApp(
            home: Scaffold(body: ReviewQueueScreen(reviewerId: 8)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('start-review-7')));
      await tester.pumpAndSettle();

      final preview = find.byType(StagedAudioPlayer);
      await tester.tap(find.byKey(const ValueKey('next-review-submission')));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        preview,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      final playerState = tester.state(preview);
      final scrollable = tester.state<ScrollableState>(
        find.byType(Scrollable).first,
      );
      scrollable.position.jumpTo(scrollable.position.maxScrollExtent);
      await tester.pumpAndSettle();

      expect(playerState.mounted, isTrue);

      scrollable.position.jumpTo(0);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        preview,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(tester.state(preview), same(playerState));

      scrollable.position.jumpTo(0);
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('previous-review-submission')),
      );
      await tester.pumpAndSettle();
      expect(playerState.mounted, isFalse);
    },
  );

  testWidgets('groups the queue and never exposes requester editing', (
    tester,
  ) async {
    final repository = _FakeReviewRepository();
    await tester.pumpWidget(
      RepositoryProvider<CatalogSubmissionRepository>.value(
        value: repository,
        child: const MaterialApp(
          home: Scaffold(body: ReviewQueueScreen(reviewerId: 8)),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('requester@example.com'), findsOneWidget);
    expect(find.text('Pending: 1'), findsOneWidget);
    expect(find.text('Import rating: 10'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('start-review-7')));
    await tester.pumpAndSettle();

    expect(find.text('Reviewing requester@example.com'), findsOneWidget);
    expect(find.text('Track'), findsWidgets);
    expect(find.text('Track information'), findsOneWidget);
    expect(
      find.ancestor(
        of: find.byKey(const ValueKey('track-information-card')),
        matching: find.byKey(const ValueKey('review-submission-10')),
      ),
      findsNothing,
    );
    expect(find.byType(ExpansionTile), findsNothing);
    expect(find.text('Edit'), findsNothing);
    final decisionBar = find.byKey(const ValueKey('review-decision-bar'));
    final reviewBounds = tester.getBottomRight(find.byType(ReviewQueueScreen));
    final barPosition = tester.getBottomRight(decisionBar);
    expect(barPosition.dx, closeTo(reviewBounds.dx - 16, 1));
    expect(barPosition.dy, closeTo(reviewBounds.dy - 16, 1));
    expect(find.byKey(const ValueKey('approve-10')), findsOneWidget);

    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('track-preview-card')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Track preview'), findsOneWidget);
    expect(find.byKey(const ValueKey('track-preview-card')), findsOneWidget);
    expect(
      tester
          .getTopLeft(find.byKey(const ValueKey('track-information-card')))
          .dy,
      lessThan(
        tester.getTopLeft(find.byKey(const ValueKey('track-preview-card'))).dy,
      ),
    );
    expect(
      find.ancestor(
        of: find.byKey(const ValueKey('staged-audio-progress-42')),
        matching: find.byKey(const ValueKey('review-submission-10')),
      ),
      findsNothing,
    );
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('source-metadata-card')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Source metadata'), findsOneWidget);
    expect(
      tester.getTopLeft(find.byKey(const ValueKey('additional-info-card'))).dy,
      lessThan(
        tester
            .getTopLeft(find.byKey(const ValueKey('source-metadata-card')))
            .dy,
      ),
    );
    expect(
      tester
          .widget<DataTable>(
            find.descendant(
              of: find.byKey(const ValueKey('source-metadata-card')),
              matching: find.byType(DataTable),
            ),
          )
          .rows,
      hasLength(2),
    );
    expect(find.text('youtube_music'), findsOneWidget);
    expect(find.text('telegram'), findsOneWidget);
    expect(find.text('{"videoId":"abc123"}'), findsOneWidget);
    expect(
      find.text('https://music.youtube.com/watch?v=abc123'),
      findsOneWidget,
    );
    expect(
      find.ancestor(
        of: find.byKey(const ValueKey('source-metadata-card')),
        matching: find.byKey(const ValueKey('review-submission-10')),
      ),
      findsNothing,
    );
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('additional-info-card')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Additional info'), findsOneWidget);
    expect(find.text('Credits'), findsOneWidget);
    expect(find.text('Recorded live'), findsOneWidget);
    expect(find.text('Notes'), findsOneWidget);
    expect(find.text('First take'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('additional-info-card')),
        matching: find.text('Streaming link'),
      ),
      findsNothing,
    );
    await tester.scrollUntilVisible(
      find.text('Raw JSON'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Raw JSON'), findsOneWidget);
    expect(find.textContaining('rawOnly'), findsNothing);
    await tester.tap(find.text('Raw JSON'));
    await tester.pumpAndSettle();
    expect(find.textContaining('rawOnly'), findsOneWidget);
    await tester.tap(find.text('Raw JSON'));
    await tester.pumpAndSettle();
    expect(find.textContaining('rawOnly'), findsNothing);
    expect(find.byKey(const ValueKey('approve-10')), findsOneWidget);
    expect(tester.getBottomRight(decisionBar), barPosition);
    expect(
      find.ancestor(
        of: decisionBar,
        matching: find.byKey(const ValueKey('review-submission-10')),
      ),
      findsNothing,
    );
  });

  testWidgets('validates required feedback and non-negative penalty', (
    tester,
  ) async {
    final repository = _FakeReviewRepository();
    await tester.pumpWidget(
      RepositoryProvider<CatalogSubmissionRepository>.value(
        value: repository,
        child: const MaterialApp(
          home: Scaffold(body: ReviewQueueScreen(reviewerId: 8)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('start-review-7')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('request-changes-10')));
    await tester.pumpAndSettle();

    expect(
      tester
          .widget<TextFormField>(
            find.byKey(const ValueKey('review-rating-penalty')),
          )
          .controller
          ?.text,
      '0',
    );

    await tester.tap(find.widgetWithText(FilledButton, 'Request changes').last);
    await tester.pump();
    expect(find.text('Feedback message is required.'), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('review-feedback-message')),
      'Fix the author',
    );
    await tester.enterText(
      find.byKey(const ValueKey('review-rating-penalty')),
      '-1',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Request changes').last);
    await tester.pump();
    expect(
      find.text('Enter an integer that is zero or greater.'),
      findsOneWidget,
    );
    expect(repository.requestChangesCalls, 0);
  });

  testWidgets('reviews authors, albums, then tracks with the review header', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final repository = _FakeReviewRepository(
      includeSecondSubmission: true,
      includeAuthorSubmission: true,
    );
    final selectedNames = <String?>[];
    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<CatalogSubmissionRepository>.value(
            value: repository,
          ),
          RepositoryProvider<TracksStorage>.value(value: _FakePhotoStorage()),
        ],
        child: MaterialApp(
          theme: ThemeData(
            colorSchemeSeed: Colors.green,
            brightness: Brightness.dark,
            useMaterial3: true,
          ),
          home: Scaffold(
            body: ReviewQueueScreen(
              reviewerId: 8,
              onSelectedSubmissionChanged: selectedNames.add,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('start-review-7')));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('review-navigation-header')),
      findsOneWidget,
    );
    expect(find.text('Submission #12'), findsOneWidget);
    final typeBadge = find.byType(SubmissionTypeBadge);
    expect(
      find.descendant(of: typeBadge, matching: find.text('Author')),
      findsOneWidget,
    );
    final chip = tester.widget<Chip>(
      find.descendant(of: typeBadge, matching: find.byType(Chip)),
    );
    final colors = Theme.of(tester.element(typeBadge)).colorScheme;
    expect(chip.backgroundColor, colors.primaryContainer);
    expect(chip.labelStyle?.color, colors.onPrimaryContainer);
    expect(
      tester.getTopLeft(typeBadge).dx,
      greaterThan(tester.getTopRight(find.text('Submission #12')).dx),
    );
    expect(selectedNames.last, 'The Full Author Name');
    expect(find.text('1 of 3'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('author-information-card')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('approve-12')), findsOneWidget);
    expect(find.byKey(const ValueKey('track-information-card')), findsNothing);
    expect(find.byKey(const ValueKey('track-preview-card')), findsNothing);
    expect(find.byKey(const ValueKey('review-submission-11')), findsNothing);
    expect(
      tester
          .widget<IconButton>(
            find.byKey(const ValueKey('previous-review-submission')),
          )
          .onPressed,
      isNull,
    );

    await tester.tap(find.byKey(const ValueKey('next-review-submission')));
    await tester.pumpAndSettle();

    expect(find.text('Submission #11'), findsOneWidget);
    expect(
      find.descendant(of: typeBadge, matching: find.text('Album')),
      findsOneWidget,
    );
    expect(selectedNames.last, 'Second album');
    expect(find.text('2 of 3'), findsOneWidget);
    expect(find.byKey(const ValueKey('review-submission-10')), findsNothing);
    expect(find.byKey(const ValueKey('review-submission-11')), findsOneWidget);
    expect(find.byKey(const ValueKey('track-preview-card')), findsNothing);
    expect(find.byKey(const ValueKey('approve-10')), findsNothing);
    expect(find.byKey(const ValueKey('approve-11')), findsOneWidget);
    expect(find.text('Second album'), findsOneWidget);
    expect(find.text('Raw JSON'), findsOneWidget);
    expect(find.byType(ExpansionTile), findsOneWidget);
    final albumCard = find.byKey(const ValueKey('review-submission-11'));
    final additionalInfoCard = find.byKey(
      const ValueKey('additional-info-card'),
    );
    final externalLinksCard = find.byKey(
      const ValueKey('external-links-information-card'),
    );
    expect(
      tester
          .getBottomLeft(find.byKey(const ValueKey('review-navigation-header')))
          .dy,
      lessThan(tester.getTopLeft(albumCard).dy),
    );
    expect(
      tester.getBottomLeft(albumCard).dy,
      lessThan(tester.getTopLeft(additionalInfoCard).dy),
    );
    expect(
      tester.getBottomLeft(additionalInfoCard).dy,
      lessThan(tester.getTopLeft(externalLinksCard).dy),
    );
    expect(
      find.descendant(of: albumCard, matching: find.text('Sep 27, 2026')),
      findsOneWidget,
    );
    final rawJsonCard = find.byKey(const ValueKey('raw-json-card-11'));
    expect(rawJsonCard, findsOneWidget);
    expect(
      find.descendant(of: albumCard, matching: find.text('Raw JSON')),
      findsNothing,
    );
    expect(
      find.descendant(of: rawJsonCard, matching: find.text('Raw JSON')),
      findsOneWidget,
    );
    expect(
      tester.getBottomLeft(externalLinksCard).dy,
      lessThan(tester.getTopLeft(rawJsonCard).dy),
    );
    expect(find.text('No text additional info.'), findsOneWidget);
    expect(find.text('No external links.'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('next-review-submission')));
    await tester.pumpAndSettle();

    expect(find.text('Submission #10'), findsOneWidget);
    expect(
      find.descendant(of: typeBadge, matching: find.text('Track')),
      findsOneWidget,
    );
    expect(selectedNames.last, 'Track');
    expect(find.text('3 of 3'), findsOneWidget);
    expect(find.byKey(const ValueKey('review-submission-11')), findsNothing);
    expect(
      find.byKey(const ValueKey('track-information-card')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('approve-10')), findsOneWidget);
    expect(
      tester
          .widget<IconButton>(
            find.byKey(const ValueKey('next-review-submission')),
          )
          .onPressed,
      isNull,
    );

    await tester.tap(find.byKey(const ValueKey('previous-review-submission')));
    await tester.pumpAndSettle();
    expect(selectedNames.last, 'Second album');
    await tester.tap(find.byKey(const ValueKey('previous-review-submission')));
    await tester.pumpAndSettle();
    expect(selectedNames.last, 'The Full Author Name');

    await tester.tap(find.byKey(const ValueKey('end-review')));
    await tester.pumpAndSettle();
    expect(selectedNames.last, isNull);
    expect(find.byKey(const ValueKey('review-decision-bar')), findsNothing);
  });
}

class _FakeReviewRepository extends Fake
    implements CatalogSubmissionRepository {
  _FakeReviewRepository({
    this.includeSecondSubmission = false,
    this.entityType = CatalogSubmissionEntityType.track,
    this.includeAuthorSubmission = false,
  });

  final bool includeSecondSubmission;
  final CatalogSubmissionEntityType entityType;
  final bool includeAuthorSubmission;
  int requestChangesCalls = 0;
  int approveCalls = 0;
  HttpAppError? approveError;
  bool loseLeaseAfterApproval = false;

  CatalogReviewRequester get requester => CatalogReviewRequester(
    userId: 7,
    email: 'requester@example.com',
    pendingCount: 1,
    importRating: 10,
    oldestPendingAt: DateTime.utc(2026, 9, 20),
  );

  CatalogSubmission get submission => CatalogSubmission(
    id: 10,
    entityType: entityType,
    entityId: 42,
    requesterUserId: 7,
    status: CatalogSubmissionStatus.pendingReview,
    snapshot: const {'name': 'Track'},
    entity: const {
      'name': 'Track',
      'rawOnly': 'Visible only when expanded',
      'additionalInfo': [
        {'type': 'text', 'title': 'Credits', 'text': 'Recorded live'},
        {
          'type': 'external_link',
          'provider': 'music',
          'title': 'Streaming link',
          'url': 'https://example.com',
        },
        {'type': 'text', 'title': 'Notes', 'text': 'First take'},
      ],
      'sourceMetadata': [
        {
          'provider': 'youtube_music',
          'kind': 'stream',
          'identity': {'videoId': 'abc123'},
          'url': 'https://music.youtube.com/watch?v=abc123',
        },
        {
          'provider': 'telegram',
          'identity': {'messageId': 42},
        },
      ],
    },
    feedback: const [],
    createdAt: DateTime.utc(2026, 9, 26),
    submittedAt: DateTime.utc(2026, 9, 26),
    updatedAt: DateTime.utc(2026, 9, 26),
  );

  @override
  Future<List<CatalogReviewRequester>> getReviewRequesters() async => [
    requester,
  ];

  @override
  Future<CatalogReviewLease> acquireLease(int requesterId) async =>
      CatalogReviewLease(
        requesterUserId: 7,
        reviewerUserId: 8,
        leaseToken: 'widget-secret',
        acquiredAt: DateTime.utc(2026, 9, 26),
        heartbeatAt: DateTime.utc(2026, 9, 26),
        expiresAt: DateTime.utc(2099),
      );

  @override
  Future<List<CatalogSubmission>> getReviewSubmissions(
    int requesterId,
    String leaseToken,
  ) async {
    if (loseLeaseAfterApproval && approveCalls > 0) {
      throw const HttpAppError(
        message: 'review lease expired',
        path: '/submissions',
        statusCode: 409,
      );
    }
    return [
      submission,
      if (includeSecondSubmission)
        CatalogSubmission(
          id: 11,
          entityType: CatalogSubmissionEntityType.album,
          entityId: 43,
          requesterUserId: 7,
          status: CatalogSubmissionStatus.pendingReview,
          snapshot: const {'title': 'Second album'},
          entity: const {
            'title': 'Second album',
            'releaseDate': '2026-09-27T00:00:00Z',
          },
          feedback: const [],
          createdAt: DateTime.utc(2026, 9, 26),
          submittedAt: DateTime.utc(2026, 9, 26),
          updatedAt: DateTime.utc(2026, 9, 26),
        ),
      if (includeAuthorSubmission) _FakeAuthorReviewRepository().submission,
    ];
  }

  @override
  Future<CatalogSubmission> approve(int submissionId, String leaseToken) async {
    approveCalls += 1;
    if (approveError != null) throw approveError!;
    return submission;
  }

  @override
  Future<CatalogSubmission> requestChanges(
    int submissionId,
    String leaseToken,
    CatalogReviewDecision decision,
  ) async {
    requestChangesCalls += 1;
    return submission;
  }

  @override
  Future<void> releaseLease(int requesterId, String leaseToken) async {}
}

class _MetadataReviewRepository extends _FakeReviewRepository {
  _MetadataReviewRepository(this.kind, this.outdated);

  final String kind;
  final bool outdated;

  @override
  CatalogSubmission get submission {
    final field = kind == 'author' ? 'currentName' : 'title';
    return CatalogSubmission.fromJson({
      'id': 10,
      'entityType': '${kind}_update',
      'entityId': 42,
      'requesterUserId': 7,
      'status': 'pending_review',
      'snapshot': {},
      'entity': {
        'before': {field: 'Before $kind'},
        'after': {field: 'After $kind'},
        'current': {field: 'Current $kind'},
        'changedFields': [field],
        'targetAvailable': true,
        'isOutdated': outdated,
        'reason': 'Correct the published name',
      },
      'createdAt': '2026-10-21T12:00:00Z',
      'submittedAt': '2026-10-21T12:00:00Z',
      'updatedAt': '2026-10-21T12:00:00Z',
    });
  }
}

class _OrderReviewRepository extends _FakeReviewRepository {
  _OrderReviewRepository({required this.outdated});
  final bool outdated;

  @override
  CatalogSubmission get submission => CatalogSubmission.fromJson({
    'id': 10,
    'entityType': 'album_track_order',
    'entityId': 42,
    'requesterUserId': 7,
    'status': 'pending_review',
    'snapshot': {},
    'entity': {
      'albumId': 42,
      'albumTitle': 'Blue Sky',
      'coverImagePath': 'blue-sky.jpg',
      'targetAvailable': true,
      'expectedOrderRevision': 2,
      'currentOrderRevision': 2,
      'baseTracks': [
        {'trackId': 2, 'trackNumber': 4},
        {'trackId': 1, 'trackNumber': 1},
      ],
      'tracks': [
        {'trackId': 1, 'trackNumber': 10},
        {'trackId': 2, 'trackNumber': 1},
      ],
      'currentTracks': [
        {'trackId': 1, 'trackNumber': 1},
        {'trackId': 2, 'trackNumber': outdated ? 5 : 4},
      ],
      'trackDetails': [
        {'id': 1, 'name': 'I love you'},
        {'id': 2, 'name': 'Brick Heart'},
      ],
    },
    'createdAt': '2026-10-21T12:00:00Z',
    'submittedAt': '2026-10-21T12:00:00Z',
    'updatedAt': '2026-10-21T12:00:00Z',
  });
}

class _DependencyConflictRepository extends _FakeReviewRepository {
  _DependencyConflictRepository()
    : super(includeSecondSubmission: true, includeAuthorSubmission: true);

  @override
  Future<List<CatalogSubmission>> getReviewSubmissions(
    int requesterId,
    String leaseToken,
  ) async {
    final submissions = await super.getReviewSubmissions(
      requesterId,
      leaseToken,
    );
    return submissions
        .where((submission) => submission.id != 12 || requestChangesCalls == 0)
        .toList();
  }
}

class _FakeAuthorReviewRepository extends _FakeReviewRepository {
  _FakeAuthorReviewRepository({
    this.status = CatalogSubmissionStatus.pendingReview,
    this.feedback = const [],
  });

  final CatalogSubmissionStatus status;
  final List<CatalogSubmissionFeedback> feedback;

  @override
  CatalogSubmission get submission => CatalogSubmission(
    id: 12,
    entityType: CatalogSubmissionEntityType.author,
    entityId: 44,
    requesterUserId: 7,
    status: status,
    snapshot: const {},
    entity: const {
      'currentName': 'The Full Author Name',
      'photos': ['first.jpg', 'second.jpg'],
    },
    feedback: feedback,
    createdAt: DateTime.utc(2026, 9, 26),
    submittedAt: DateTime.utc(2026, 9, 26),
    updatedAt: DateTime.utc(2026, 9, 26),
  );
}

class _FakePhotoStorage extends Fake implements TracksStorage {
  @override
  String resolveAlbumCoverUrl(String path) => 'https://example.com/$path';
  @override
  String resolveAuthorPhotoUrl(String photoPath) =>
      'https://example.com/$photoPath';
}

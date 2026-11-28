import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:shot/app/theme/theme.dart';
import 'package:shot/data/database/app_database.dart';
import 'package:shot/data/providers/database_providers.dart';
import 'package:shot/data/repositories/review_repository.dart';
import 'package:shot/domain/models/media_permission_status.dart';
import 'package:shot/domain/models/review_state.dart';
import 'package:shot/domain/models/screenshot_item.dart';
import 'package:shot/features/discovery/providers/discovery_providers.dart';
import 'package:shot/features/review/presentation/deletion_review_screen.dart';
import 'package:shot/features/review/providers/review_notifier.dart';
import 'package:shot/features/review/providers/deletion_review_notifier.dart';
import 'package:shot/features/review/state/review_session_state.dart';
import 'package:shot/services/media_library_service.dart';
import 'package:shot/services/permission_service.dart';
import 'package:shot/services/reconciliation_service.dart';

class FakeDualPermissionService
    implements IPermissionService, IMediaPermissionService {
  PermissionState rawState = PermissionState.authorized;
  MediaPermissionStatus domainStatus = MediaPermissionStatus.fullAccess;

  @override
  Future<MediaPermissionStatus> checkStatus() async => domainStatus;

  @override
  Future<MediaPermissionStatus> requestAccess() async => domainStatus;

  @override
  Future<void> presentLimitedSelection() async {}

  @override
  Future<void> openAppSettings() async {}

  @override
  Future<PermissionState> getPermissionState() async => rawState;

  @override
  Future<PermissionState> requestPermissions() async => rawState;

  @override
  Future<void> presentLimitedPicker() async {}

  @override
  bool isAuthorized(PermissionState state) =>
      state.isAuth && state != PermissionState.limited;

  @override
  bool isLimited(PermissionState state) => state == PermissionState.limited;
}

class FakeDualMediaLibraryService
    implements IMediaLibraryService, IScreenshotThumbnailService {
  final List<ScreenshotItem> items = [];
  final Set<String> retainOnDeleteIds = {};
  final Set<String> throwOnObtainIds = {};

  void seed(List<ScreenshotItem> list) {
    items
      ..clear()
      ..addAll(list);
  }

  @override
  Future<List<ScreenshotItem>> fetchScreenshotsPaged({
    required int page,
    required int size,
    String? customDirectoryPath,
  }) async {
    final start = page * size;
    if (start >= items.length) return const [];
    final end = (start + size) > items.length ? items.length : start + size;
    return items.sublist(start, end);
  }

  @override
  Future<int> getTotalScreenshotCount({String? customDirectoryPath}) async {
    return items.length;
  }

  @override
  Future<AssetEntity?> obtainForId(String id) async {
    if (throwOnObtainIds.contains(id)) {
      throw Exception('Simulated MediaStore lookup failure for $id');
    }
    final match = items.where((e) => e.id == id);
    if (match.isEmpty) return null;
    final item = match.first;
    return AssetEntity(
      id: item.id,
      typeInt: 1,
      width: item.width,
      height: item.height,
      createDateSecond: item.createDateTime != null
          ? item.createDateTime!.millisecondsSinceEpoch ~/ 1000
          : null,
    );
  }

  @override
  Future<List<String>> deleteWithIds(List<String> ids) async {
    final deleted = <String>[];
    for (final id in ids) {
      if (retainOnDeleteIds.contains(id)) {
        continue;
      }
      final before = items.length;
      items.removeWhere((e) => e.id == id);
      if (items.length < before) {
        deleted.add(id);
      }
    }
    return deleted;
  }

  @override
  Future<ImageProvider?> getThumbnailProvider(
    String assetId, {
    int width = 300,
    int height = 300,
  }) async {
    return null;
  }
}

ScreenshotItem _item(String id, {DateTime? date}) {
  return ScreenshotItem(
    id: id,
    title: 'Screenshot_$id.png',
    relativePath: 'Pictures/Screenshots/',
    createDateTime: date ?? DateTime(2026, 5, 10, 12, 0),
    width: 1080,
    height: 2400,
    fileSize: 102400,
  );
}

void main() {
  group('Swipe Review, Persistence, Undo & Batch Deletion Tests', () {
    late AppDatabase db;
    late FakeDualPermissionService perm;
    late FakeDualMediaLibraryService media;
    late ReconciliationService reconciliation;
    late ReviewRepository repo;

    setUp(() {
      db = AppDatabase(NativeDatabase.memory());
      perm = FakeDualPermissionService();
      media = FakeDualMediaLibraryService();
      reconciliation = ReconciliationService(
        reviewDao: db.reviewDao,
        permissionService: perm,
        mediaLibraryService: media,
      );
      repo = ReviewRepository(
        reviewDao: db.reviewDao,
        historyDao: db.historyDao,
        mediaLibraryService: media,
        reconciliationService: reconciliation,
      );
    });

    tearDown(() async {
      await db.close();
    });

    test('1. Swiping right records a kept decision', () async {
      media.seed([_item('s1'), _item('s2')]);
      final notifier = ReviewNotifier(
        reviewRepository: repo,
        permissionService: perm,
        sessionId: 'sess_1',
      );
      addTearDown(notifier.dispose);

      await notifier.initialize();
      expect(notifier.state.currentItem?.id, equals('s1'));

      await notifier.swipeRight();

      expect(await db.reviewDao.getReviewState('s1'), equals(ReviewState.kept));
      expect(notifier.state.keptCount, equals(1));
      expect(notifier.state.currentItem?.id, equals('s2'));
    });

    test('2. Swiping left records a pending_delete decision', () async {
      media.seed([_item('s1'), _item('s2')]);
      final notifier = ReviewNotifier(
        reviewRepository: repo,
        permissionService: perm,
        sessionId: 'sess_2',
      );
      addTearDown(notifier.dispose);

      await notifier.initialize();
      await notifier.swipeLeft();

      expect(
        await db.reviewDao.getReviewState('s1'),
        equals(ReviewState.pendingDelete),
      );
      expect(notifier.state.pendingDeleteCount, equals(1));
      expect(notifier.state.currentItem?.id, equals('s2'));
    });

    test(
        '3. Undo reverses the latest decision and never restores deleted assets',
        () async {
      media.seed([_item('s1'), _item('s2')]);
      final notifier = ReviewNotifier(
        reviewRepository: repo,
        permissionService: perm,
        sessionId: 'sess_3',
      );
      addTearDown(notifier.dispose);

      await notifier.initialize();
      await notifier.swipeLeft();
      expect(
        await db.reviewDao.getReviewState('s1'),
        equals(ReviewState.pendingDelete),
      );
      expect(notifier.state.canUndo, isTrue);

      await notifier.undoLastSwipe();
      expect(
        await db.reviewDao.getReviewState('s1'),
        equals(ReviewState.unreviewed),
      );
      expect(notifier.state.canUndo, isFalse);
      expect(notifier.state.pendingDeleteCount, equals(0));

      // Now mark s1 pendingDelete, permanently delete it, and verify undo does not restore it.
      await notifier.swipeLeft();
      final result = await repo.executeBatchDeletion(
        candidateIds: ['s1'],
        sessionId: 'sess_3',
      );
      expect(result.deletedConfirmedCount, equals(1));
      expect(await repo.undoLastAction('sess_3'), isNull);
    });

    test('4. Undo restores the correct review position and progress', () async {
      media.seed([_item('s1'), _item('s2'), _item('s3')]);
      final notifier = ReviewNotifier(
        reviewRepository: repo,
        permissionService: perm,
        sessionId: 'sess_4',
      );
      addTearDown(notifier.dispose);

      await notifier.initialize();
      expect(notifier.state.currentPosition, equals(1));
      expect(notifier.state.totalCount, equals(3));

      await notifier.swipeRight();
      expect(notifier.state.currentItem?.id, equals('s2'));
      expect(notifier.state.currentPosition, equals(2));
      expect(notifier.state.reviewedCount, equals(1));

      await notifier.undoLastSwipe();
      expect(notifier.state.currentItem?.id, equals('s1'));
      expect(notifier.state.currentPosition, equals(1));
      expect(notifier.state.reviewedCount, equals(0));
    });

    test('5. Decisions persist after state recreation', () async {
      media.seed([
        _item('s1', date: DateTime(2026, 5, 10, 12)),
        _item('s2', date: DateTime(2026, 5, 10, 11)),
        _item('s3', date: DateTime(2026, 5, 10, 10)),
      ]);

      final firstNotifier = ReviewNotifier(
        reviewRepository: repo,
        permissionService: perm,
        sessionId: 'sess_5a',
      );
      await firstNotifier.initialize();
      await firstNotifier.swipeRight(); // s1 -> kept
      await firstNotifier.swipeLeft(); // s2 -> pendingDelete
      firstNotifier.dispose();

      // Recreate notifier against the same Drift database.
      final secondNotifier = ReviewNotifier(
        reviewRepository: repo,
        permissionService: perm,
        sessionId: 'sess_5b',
      );
      addTearDown(secondNotifier.dispose);

      await secondNotifier.initialize();
      expect(secondNotifier.state.phase, equals(ReviewPhase.reviewing));
      expect(secondNotifier.state.currentItem?.id, equals('s3'));
      expect(secondNotifier.state.keptCount, equals(1));
      expect(secondNotifier.state.pendingDeleteCount, equals(1));
      expect(secondNotifier.state.reviewedCount, equals(2));
      expect(secondNotifier.state.currentPosition, equals(3));
    });

    test('6. Restoring a pending-deletion screenshot works', () async {
      media.seed([_item('s1'), _item('s2')]);
      await repo.reviewScreenshot(
        assetId: 's1',
        newState: ReviewState.pendingDelete,
        sessionId: 'sess_6',
      );
      await repo.reviewScreenshot(
        assetId: 's2',
        newState: ReviewState.pendingDelete,
        sessionId: 'sess_6',
      );

      final deletionNotifier = DeletionReviewNotifier(
        reviewRepository: repo,
        sessionId: 'sess_6',
      );
      addTearDown(deletionNotifier.dispose);

      await deletionNotifier.loadPendingDeletions();
      expect(deletionNotifier.state.items.length, equals(2));

      await deletionNotifier.restoreToKept('s1');
      expect(deletionNotifier.state.items.map((e) => e.id), equals(['s2']));
      expect(await db.reviewDao.getReviewState('s1'), equals(ReviewState.kept));
      expect(deletionNotifier.state.keptCount, equals(1));
    });

    testWidgets('7. Batch deletion requires explicit confirmation',
        (WidgetTester tester) async {
      media.seed([_item('s1'), _item('s2')]);
      await repo.reviewScreenshot(
        assetId: 's1',
        newState: ReviewState.pendingDelete,
        sessionId: 'sess_7',
      );
      await repo.reviewScreenshot(
        assetId: 's2',
        newState: ReviewState.pendingDelete,
        sessionId: 'sess_7',
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            reviewRepositoryProvider.overrideWithValue(repo),
            thumbnailServiceProvider.overrideWithValue(media),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const DeletionReviewScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Delete All (2)'), findsOneWidget);
      await tester.tap(find.text('Delete All (2)'));
      await tester.pumpAndSettle();

      expect(find.text('Delete 2 screenshots?'), findsOneWidget);
      expect(find.text('Cancel'), findsOneWidget);
      expect(find.text('Delete'), findsOneWidget);

      // Tapping Cancel leaves both items intact and un-deleted.
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(media.items.length, equals(2));
      expect(
        await db.reviewDao.getReviewState('s1'),
        equals(ReviewState.pendingDelete),
      );
    });

    test('8. Successful deletion is recorded correctly', () async {
      media.seed([_item('s1'), _item('s2')]);
      await repo.reviewScreenshot(
        assetId: 's1',
        newState: ReviewState.pendingDelete,
        sessionId: 'sess_8',
      );

      final deletionNotifier = DeletionReviewNotifier(
        reviewRepository: repo,
        sessionId: 'sess_8',
      );
      addTearDown(deletionNotifier.dispose);

      await deletionNotifier.loadPendingDeletions();
      final result = await deletionNotifier.executeBatchDeletion();

      expect(result, isNotNull);
      expect(result!.deletedConfirmedCount, equals(1));
      expect(result.totalUnresolved, equals(0));
      expect(
        await db.reviewDao.getReviewState('s1'),
        equals(ReviewState.deletedConfirmed),
      );
    });

    test('9. Partial deletion failures are handled correctly', () async {
      media.seed([_item('ok1'), _item('retained1')]);
      media.retainOnDeleteIds.add('retained1');

      await repo.reviewScreenshot(
        assetId: 'ok1',
        newState: ReviewState.pendingDelete,
        sessionId: 'sess_9',
      );
      await repo.reviewScreenshot(
        assetId: 'retained1',
        newState: ReviewState.pendingDelete,
        sessionId: 'sess_9',
      );

      final result = await repo.executeBatchDeletion(
        candidateIds: ['ok1', 'retained1'],
        sessionId: 'sess_9',
      );

      expect(result.deletedConfirmedCount, equals(1));
      expect(result.unresolvedRetainedCount, equals(1));
      expect(
        await db.reviewDao.getReviewState('ok1'),
        equals(ReviewState.deletedConfirmed),
      );
      expect(
        await db.reviewDao.getReviewState('retained1'),
        equals(ReviewState.unresolvedRetained),
      );
    });

    test('10. Unresolved deletion outcomes remain unresolved', () async {
      media.seed([_item('inc1'), _item('inacc1')]);
      media.throwOnObtainIds.add('inc1');

      await repo.reviewScreenshot(
        assetId: 'inc1',
        newState: ReviewState.pendingDelete,
        sessionId: 'sess_10',
      );
      await repo.reviewScreenshot(
        assetId: 'inacc1',
        newState: ReviewState.pendingDelete,
        sessionId: 'sess_10',
      );

      // Simulate limited access so post-deletion null cannot be confirmed deleted.
      perm.rawState = PermissionState.limited;
      perm.domainStatus = MediaPermissionStatus.limitedAccess;

      final result = await repo.executeBatchDeletion(
        candidateIds: ['inc1', 'inacc1'],
        sessionId: 'sess_10',
      );

      expect(result.deletedConfirmedCount, equals(0));
      expect(result.unresolvedInconclusiveCount, equals(1));
      expect(result.unresolvedInaccessibleCount, equals(1));
      expect(
        await db.reviewDao.getReviewState('inc1'),
        equals(ReviewState.unresolvedInconclusive),
      );
      expect(
        await db.reviewDao.getReviewState('inacc1'),
        equals(ReviewState.unresolvedInaccessible),
      );
    });

    test(
        '11. Restoring in Deletion Review updates progress counts and review queue consistently',
        () async {
      media.seed([_item('s1'), _item('s2'), _item('s3')]);
      final reviewNotifier = ReviewNotifier(
        reviewRepository: repo,
        permissionService: perm,
        sessionId: 'sess_11',
      );
      addTearDown(reviewNotifier.dispose);

      await reviewNotifier.initialize();
      expect(reviewNotifier.state.totalCount, equals(3));
      expect(reviewNotifier.state.reviewedCount, equals(0));
      expect(reviewNotifier.state.currentPosition, equals(1)); // 1 of 3

      // User swipes left on s1 (pendingDelete)
      await reviewNotifier.swipeLeft();
      expect(reviewNotifier.state.reviewedCount, equals(1));
      expect(reviewNotifier.state.pendingDeleteCount, equals(1));
      expect(reviewNotifier.state.keptCount, equals(0));
      expect(reviewNotifier.state.currentPosition, equals(2)); // 2 of 3
      expect(reviewNotifier.state.currentItem?.id, equals('s2'));

      // Open Deletion Review screen and restore s1 to kept
      final deletionNotifier = DeletionReviewNotifier(
        reviewRepository: repo,
        sessionId: 'sess_11',
      );
      addTearDown(deletionNotifier.dispose);

      await deletionNotifier.loadPendingDeletions();
      expect(deletionNotifier.state.items.length, equals(1));
      await deletionNotifier.restoreToKept('s1');
      expect(deletionNotifier.state.items, isEmpty);
      expect(deletionNotifier.state.keptCount, equals(1));

      // Return to Review screen: syncAfterDeletionScreen is triggered
      await reviewNotifier.syncAfterDeletionScreen(clearedUndo: true);

      // Verify counts and queue accuracy:
      // - keptCount updated to 1
      // - pendingDeleteCount updated to 0
      // - canUndo cleared
      // - current position remains valid at s2 (position 2 of 3)
      // - s1 is NOT re-inserted into the active review queue
      expect(reviewNotifier.state.keptCount, equals(1));
      expect(reviewNotifier.state.pendingDeleteCount, equals(0));
      expect(reviewNotifier.state.canUndo, isFalse);
      expect(reviewNotifier.state.reviewedCount,
          equals(1)); // 1 total reviewed (s1 kept)
      expect(reviewNotifier.state.currentPosition,
          equals(2)); // currently on s2 (2 of 3)
      expect(reviewNotifier.state.currentItem?.id, equals('s2'));
      expect(
        reviewNotifier.state.queue.map((e) => e.id),
        equals(['s2', 's3']),
      );
    });
  });
}

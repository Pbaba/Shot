import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/models/media_permission_status.dart';
import '../../../domain/models/review_state.dart';
import '../../../domain/models/screenshot_item.dart';
import '../../../domain/repositories/i_review_repository.dart';
import '../../../services/permission_service.dart';
import '../state/review_session_state.dart';

/// Coordinates the single-card swipe review workflow, persistent decisions,
/// one-step undo, and pagination.
class ReviewNotifier extends StateNotifier<ReviewSessionState> {
  final IReviewRepository? _directReviewRepository;
  final IReviewRepository Function()? _reviewRepositoryBuilder;
  final IMediaPermissionService _permissionService;
  final int pageSize;
  final String sessionId;

  IReviewRepository get _reviewRepository =>
      _directReviewRepository ?? _reviewRepositoryBuilder!();

  final Set<String> _seenIds = <String>{};
  ScreenshotItem? _lastSwipedItem;
  ReviewState? _lastSwipedNewState;
  bool _isRefreshing = false;
  bool _isMutating = false;

  ReviewNotifier({
    IReviewRepository? reviewRepository,
    IReviewRepository Function()? reviewRepositoryBuilder,
    required IMediaPermissionService permissionService,
    this.pageSize = 30,
    String? sessionId,
  })  : assert(reviewRepository != null || reviewRepositoryBuilder != null),
        _directReviewRepository = reviewRepository,
        _reviewRepositoryBuilder = reviewRepositoryBuilder,
        _permissionService = permissionService,
        sessionId =
            sessionId ?? DateTime.now().millisecondsSinceEpoch.toString(),
        super(const ReviewSessionState());

  Future<void> initialize() async {
    if (state.phase != ReviewPhase.initial) return;
    await _loadInitial();
  }

  Future<void> requestPermission() async {
    state = state.copyWith(
      phase: ReviewPhase.loading,
      clearErrorMessage: true,
    );

    try {
      final perm = await _permissionService.requestAccess();
      if (!perm.hasAccess) {
        state = state.copyWith(
          phase: ReviewPhase.permissionDenied,
          permissionStatus: perm,
          queue: const [],
          totalCount: 0,
          reviewedCount: 0,
          hasMore: false,
        );
        return;
      }
      await _loadWithPermission(perm);
    } catch (e) {
      state = state.copyWith(
        phase: ReviewPhase.error,
        errorMessage: 'Unable to request photo library permission: $e',
      );
    }
  }

  Future<void> openSettings() async {
    try {
      await _permissionService.openAppSettings();
    } catch (_) {}
  }

  Future<void> presentLimitedPicker() async {
    try {
      await _permissionService.presentLimitedSelection();
      await refresh();
    } catch (e) {
      state = state.copyWith(
        phase: ReviewPhase.error,
        errorMessage: 'Unable to update selected screenshots: $e',
      );
    }
  }

  Future<void> refresh() async {
    if (_isRefreshing) return;
    _isRefreshing = true;
    try {
      await _loadInitial();
    } finally {
      _isRefreshing = false;
    }
  }

  Future<void> onAppResumed() async {
    try {
      final currentPerm = await _permissionService.checkStatus();
      if (currentPerm != state.permissionStatus) {
        if (currentPerm.hasAccess) {
          await _loadInitial();
        } else {
          _seenIds.clear();
          _clearUndoBuffer();
          state = state.copyWith(
            phase: ReviewPhase.permissionDenied,
            permissionStatus: currentPerm,
            queue: const [],
            totalCount: 0,
            reviewedCount: 0,
            canUndo: false,
            hasMore: false,
          );
        }
      }
    } catch (_) {}
  }

  /// Swipe right: marks the current screenshot as kept.
  Future<void> swipeRight() => _recordSwipe(ReviewState.kept);

  /// Swipe left: marks the current screenshot for deletion.
  Future<void> swipeLeft() => _recordSwipe(ReviewState.pendingDelete);

  Future<void> _recordSwipe(ReviewState decision) async {
    if (_isMutating) return;
    final current = state.currentItem;
    if (current == null) return;

    _isMutating = true;
    try {
      await _reviewRepository.reviewScreenshot(
        assetId: current.id,
        newState: decision,
        sessionId: sessionId,
      );

      _lastSwipedItem = current;
      _lastSwipedNewState = decision;

      final remaining = state.queue.sublist(1);
      final newReviewed = state.reviewedCount + 1;
      final newKept =
          decision == ReviewState.kept ? state.keptCount + 1 : state.keptCount;
      final newPending = decision == ReviewState.pendingDelete
          ? state.pendingDeleteCount + 1
          : state.pendingDeleteCount;

      state = state.copyWith(
        queue: remaining,
        reviewedCount: newReviewed,
        keptCount: newKept,
        pendingDeleteCount: newPending,
        canUndo: true,
        phase: (remaining.isEmpty && !state.hasMore)
            ? ReviewPhase.completed
            : ReviewPhase.reviewing,
      );

      if (remaining.length <= 5 && state.hasMore) {
        await _loadMorePagesUntilNonEmpty();
      }
    } catch (e) {
      state = state.copyWith(
        phase: ReviewPhase.error,
        errorMessage: 'Failed to save review decision: $e',
      );
    } finally {
      _isMutating = false;
    }
  }

  /// One-step undo: reverses the most recent swipe decision.
  Future<void> undoLastSwipe() async {
    if (_isMutating || !state.canUndo || _lastSwipedItem == null) return;

    _isMutating = true;
    try {
      final restored = await _reviewRepository.undoLastAction(sessionId);
      final prevDecision = _lastSwipedNewState;
      final fallbackItem = _lastSwipedItem!;
      _clearUndoBuffer();

      if (restored == null) {
        // Asset was permanently deleted or is no longer accessible; do not restore.
        state = state.copyWith(canUndo: false);
        return;
      }

      final restoredItem = fallbackItem.copyWith(
        reviewState: restored.reviewState,
      );

      final updatedQueue = [restoredItem, ...state.queue];
      final newReviewed = state.reviewedCount > 0 ? state.reviewedCount - 1 : 0;
      final newKept = prevDecision == ReviewState.kept && state.keptCount > 0
          ? state.keptCount - 1
          : state.keptCount;
      final newPending = prevDecision == ReviewState.pendingDelete &&
              state.pendingDeleteCount > 0
          ? state.pendingDeleteCount - 1
          : state.pendingDeleteCount;

      state = state.copyWith(
        phase: ReviewPhase.reviewing,
        queue: updatedQueue,
        reviewedCount: newReviewed,
        keptCount: newKept,
        pendingDeleteCount: newPending,
        canUndo: false,
      );
    } catch (e) {
      state = state.copyWith(
        phase: ReviewPhase.error,
        errorMessage: 'Failed to undo last decision: $e',
      );
    } finally {
      _isMutating = false;
    }
  }

  /// Refreshes kept/pending counts and recalculates reviewed progress after returning from deletion review.
  Future<void> syncAfterDeletionScreen({bool clearedUndo = false}) async {
    if (clearedUndo) {
      _clearUndoBuffer();
    }
    try {
      final total = await _reviewRepository.getTotalScreenshotCount();
      final kept = await _reviewRepository.getKeptCount();
      final pending = await _reviewRepository.getPendingDeleteCount();

      // Ensure screenshots that were reviewed/mutated elsewhere (e.g. kept in Deletion Review)
      // are removed from the active unreviewed queue without resetting or duplicating.
      final filteredQueue = state.queue.where((item) {
        return item.reviewState == ReviewState.unreviewed;
      }).toList();

      // Recalculate reviewedCount consistently: total count minus currently remaining unreviewed items
      // (accounting for queue length and un-fetched items).
      // If the entire library has been reviewed, reviewedCount equals total.
      final int newReviewedCount;
      if (filteredQueue.isEmpty && !state.hasMore) {
        newReviewedCount = total;
      } else {
        // If we still have an active queue or more pages, keep reviewedCount consistent
        // with the user's position while ensuring reviewedCount + remaining <= total.
        final calculatedReviewed = kept + pending;
        newReviewedCount = calculatedReviewed <= total
            ? calculatedReviewed
            : state.reviewedCount;
      }

      final newPhase = (filteredQueue.isEmpty && !state.hasMore && total > 0)
          ? ReviewPhase.completed
          : state.phase;

      state = state.copyWith(
        phase: newPhase,
        totalCount: total,
        queue: filteredQueue,
        reviewedCount: newReviewedCount,
        keptCount: kept,
        pendingDeleteCount: pending,
        canUndo: clearedUndo ? false : state.canUndo,
      );

      // If filtering emptied the remaining queue and more items exist, load next page.
      if (filteredQueue.length <= 5 && state.hasMore) {
        await _loadMorePagesUntilNonEmpty();
      }
    } catch (_) {}
  }

  void _clearUndoBuffer() {
    _lastSwipedItem = null;
    _lastSwipedNewState = null;
  }

  Future<void> _loadInitial() async {
    state = state.copyWith(
      phase: ReviewPhase.loading,
      clearErrorMessage: true,
    );

    try {
      final perm = await _permissionService.checkStatus();
      if (!perm.hasAccess) {
        _seenIds.clear();
        _clearUndoBuffer();
        state = state.copyWith(
          phase: ReviewPhase.permissionDenied,
          permissionStatus: perm,
          queue: const [],
          totalCount: 0,
          reviewedCount: 0,
          canUndo: false,
          hasMore: false,
        );
        return;
      }

      await _loadWithPermission(perm);
    } catch (e) {
      state = state.copyWith(
        phase: ReviewPhase.error,
        errorMessage: 'Failed to load screenshots: $e',
      );
    }
  }

  Future<void> _loadWithPermission(MediaPermissionStatus perm) async {
    _seenIds.clear();
    _clearUndoBuffer();

    final totalCount = await _reviewRepository.getTotalScreenshotCount();
    final keptCount = await _reviewRepository.getKeptCount();
    final pendingDeleteCount = await _reviewRepository.getPendingDeleteCount();

    if (totalCount == 0) {
      state = state.copyWith(
        phase: ReviewPhase.empty,
        permissionStatus: perm,
        queue: const [],
        totalCount: 0,
        reviewedCount: 0,
        keptCount: keptCount,
        pendingDeleteCount: pendingDeleteCount,
        canUndo: false,
        hasMore: false,
        currentPage: 0,
      );
      return;
    }

    final unreviewed = <ScreenshotItem>[];
    int page = 0;
    bool hasMore = true;
    int loadedCount = 0;
    int alreadyReviewedInLoadedPages = 0;

    // Fetch pages until we have unreviewed items or exhaust the library.
    while (unreviewed.isEmpty && hasMore) {
      final raw = await _reviewRepository.loadScreenshotsPaged(
        page: page,
        size: pageSize,
      );

      for (final item in raw) {
        if (item.mediaType != ScreenshotMediaType.image) continue;
        if (_seenIds.add(item.id)) {
          loadedCount++;
          if (item.reviewState == ReviewState.unreviewed) {
            unreviewed.add(item);
          } else {
            alreadyReviewedInLoadedPages++;
          }
        }
      }

      hasMore = raw.length >= pageSize && loadedCount < totalCount;
      if (unreviewed.isEmpty && hasMore) {
        page++;
      } else {
        break;
      }
    }

    unreviewed.sort(ScreenshotItem.compareNewestFirst);

    final ReviewPhase nextPhase;
    if (totalCount == 0 && unreviewed.isEmpty) {
      nextPhase = ReviewPhase.empty;
    } else if (unreviewed.isEmpty && !hasMore) {
      nextPhase = ReviewPhase.completed;
    } else {
      nextPhase = ReviewPhase.reviewing;
    }

    state = state.copyWith(
      phase: nextPhase,
      permissionStatus: perm,
      queue: unreviewed,
      totalCount: totalCount,
      reviewedCount: alreadyReviewedInLoadedPages,
      keptCount: keptCount,
      pendingDeleteCount: pendingDeleteCount,
      canUndo: false,
      hasMore: hasMore,
      currentPage: page,
      clearErrorMessage: true,
    );
  }

  Future<void> _loadMorePagesUntilNonEmpty() async {
    if (state.isLoadingMore || !state.hasMore) return;
    state = state.copyWith(isLoadingMore: true);

    try {
      int nextPage = state.currentPage + 1;
      bool hasMore = state.hasMore;
      final added = <ScreenshotItem>[];
      int extraReviewed = 0;

      while (added.isEmpty && hasMore) {
        final raw = await _reviewRepository.loadScreenshotsPaged(
          page: nextPage,
          size: pageSize,
        );
        for (final item in raw) {
          if (item.mediaType != ScreenshotMediaType.image) continue;
          if (_seenIds.add(item.id)) {
            if (item.reviewState == ReviewState.unreviewed) {
              added.add(item);
            } else {
              extraReviewed++;
            }
          }
        }
        hasMore = raw.length >= pageSize && _seenIds.length < state.totalCount;
        if (added.isEmpty && hasMore) {
          nextPage++;
        } else {
          break;
        }
      }

      final updatedQueue = List<ScreenshotItem>.from(state.queue)
        ..addAll(added);
      updatedQueue.sort(ScreenshotItem.compareNewestFirst);

      state = state.copyWith(
        queue: updatedQueue,
        reviewedCount: state.reviewedCount + extraReviewed,
        hasMore: hasMore,
        currentPage: nextPage,
        isLoadingMore: false,
        phase: (updatedQueue.isEmpty && !hasMore)
            ? ReviewPhase.completed
            : state.phase,
      );
    } catch (_) {
      state = state.copyWith(isLoadingMore: false);
    }
  }
}

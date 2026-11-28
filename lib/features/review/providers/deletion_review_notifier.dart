import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/models/reconciliation_result.dart';
import '../../../domain/models/review_state.dart';
import '../../../domain/repositories/i_review_repository.dart';
import '../state/deletion_review_state.dart';

/// Coordinates pending deletion listing, restoring items to kept, and
/// executing batch deletion via `ReconciliationService`.
class DeletionReviewNotifier extends StateNotifier<DeletionReviewState> {
  final IReviewRepository _reviewRepository;
  final String sessionId;

  DeletionReviewNotifier({
    required IReviewRepository reviewRepository,
    String? sessionId,
  })  : _reviewRepository = reviewRepository,
        sessionId =
            sessionId ?? DateTime.now().millisecondsSinceEpoch.toString(),
        super(const DeletionReviewState());

  Future<void> loadPendingDeletions() async {
    state = state.copyWith(isLoading: true, clearErrorMessage: true);
    try {
      final items = await _reviewRepository.getPendingDeletions();
      final keptCount = await _reviewRepository.getKeptCount();
      state = state.copyWith(
        isLoading: false,
        items: items,
        keptCount: keptCount,
      );
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'Failed to load pending deletions: $e',
      );
    }
  }

  /// Restores an individual pending-deletion screenshot back to `kept`.
  Future<void> restoreToKept(String assetId) async {
    try {
      await _reviewRepository.reviewScreenshot(
        assetId: assetId,
        newState: ReviewState.kept,
        sessionId: sessionId,
      );
      final updated = state.items.where((item) => item.id != assetId).toList();
      final keptCount = await _reviewRepository.getKeptCount();
      state = state.copyWith(
        items: updated,
        keptCount: keptCount,
        clearErrorMessage: true,
      );
    } catch (e) {
      state = state.copyWith(
        errorMessage: 'Failed to restore screenshot: $e',
      );
    }
  }

  /// Executes OS-level batch deletion and conservative reconciliation.
  Future<ReconciliationResult?> executeBatchDeletion() async {
    if (state.isDeleting || state.items.isEmpty) return null;

    state = state.copyWith(isDeleting: true, clearErrorMessage: true);
    try {
      final candidateIds = state.items.map((e) => e.id).toList();
      final result = await _reviewRepository.executeBatchDeletion(
        candidateIds: candidateIds,
        sessionId: sessionId,
      );

      final remaining = await _reviewRepository.getPendingDeletions();
      final keptCount = await _reviewRepository.getKeptCount();

      state = state.copyWith(
        isDeleting: false,
        items: remaining,
        keptCount: keptCount,
        lastResult: result,
      );
      return result;
    } catch (e) {
      state = state.copyWith(
        isDeleting: false,
        errorMessage: 'Batch deletion failed: $e',
      );
      return null;
    }
  }
}

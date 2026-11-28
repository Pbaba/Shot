import '../../../domain/models/reconciliation_result.dart';
import '../../../domain/models/screenshot_item.dart';

/// State for the batch deletion review screen.
class DeletionReviewState {
  final bool isLoading;
  final bool isDeleting;
  final List<ScreenshotItem> items;
  final int keptCount;
  final ReconciliationResult? lastResult;
  final String? errorMessage;

  const DeletionReviewState({
    this.isLoading = false,
    this.isDeleting = false,
    this.items = const [],
    this.keptCount = 0,
    this.lastResult,
    this.errorMessage,
  });

  DeletionReviewState copyWith({
    bool? isLoading,
    bool? isDeleting,
    List<ScreenshotItem>? items,
    int? keptCount,
    ReconciliationResult? lastResult,
    String? errorMessage,
    bool clearErrorMessage = false,
  }) {
    return DeletionReviewState(
      isLoading: isLoading ?? this.isLoading,
      isDeleting: isDeleting ?? this.isDeleting,
      items: items ?? this.items,
      keptCount: keptCount ?? this.keptCount,
      lastResult: lastResult ?? this.lastResult,
      errorMessage:
          clearErrorMessage ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

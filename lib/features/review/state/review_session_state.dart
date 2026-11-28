import '../../../domain/models/media_permission_status.dart';
import '../../../domain/models/screenshot_item.dart';

/// Lifecycle phases for the primary swipe-review screen.
enum ReviewPhase {
  initial,
  loading,
  permissionDenied,
  empty,
  reviewing,
  completed,
  error,
}

/// Immutable state for the swipe-review workflow.
class ReviewSessionState {
  final ReviewPhase phase;
  final MediaPermissionStatus permissionStatus;
  final List<ScreenshotItem> queue;
  final int totalCount;
  final int reviewedCount;
  final int keptCount;
  final int pendingDeleteCount;
  final bool canUndo;
  final bool hasMore;
  final int currentPage;
  final bool isLoadingMore;
  final String? errorMessage;

  const ReviewSessionState({
    this.phase = ReviewPhase.initial,
    this.permissionStatus = MediaPermissionStatus.notRequested,
    this.queue = const [],
    this.totalCount = 0,
    this.reviewedCount = 0,
    this.keptCount = 0,
    this.pendingDeleteCount = 0,
    this.canUndo = false,
    this.hasMore = false,
    this.currentPage = 0,
    this.isLoadingMore = false,
    this.errorMessage,
  });

  ScreenshotItem? get currentItem => queue.isNotEmpty ? queue.first : null;
  bool get isLimitedAccess => permissionStatus.isLimited;

  /// 1-based position of the current screenshot in the library (e.g., 12 of 80).
  int get currentPosition {
    if (totalCount == 0) return 0;
    final pos = reviewedCount + 1;
    return pos > totalCount ? totalCount : pos;
  }

  ReviewSessionState copyWith({
    ReviewPhase? phase,
    MediaPermissionStatus? permissionStatus,
    List<ScreenshotItem>? queue,
    int? totalCount,
    int? reviewedCount,
    int? keptCount,
    int? pendingDeleteCount,
    bool? canUndo,
    bool? hasMore,
    int? currentPage,
    bool? isLoadingMore,
    String? errorMessage,
    bool clearErrorMessage = false,
  }) {
    return ReviewSessionState(
      phase: phase ?? this.phase,
      permissionStatus: permissionStatus ?? this.permissionStatus,
      queue: queue ?? this.queue,
      totalCount: totalCount ?? this.totalCount,
      reviewedCount: reviewedCount ?? this.reviewedCount,
      keptCount: keptCount ?? this.keptCount,
      pendingDeleteCount: pendingDeleteCount ?? this.pendingDeleteCount,
      canUndo: canUndo ?? this.canUndo,
      hasMore: hasMore ?? this.hasMore,
      currentPage: currentPage ?? this.currentPage,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      errorMessage:
          clearErrorMessage ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

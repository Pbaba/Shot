import '../../../domain/models/media_permission_status.dart';
import '../../../domain/models/screenshot_item.dart';

/// Discrete lifecycle states for screenshot discovery.
enum DiscoveryStatus {
  initial,
  loading,
  loaded,
  loadingMore,
  empty,
  permissionDenied,
  limitedAccess,
  error,
}

/// Immutable state consumed by the screenshot discovery UI.
class DiscoveryState {
  final DiscoveryStatus status;
  final MediaPermissionStatus permissionStatus;
  final List<ScreenshotItem> items;
  final int currentPage;
  final bool hasMore;
  final int totalCount;
  final String? errorMessage;
  final String? paginationErrorMessage;

  const DiscoveryState({
    this.status = DiscoveryStatus.initial,
    this.permissionStatus = MediaPermissionStatus.notRequested,
    this.items = const [],
    this.currentPage = 0,
    this.hasMore = false,
    this.totalCount = 0,
    this.errorMessage,
    this.paginationErrorMessage,
  });

  bool get isLimitedAccess => permissionStatus.isLimited;
  bool get isLoadingMore => status == DiscoveryStatus.loadingMore;

  DiscoveryState copyWith({
    DiscoveryStatus? status,
    MediaPermissionStatus? permissionStatus,
    List<ScreenshotItem>? items,
    int? currentPage,
    bool? hasMore,
    int? totalCount,
    String? errorMessage,
    bool clearErrorMessage = false,
    String? paginationErrorMessage,
    bool clearPaginationError = false,
  }) {
    return DiscoveryState(
      status: status ?? this.status,
      permissionStatus: permissionStatus ?? this.permissionStatus,
      items: items ?? this.items,
      currentPage: currentPage ?? this.currentPage,
      hasMore: hasMore ?? this.hasMore,
      totalCount: totalCount ?? this.totalCount,
      errorMessage:
          clearErrorMessage ? null : (errorMessage ?? this.errorMessage),
      paginationErrorMessage: clearPaginationError
          ? null
          : (paginationErrorMessage ?? this.paginationErrorMessage),
    );
  }
}

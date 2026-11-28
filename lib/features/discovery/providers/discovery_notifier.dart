import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/models/media_permission_status.dart';
import '../../../domain/models/screenshot_item.dart';
import '../../../services/media_library_service.dart';
import '../../../services/permission_service.dart';
import '../state/discovery_state.dart';

/// Coordinates permission checks, paginated screenshot discovery, duplicate
/// prevention, newest-first sorting, and refresh without leaking media
/// framework entities to the UI.
class DiscoveryNotifier extends StateNotifier<DiscoveryState> {
  final IMediaLibraryService _mediaLibraryService;
  final IMediaPermissionService _permissionService;
  final int pageSize;

  final Set<String> _seenIds = <String>{};
  bool _isRefreshing = false;

  DiscoveryNotifier({
    required IMediaLibraryService mediaLibraryService,
    required IMediaPermissionService permissionService,
    this.pageSize = 30,
  })  : _mediaLibraryService = mediaLibraryService,
        _permissionService = permissionService,
        super(const DiscoveryState());

  /// Checks current permission without prompting and loads page 0 if allowed.
  Future<void> initialize() async {
    if (state.status != DiscoveryStatus.initial) return;
    await _loadFirstPage();
  }

  /// Explicitly requests photo library access after user interaction.
  Future<void> requestPermission() async {
    state = state.copyWith(
      status: DiscoveryStatus.loading,
      clearErrorMessage: true,
      clearPaginationError: true,
    );

    try {
      final permStatus = await _permissionService.requestAccess();
      if (!permStatus.hasAccess) {
        state = state.copyWith(
          status: DiscoveryStatus.permissionDenied,
          permissionStatus: permStatus,
          items: const [],
          hasMore: false,
          totalCount: 0,
        );
        return;
      }

      await _fetchFirstPageWithPermission(permStatus);
    } catch (e) {
      state = state.copyWith(
        status: DiscoveryStatus.error,
        errorMessage: 'Unable to request photo library permission: $e',
      );
    }
  }

  /// Opens OS settings so the user can update denied permissions.
  Future<void> openSettings() async {
    try {
      await _permissionService.openAppSettings();
    } catch (_) {
      // Ignore settings launch failures.
    }
  }

  /// Presents the OS limited-library picker and refreshes visible screenshots.
  Future<void> presentLimitedPicker() async {
    try {
      await _permissionService.presentLimitedSelection();
      await refresh();
    } catch (e) {
      state = state.copyWith(
        status: DiscoveryStatus.error,
        errorMessage: 'Unable to update selected screenshots: $e',
      );
    }
  }

  /// Re-checks permission and reloads screenshots from page 0.
  Future<void> refresh() async {
    if (_isRefreshing) return;
    _isRefreshing = true;
    try {
      await _loadFirstPage();
    } finally {
      _isRefreshing = false;
    }
  }

  /// Re-evaluates permission state when the app returns from device settings.
  Future<void> onAppResumed() async {
    try {
      final currentPerm = await _permissionService.checkStatus();
      final hadAccess = state.permissionStatus.hasAccess;

      if (currentPerm != state.permissionStatus) {
        if (currentPerm.hasAccess) {
          await _loadFirstPage();
        } else {
          _seenIds.clear();
          state = state.copyWith(
            status: DiscoveryStatus.permissionDenied,
            permissionStatus: currentPerm,
            items: const [],
            hasMore: false,
            totalCount: 0,
          );
        }
      } else if (!hadAccess && currentPerm.hasAccess) {
        await _loadFirstPage();
      }
    } catch (_) {
      // Do not overwrite existing state on transient lifecycle check errors.
    }
  }

  /// Loads the next page of screenshots, appending unique items newest-first.
  Future<void> loadNextPage() async {
    if (!state.hasMore ||
        state.isLoadingMore ||
        state.status == DiscoveryStatus.loading ||
        !state.permissionStatus.hasAccess) {
      return;
    }

    final nextPage = state.currentPage + 1;
    state = state.copyWith(
      status: DiscoveryStatus.loadingMore,
      clearPaginationError: true,
    );

    try {
      final rawPage = await _mediaLibraryService.fetchScreenshotsPaged(
        page: nextPage,
        size: pageSize,
      );

      final newItems = _filterAndDeduplicate(rawPage);
      final combined = List<ScreenshotItem>.from(state.items)
        ..addAll(newItems)
        ..sort(ScreenshotItem.compareNewestFirst);

      final hasMore = rawPage.length >= pageSize &&
          (state.totalCount <= 0 || combined.length < state.totalCount);
      final settledStatus = state.permissionStatus.isLimited
          ? DiscoveryStatus.limitedAccess
          : DiscoveryStatus.loaded;

      state = state.copyWith(
        status: settledStatus,
        items: combined,
        currentPage: nextPage,
        hasMore: hasMore,
        clearPaginationError: true,
      );
    } catch (e) {
      final settledStatus = state.permissionStatus.isLimited
          ? DiscoveryStatus.limitedAccess
          : DiscoveryStatus.loaded;

      state = state.copyWith(
        status: settledStatus,
        paginationErrorMessage: 'Failed to load more screenshots: $e',
      );
    }
  }

  Future<void> _loadFirstPage() async {
    state = state.copyWith(
      status: DiscoveryStatus.loading,
      clearErrorMessage: true,
      clearPaginationError: true,
    );

    try {
      final permStatus = await _permissionService.checkStatus();
      if (!permStatus.hasAccess) {
        _seenIds.clear();
        state = state.copyWith(
          status: DiscoveryStatus.permissionDenied,
          permissionStatus: permStatus,
          items: const [],
          currentPage: 0,
          hasMore: false,
          totalCount: 0,
        );
        return;
      }

      await _fetchFirstPageWithPermission(permStatus);
    } catch (e) {
      state = state.copyWith(
        status: DiscoveryStatus.error,
        errorMessage: 'Failed to discover screenshots: $e',
      );
    }
  }

  Future<void> _fetchFirstPageWithPermission(
    MediaPermissionStatus permStatus,
  ) async {
    _seenIds.clear();

    final rawPage = await _mediaLibraryService.fetchScreenshotsPaged(
      page: 0,
      size: pageSize,
    );
    final totalCount = await _mediaLibraryService.getTotalScreenshotCount();

    final items = _filterAndDeduplicate(rawPage)
      ..sort(ScreenshotItem.compareNewestFirst);

    final hasMore = rawPage.length >= pageSize &&
        (totalCount <= 0 || items.length < totalCount);
    final DiscoveryStatus nextStatus;
    if (items.isEmpty) {
      nextStatus = DiscoveryStatus.empty;
    } else if (permStatus.isLimited) {
      nextStatus = DiscoveryStatus.limitedAccess;
    } else {
      nextStatus = DiscoveryStatus.loaded;
    }

    state = state.copyWith(
      status: nextStatus,
      permissionStatus: permStatus,
      items: items,
      currentPage: 0,
      hasMore: hasMore,
      totalCount: totalCount,
      clearErrorMessage: true,
      clearPaginationError: true,
    );
  }

  List<ScreenshotItem> _filterAndDeduplicate(List<ScreenshotItem> raw) {
    final result = <ScreenshotItem>[];
    for (final item in raw) {
      if (item.mediaType != ScreenshotMediaType.image) continue;
      if (_seenIds.add(item.id)) {
        result.add(item);
      }
    }
    return result;
  }
}

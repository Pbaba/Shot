import 'package:flutter_test/flutter_test.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:shot/domain/models/media_permission_status.dart';
import 'package:shot/domain/models/screenshot_item.dart';
import 'package:shot/features/discovery/providers/discovery_notifier.dart';
import 'package:shot/features/discovery/state/discovery_state.dart';
import 'package:shot/services/media_library_service.dart';
import 'package:shot/services/permission_service.dart';

class FakeMediaPermissionService implements IMediaPermissionService {
  MediaPermissionStatus status = MediaPermissionStatus.fullAccess;
  MediaPermissionStatus requestResult = MediaPermissionStatus.fullAccess;
  bool shouldThrowOnCheck = false;
  bool shouldThrowOnRequest = false;
  int checkCalls = 0;
  int requestCalls = 0;
  int openSettingsCalls = 0;
  int presentLimitedCalls = 0;

  @override
  Future<MediaPermissionStatus> checkStatus() async {
    checkCalls++;
    if (shouldThrowOnCheck) {
      throw Exception('Simulated permission check failure');
    }
    return status;
  }

  @override
  Future<MediaPermissionStatus> requestAccess() async {
    requestCalls++;
    if (shouldThrowOnRequest) {
      throw Exception('Simulated permission request failure');
    }
    status = requestResult;
    return status;
  }

  @override
  Future<void> openAppSettings() async {
    openSettingsCalls++;
  }

  @override
  Future<void> presentLimitedSelection() async {
    presentLimitedCalls++;
  }
}

class FakeMediaLibraryService implements IMediaLibraryService {
  List<ScreenshotItem> library = [];
  int? totalCountOverride;
  bool throwOnFetch = false;
  final Set<int> throwOnPage = {};
  int fetchCalls = 0;

  @override
  Future<List<ScreenshotItem>> fetchScreenshotsPaged({
    required int page,
    required int size,
    String? customDirectoryPath,
  }) async {
    fetchCalls++;
    if (throwOnFetch || throwOnPage.contains(page)) {
      throw Exception('Simulated media query failure on page $page');
    }
    final start = page * size;
    if (start >= library.length) return const [];
    final end = (start + size) > library.length ? library.length : start + size;
    return library.sublist(start, end);
  }

  @override
  Future<int> getTotalScreenshotCount({String? customDirectoryPath}) async {
    return totalCountOverride ?? library.length;
  }

  @override
  Future<AssetEntity?> obtainForId(String id) async => null;

  @override
  Future<List<String>> deleteWithIds(List<String> ids) async => const [];
}

ScreenshotItem _makeScreenshot(
  String id, {
  DateTime? date,
  ScreenshotMediaType mediaType = ScreenshotMediaType.image,
}) {
  return ScreenshotItem(
    id: id,
    title: 'Screenshot_$id.png',
    relativePath: 'Pictures/Screenshots/',
    createDateTime: date,
    width: 1080,
    height: 2400,
    fileSize: 204800,
    mediaType: mediaType,
  );
}

void main() {
  group('DiscoveryNotifier Unit Tests', () {
    late FakeMediaPermissionService mockPerm;
    late FakeMediaLibraryService mockMedia;
    late DiscoveryNotifier notifier;

    setUp(() {
      mockPerm = FakeMediaPermissionService();
      mockMedia = FakeMediaLibraryService();
      notifier = DiscoveryNotifier(
        mediaLibraryService: mockMedia,
        permissionService: mockPerm,
        pageSize: 2,
      );
    });

    tearDown(() {
      notifier.dispose();
    });

    test('1. Successful discovery loads screenshots under full access',
        () async {
      mockPerm.status = MediaPermissionStatus.fullAccess;
      mockMedia.library = [
        _makeScreenshot('s1', date: DateTime(2026, 5, 10, 12, 0)),
        _makeScreenshot('s2', date: DateTime(2026, 5, 10, 11, 0)),
      ];

      await notifier.initialize();

      expect(notifier.state.status, equals(DiscoveryStatus.loaded));
      expect(notifier.state.permissionStatus,
          equals(MediaPermissionStatus.fullAccess));
      expect(
          notifier.state.items.map((e) => e.id).toList(), equals(['s1', 's2']));
      expect(notifier.state.totalCount, equals(2));
      expect(mockPerm.requestCalls, equals(0));
    });

    test('2. Empty library transitions to DiscoveryStatus.empty', () async {
      mockPerm.status = MediaPermissionStatus.fullAccess;
      mockMedia.library = const [];

      await notifier.initialize();

      expect(notifier.state.status, equals(DiscoveryStatus.empty));
      expect(notifier.state.items, isEmpty);
      expect(notifier.state.hasMore, isFalse);
      expect(notifier.state.totalCount, equals(0));
    });

    test(
        '3. Denied permission avoids auto-request and exposes request/settings flow',
        () async {
      mockPerm.status = MediaPermissionStatus.denied;
      mockMedia.library = [_makeScreenshot('s1', date: DateTime(2026, 5, 10))];

      await notifier.initialize();

      expect(notifier.state.status, equals(DiscoveryStatus.permissionDenied));
      expect(notifier.state.permissionStatus,
          equals(MediaPermissionStatus.denied));
      expect(notifier.state.items, isEmpty);
      expect(mockPerm.requestCalls, equals(0));

      // User explicitly taps Grant Access
      mockPerm.requestResult = MediaPermissionStatus.fullAccess;
      await notifier.requestPermission();

      expect(mockPerm.requestCalls, equals(1));
      expect(notifier.state.status, equals(DiscoveryStatus.loaded));
      expect(notifier.state.items.length, equals(1));
    });

    test(
        '4. Limited access transitions to limitedAccess and supports picker refresh',
        () async {
      mockPerm.status = MediaPermissionStatus.limitedAccess;
      mockMedia.library = [
        _makeScreenshot('lim1', date: DateTime(2026, 5, 10)),
      ];

      await notifier.initialize();

      expect(notifier.state.status, equals(DiscoveryStatus.limitedAccess));
      expect(notifier.state.isLimitedAccess, isTrue);
      expect(notifier.state.items.map((e) => e.id).toList(), equals(['lim1']));

      // User adds another screenshot via limited picker
      mockMedia.library = [
        _makeScreenshot('lim2', date: DateTime(2026, 5, 11)),
        _makeScreenshot('lim1', date: DateTime(2026, 5, 10)),
      ];
      await notifier.presentLimitedPicker();

      expect(mockPerm.presentLimitedCalls, equals(1));
      expect(notifier.state.items.map((e) => e.id).toList(),
          equals(['lim2', 'lim1']));
    });

    test('5. Multi-page retrieval paginates and tracks hasMore accurately',
        () async {
      mockPerm.status = MediaPermissionStatus.fullAccess;
      mockMedia.library = [
        _makeScreenshot('p1', date: DateTime(2026, 5, 10, 15)),
        _makeScreenshot('p2', date: DateTime(2026, 5, 10, 14)),
        _makeScreenshot('p3', date: DateTime(2026, 5, 10, 13)),
      ];

      await notifier.initialize();
      expect(
          notifier.state.items.map((e) => e.id).toList(), equals(['p1', 'p2']));
      expect(notifier.state.currentPage, equals(0));
      expect(notifier.state.hasMore, isTrue);

      await notifier.loadNextPage();
      expect(notifier.state.items.map((e) => e.id).toList(),
          equals(['p1', 'p2', 'p3']));
      expect(notifier.state.currentPage, equals(1));
      expect(notifier.state.hasMore, isFalse);

      // Subsequent loadNextPage is a no-op when hasMore is false
      final callsBefore = mockMedia.fetchCalls;
      await notifier.loadNextPage();
      expect(mockMedia.fetchCalls, equals(callsBefore));
    });

    test('6. Duplicate prevention filters duplicate asset IDs across pages',
        () async {
      mockPerm.status = MediaPermissionStatus.fullAccess;
      mockMedia.library = [
        _makeScreenshot('d1', date: DateTime(2026, 5, 10, 15)),
        _makeScreenshot('d2', date: DateTime(2026, 5, 10, 14)),
        // Duplicate 'd2' returned on page 1 alongside 'd3'
        _makeScreenshot('d2', date: DateTime(2026, 5, 10, 14)),
        _makeScreenshot('d3', date: DateTime(2026, 5, 10, 13)),
      ];

      await notifier.initialize();
      await notifier.loadNextPage();

      expect(notifier.state.items.map((e) => e.id).toList(),
          equals(['d1', 'd2', 'd3']));
    });

    test('7. Refresh resets pagination and reloads latest screenshots',
        () async {
      mockPerm.status = MediaPermissionStatus.fullAccess;
      mockMedia.library = [
        _makeScreenshot('r1', date: DateTime(2026, 5, 10, 15)),
        _makeScreenshot('r2', date: DateTime(2026, 5, 10, 14)),
        _makeScreenshot('r3', date: DateTime(2026, 5, 10, 13)),
      ];

      await notifier.initialize();
      await notifier.loadNextPage();
      expect(notifier.state.currentPage, equals(1));
      expect(notifier.state.items.length, equals(3));

      // Library updated with a brand new screenshot
      mockMedia.library = [
        _makeScreenshot('r_new', date: DateTime(2026, 5, 11, 10)),
        _makeScreenshot('r1', date: DateTime(2026, 5, 10, 15)),
      ];

      await notifier.refresh();
      expect(notifier.state.currentPage, equals(0));
      expect(notifier.state.items.map((e) => e.id).toList(),
          equals(['r_new', 'r1']));
      expect(notifier.state.hasMore, isFalse);
    });

    test('8. Query failures handle initial and pagination errors gracefully',
        () async {
      mockPerm.status = MediaPermissionStatus.fullAccess;
      mockMedia.throwOnFetch = true;

      await notifier.initialize();
      expect(notifier.state.status, equals(DiscoveryStatus.error));
      expect(notifier.state.errorMessage, isNotNull);

      // Recover on refresh, then fail on page 1
      mockMedia.throwOnFetch = false;
      mockMedia.throwOnPage.add(1);
      mockMedia.library = [
        _makeScreenshot('ok1', date: DateTime(2026, 5, 10, 15)),
        _makeScreenshot('ok2', date: DateTime(2026, 5, 10, 14)),
        _makeScreenshot('ok3', date: DateTime(2026, 5, 10, 13)),
      ];

      await notifier.refresh();
      expect(notifier.state.status, equals(DiscoveryStatus.loaded));
      expect(notifier.state.items.length, equals(2));

      await notifier.loadNextPage();
      // Existing items are preserved; paginationErrorMessage is populated
      expect(notifier.state.status, equals(DiscoveryStatus.loaded));
      expect(notifier.state.items.length, equals(2));
      expect(notifier.state.paginationErrorMessage, isNotNull);
    });

    test(
        '9. Missing creation dates are handled safely and placed after dated items',
        () async {
      mockPerm.status = MediaPermissionStatus.fullAccess;
      mockMedia.library = [
        _makeScreenshot('missing_date', date: null),
        _makeScreenshot('dated', date: DateTime(2026, 5, 10)),
      ];

      await notifier.initialize();

      expect(notifier.state.status, equals(DiscoveryStatus.loaded));
      expect(
        notifier.state.items.map((e) => e.id).toList(),
        equals(['dated', 'missing_date']),
      );
    });

    test('10. Newest-first sorting orders items descending by creation date',
        () async {
      mockPerm.status = MediaPermissionStatus.fullAccess;
      mockMedia.library = [
        _makeScreenshot('oldest', date: DateTime(2026, 1, 1)),
        _makeScreenshot('newest', date: DateTime(2026, 5, 20)),
      ];

      await notifier.initialize();

      expect(
        notifier.state.items.map((e) => e.id).toList(),
        equals(['newest', 'oldest']),
      );
    });
  });
}

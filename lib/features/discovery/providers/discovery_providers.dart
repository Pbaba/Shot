import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../services/media_library_service.dart';
import '../../../services/permission_service.dart';
import '../state/discovery_state.dart';
import 'discovery_notifier.dart';

final photoManagerMediaLibraryServiceProvider =
    Provider<PhotoManagerMediaLibraryService>((ref) {
  return PhotoManagerMediaLibraryService();
});

final mediaLibraryServiceProvider = Provider<IMediaLibraryService>((ref) {
  return ref.watch(photoManagerMediaLibraryServiceProvider);
});

final thumbnailServiceProvider = Provider<IScreenshotThumbnailService>((ref) {
  return ref.watch(photoManagerMediaLibraryServiceProvider);
});

final mediaPermissionServiceProvider = Provider<IMediaPermissionService>((ref) {
  return PhotoManagerPermissionService();
});

final discoveryNotifierProvider =
    StateNotifierProvider<DiscoveryNotifier, DiscoveryState>((ref) {
  return DiscoveryNotifier(
    mediaLibraryService: ref.watch(mediaLibraryServiceProvider),
    permissionService: ref.watch(mediaPermissionServiceProvider),
  );
});

import 'dart:io';

import 'package:flutter/painting.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:photo_manager_image_provider/photo_manager_image_provider.dart';

import '../domain/models/review_state.dart';
import '../domain/models/screenshot_item.dart';

abstract class IMediaLibraryService {
  Future<List<ScreenshotItem>> fetchScreenshotsPaged({
    required int page,
    required int size,
    String? customDirectoryPath,
  });

  Future<int> getTotalScreenshotCount({String? customDirectoryPath});

  Future<AssetEntity?> obtainForId(String id);

  Future<List<String>> deleteWithIds(List<String> ids);
}

/// Thumbnail provider contract so the UI can render thumbnails without
/// depending on `AssetEntity` or `photo_manager`.
abstract class IScreenshotThumbnailService {
  Future<ImageProvider?> getThumbnailProvider(
    String assetId, {
    int width = 300,
    int height = 300,
  });
}

/// Maps a `photo_manager` [AssetEntity] into a pure domain [ScreenshotItem].
ScreenshotItem screenshotItemFromAssetEntity(
  AssetEntity entity, {
  ReviewState state = ReviewState.unreviewed,
  int? fileSize,
}) {
  final createSec = entity.createDateSecond;
  final createDateTime = (createSec != null && createSec > 0)
      ? DateTime.fromMillisecondsSinceEpoch(createSec * 1000)
      : null;

  final width =
      entity.orientatedWidth > 0 ? entity.orientatedWidth : entity.width;
  final height =
      entity.orientatedHeight > 0 ? entity.orientatedHeight : entity.height;

  final mediaType = switch (entity.type) {
    AssetType.image => ScreenshotMediaType.image,
    AssetType.video => ScreenshotMediaType.video,
    _ => ScreenshotMediaType.other,
  };

  return ScreenshotItem(
    id: entity.id,
    title: entity.title,
    relativePath: entity.relativePath,
    createDateTime: createDateTime,
    width: width,
    height: height,
    fileSize: fileSize,
    mediaType: mediaType,
    reviewState: state,
  );
}

class PhotoManagerMediaLibraryService
    implements IMediaLibraryService, IScreenshotThumbnailService {
  final Map<String, AssetEntity> _entityCache = {};

  static final FilterOptionGroup _newestFirstImageFilter = FilterOptionGroup(
    orders: const [
      OrderOption(type: OrderOptionType.createDate, asc: false),
    ],
  );

  @override
  Future<AssetEntity?> obtainForId(String id) async {
    try {
      final entity = await AssetEntity.fromId(id);
      if (entity != null) {
        _entityCache[id] = entity;
      }
      return entity;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<List<String>> deleteWithIds(List<String> ids) async {
    try {
      final deleted = await PhotoManager.editor.deleteWithIds(ids);
      for (final id in deleted) {
        _entityCache.remove(id);
      }
      return deleted;
    } catch (_) {
      return [];
    }
  }

  @override
  Future<ImageProvider?> getThumbnailProvider(
    String assetId, {
    int width = 300,
    int height = 300,
  }) async {
    final entity = _entityCache[assetId] ?? await obtainForId(assetId);
    if (entity == null) return null;
    if (entity.type != AssetType.image) return null;

    return AssetEntityImageProvider(
      entity,
      isOriginal: false,
      thumbnailSize: ThumbnailSize(width, height),
    );
  }

  @override
  Future<int> getTotalScreenshotCount({String? customDirectoryPath}) async {
    final albums = await _getScreenshotAlbums(
      customDirectoryPath: customDirectoryPath,
    );
    if (albums.isEmpty) return 0;

    int total = 0;
    for (final album in albums) {
      total += await album.assetCountAsync;
    }
    return total;
  }

  @override
  Future<List<ScreenshotItem>> fetchScreenshotsPaged({
    required int page,
    required int size,
    String? customDirectoryPath,
  }) async {
    if (page < 0 || size <= 0) return [];

    final albums = await _getScreenshotAlbums(
      customDirectoryPath: customDirectoryPath,
    );
    if (albums.isEmpty) return [];

    final List<AssetEntity> entities;
    if (albums.length == 1) {
      entities = await albums.first.getAssetListPaged(page: page, size: size);
    } else {
      // If multiple screenshot collections exist (e.g. Pictures/Screenshots and
      // DCIM/Screenshots on some Android OEMs), fetch enough from each to
      // slice the merged newest-first page deterministically.
      final needed = (page + 1) * size;
      final combined = <AssetEntity>[];
      for (final album in albums) {
        final count = await album.assetCountAsync;
        if (count == 0) continue;
        final fetchSize = count < needed ? count : needed;
        final part = await album.getAssetListPaged(page: 0, size: fetchSize);
        combined.addAll(part);
      }
      combined.sort((a, b) {
        final aSec = a.createDateSecond ?? 0;
        final bSec = b.createDateSecond ?? 0;
        if (aSec != bSec) return bSec.compareTo(aSec);
        return a.id.compareTo(b.id);
      });
      final start = page * size;
      if (start >= combined.length) {
        entities = const [];
      } else {
        final end =
            (start + size) > combined.length ? combined.length : start + size;
        entities = combined.sublist(start, end);
      }
    }

    final items = <ScreenshotItem>[];
    for (final entity in entities) {
      // Exclude non-image assets (ordinary videos, audio, etc.)
      if (entity.type != AssetType.image) continue;
      _entityCache[entity.id] = entity;

      int? fileSize;
      try {
        final rawSize = await entity.fileSize;
        if (rawSize > 0) {
          fileSize = rawSize;
        }
      } catch (_) {
        fileSize = null;
      }

      items.add(screenshotItemFromAssetEntity(entity, fileSize: fileSize));
    }

    items.sort(ScreenshotItem.compareNewestFirst);
    return items;
  }

  /// Locates screenshot collections using Darwin's Screenshots smart album on
  /// iOS/macOS, or MediaStore `RELATIVE_PATH` / directory classification on Android.
  Future<List<AssetPathEntity>> _getScreenshotAlbums({
    String? customDirectoryPath,
  }) async {
    if (Platform.isIOS || Platform.isMacOS) {
      const darwinFilter = PMDarwinPathFilter(
        type: [PMDarwinAssetCollectionType.smartAlbum],
        subType: [PMDarwinAssetCollectionSubtype.smartAlbumScreenshots],
      );
      return PhotoManager.getAssetPathList(
        type: RequestType.image,
        filterOption: _newestFirstImageFilter,
        pathFilterOption: const PMPathFilter(darwin: darwinFilter),
      );
    }

    if (Platform.isAndroid) {
      final paths = await PhotoManager.getAssetPathList(
        type: RequestType.image,
        hasAll: false,
        filterOption: _newestFirstImageFilter,
      );
      if (paths.isEmpty) return const [];

      final matched = <AssetPathEntity>[];
      final normalizedCustom = _normalizeRelativePath(customDirectoryPath);

      for (final path in paths) {
        final relPath = _normalizeRelativePath(await path.relativePathAsync);
        if (relPath != null && _isAndroidScreenshotPath(relPath)) {
          matched.add(path);
          continue;
        }
        if (normalizedCustom != null && relPath == normalizedCustom) {
          matched.add(path);
        }
      }

      return matched;
    }

    return const [];
  }

  static String? _normalizeRelativePath(String? raw) {
    if (raw == null) return null;
    var normalized = raw.trim().replaceAll('\\', '/').toLowerCase();
    while (normalized.endsWith('/')) {
      normalized = normalized.substring(0, normalized.length - 1);
    }
    return normalized.isEmpty ? null : normalized;
  }

  static bool _isAndroidScreenshotPath(String normalizedPath) {
    return normalizedPath == 'pictures/screenshots' ||
        normalizedPath == 'dcim/screenshots' ||
        normalizedPath.endsWith('/screenshots');
  }
}

import 'review_state.dart';

/// Domain media type for discovered assets.
enum ScreenshotMediaType {
  image,
  video,
  other,
}

/// Clean domain entity representing a screenshot in the review pipeline.
class ScreenshotItem {
  final String id;
  final String? title;
  final String? relativePath;
  final DateTime? createDateTime;
  final int width;
  final int height;
  final int? fileSize;
  final ScreenshotMediaType mediaType;
  final ReviewState reviewState;

  const ScreenshotItem({
    required this.id,
    this.title,
    this.relativePath,
    this.createDateTime,
    required this.width,
    required this.height,
    this.fileSize,
    this.mediaType = ScreenshotMediaType.image,
    this.reviewState = ReviewState.unreviewed,
  });

  ScreenshotItem copyWith({
    String? id,
    String? title,
    String? relativePath,
    DateTime? createDateTime,
    int? width,
    int? height,
    int? fileSize,
    ScreenshotMediaType? mediaType,
    ReviewState? reviewState,
  }) {
    return ScreenshotItem(
      id: id ?? this.id,
      title: title ?? this.title,
      relativePath: relativePath ?? this.relativePath,
      createDateTime: createDateTime ?? this.createDateTime,
      width: width ?? this.width,
      height: height ?? this.height,
      fileSize: fileSize ?? this.fileSize,
      mediaType: mediaType ?? this.mediaType,
      reviewState: reviewState ?? this.reviewState,
    );
  }

  /// Sorts newest first; items with missing dates are placed after dated items.
  static int compareNewestFirst(ScreenshotItem a, ScreenshotItem b) {
    final aDate = a.createDateTime;
    final bDate = b.createDateTime;
    if (aDate != null && bDate != null) {
      final dateCmp = bDate.compareTo(aDate);
      if (dateCmp != 0) return dateCmp;
    } else if (aDate != null) {
      return -1;
    } else if (bDate != null) {
      return 1;
    }
    return a.id.compareTo(b.id);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ScreenshotItem &&
          runtimeType == other.runtimeType &&
          id == other.id;

  @override
  int get hashCode => id.hashCode;
}

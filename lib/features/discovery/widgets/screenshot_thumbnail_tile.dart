import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/colors.dart';
import '../../../app/theme/typography.dart';
import '../../../domain/models/screenshot_item.dart';
import '../providers/discovery_providers.dart';

/// Displays a single screenshot thumbnail without exposing `AssetEntity`
/// or loading full-resolution images during discovery.
class ScreenshotThumbnailTile extends ConsumerStatefulWidget {
  final ScreenshotItem item;

  const ScreenshotThumbnailTile({
    super.key,
    required this.item,
  });

  @override
  ConsumerState<ScreenshotThumbnailTile> createState() =>
      _ScreenshotThumbnailTileState();
}

class _ScreenshotThumbnailTileState
    extends ConsumerState<ScreenshotThumbnailTile> {
  Future<ImageProvider?>? _providerFuture;

  @override
  void initState() {
    super.initState();
    _loadThumbnail();
  }

  @override
  void didUpdateWidget(covariant ScreenshotThumbnailTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.item.id != widget.item.id) {
      _loadThumbnail();
    }
  }

  void _loadThumbnail() {
    final service = ref.read(thumbnailServiceProvider);
    _providerFuture = service.getThumbnailProvider(
      widget.item.id,
      width: 360,
      height: 360,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border, width: 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: FutureBuilder<ImageProvider?>(
        future: _providerFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AppColors.olive,
                ),
              ),
            );
          }

          final provider = snapshot.data;
          if (snapshot.hasError || provider == null) {
            return _ThumbnailFallback(item: widget.item);
          }

          return Stack(
            fit: StackFit.expand,
            children: [
              Image(
                image: provider,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) =>
                    _ThumbnailFallback(item: widget.item),
              ),
              if (widget.item.createDateTime != null)
                Positioned(
                  left: 6,
                  bottom: 6,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: AppColors.textPrimary.withValues(alpha: 0.68),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      _formatShortDate(widget.item.createDateTime!),
                      style: AppTypography.label.copyWith(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  String _formatShortDate(DateTime date) {
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    return '${date.year}-$month-$day';
  }
}

class _ThumbnailFallback extends StatelessWidget {
  final ScreenshotItem item;

  const _ThumbnailFallback({required this.item});

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.background,
      padding: const EdgeInsets.all(8),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(
            Icons.broken_image_outlined,
            color: AppColors.textSecondary,
            size: 24,
          ),
          const SizedBox(height: 4),
          Text(
            '${item.width}×${item.height}',
            style: AppTypography.label.copyWith(fontSize: 10),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

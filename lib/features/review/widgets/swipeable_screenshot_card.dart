import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/colors.dart';
import '../../../app/theme/typography.dart';
import '../../../domain/models/screenshot_item.dart';
import '../../discovery/providers/discovery_providers.dart';

/// Displays a single screenshot card supporting left (delete) and right (keep)
/// swipe gestures with subtle action feedback.
class SwipeableScreenshotCard extends ConsumerStatefulWidget {
  final ScreenshotItem item;
  final VoidCallback onSwipeRight;
  final VoidCallback onSwipeLeft;

  const SwipeableScreenshotCard({
    super.key,
    required this.item,
    required this.onSwipeRight,
    required this.onSwipeLeft,
  });

  @override
  ConsumerState<SwipeableScreenshotCard> createState() =>
      _SwipeableScreenshotCardState();
}

class _SwipeableScreenshotCardState
    extends ConsumerState<SwipeableScreenshotCard> {
  double _dragDx = 0;
  Future<ImageProvider?>? _providerFuture;

  static const double _swipeDistanceThreshold = 90;
  static const double _swipeVelocityThreshold = 350;

  @override
  void initState() {
    super.initState();
    _loadThumbnail();
  }

  @override
  void didUpdateWidget(covariant SwipeableScreenshotCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.item.id != widget.item.id) {
      _dragDx = 0;
      _loadThumbnail();
    }
  }

  void _loadThumbnail() {
    final service = ref.read(thumbnailServiceProvider);
    _providerFuture = service.getThumbnailProvider(
      widget.item.id,
      width: 900,
      height: 1400,
    );
  }

  void _onHorizontalDragUpdate(DragUpdateDetails details) {
    setState(() {
      _dragDx += details.delta.dx;
    });
  }

  void _onHorizontalDragEnd(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0;
    if (_dragDx > _swipeDistanceThreshold ||
        velocity > _swipeVelocityThreshold) {
      setState(() => _dragDx = 0);
      widget.onSwipeRight();
      return;
    }
    if (_dragDx < -_swipeDistanceThreshold ||
        velocity < -_swipeVelocityThreshold) {
      setState(() => _dragDx = 0);
      widget.onSwipeLeft();
      return;
    }
    setState(() => _dragDx = 0);
  }

  @override
  Widget build(BuildContext context) {
    final isKeep = _dragDx > 24;
    final isDelete = _dragDx < -24;
    final rotation = (_dragDx / 1200).clamp(-0.08, 0.08);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onHorizontalDragUpdate: _onHorizontalDragUpdate,
      onHorizontalDragEnd: _onHorizontalDragEnd,
      child: Transform.translate(
        offset: Offset(_dragDx, 0),
        child: Transform.rotate(
          angle: rotation,
          child: Container(
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isKeep
                    ? AppColors.keepGreen
                    : isDelete
                        ? AppColors.deleteRed
                        : AppColors.border,
                width: (isKeep || isDelete) ? 2 : 1,
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: Stack(
              fit: StackFit.expand,
              children: [
                _buildThumbnail(),
                if (isKeep)
                  const Positioned(
                    top: 16,
                    left: 16,
                    child: _ActionBadge(
                      label: 'KEEP',
                      textColor: AppColors.keepGreen,
                      backgroundColor: AppColors.keepTint,
                    ),
                  ),
                if (isDelete)
                  const Positioned(
                    top: 16,
                    right: 16,
                    child: _ActionBadge(
                      label: 'DELETE',
                      textColor: AppColors.deleteRed,
                      backgroundColor: AppColors.deleteTint,
                    ),
                  ),
                Positioned(
                  left: 12,
                  right: 12,
                  bottom: 12,
                  child: _MetadataBar(item: widget.item),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildThumbnail() {
    return FutureBuilder<ImageProvider?>(
      future: _providerFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(
            child: CircularProgressIndicator(color: AppColors.olive),
          );
        }

        final provider = snapshot.data;
        if (snapshot.hasError || provider == null) {
          return _UnavailableThumbnail(item: widget.item);
        }

        return Image(
          image: provider,
          fit: BoxFit.contain,
          errorBuilder: (_, __, ___) =>
              _UnavailableThumbnail(item: widget.item),
        );
      },
    );
  }
}

class _ActionBadge extends StatelessWidget {
  final String label;
  final Color textColor;
  final Color backgroundColor;

  const _ActionBadge({
    required this.label,
    required this.textColor,
    required this.backgroundColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: textColor.withValues(alpha: 0.4)),
      ),
      child: Text(
        label,
        style: AppTypography.badge.copyWith(color: textColor),
      ),
    );
  }
}

class _MetadataBar extends StatelessWidget {
  final ScreenshotItem item;

  const _MetadataBar({required this.item});

  @override
  Widget build(BuildContext context) {
    final date = item.createDateTime;
    final dateText = date != null
        ? '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}'
        : 'Date unknown';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.textPrimary.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            dateText,
            style: AppTypography.label.copyWith(color: Colors.white),
          ),
          Text(
            '${item.width}×${item.height}',
            style: AppTypography.label.copyWith(color: Colors.white70),
          ),
        ],
      ),
    );
  }
}

class _UnavailableThumbnail extends StatelessWidget {
  final ScreenshotItem item;

  const _UnavailableThumbnail({required this.item});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.image_not_supported_outlined,
            size: 40,
            color: AppColors.textSecondary,
          ),
          const SizedBox(height: 8),
          Text(
            '${item.width}×${item.height}',
            style: AppTypography.bodyMedium,
          ),
        ],
      ),
    );
  }
}

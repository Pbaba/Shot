import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/colors.dart';
import '../../../app/theme/typography.dart';
import '../../../domain/models/media_permission_status.dart';
import '../providers/review_providers.dart';
import '../state/review_session_state.dart';
import '../widgets/swipeable_screenshot_card.dart';

/// Primary swipe-review screen for Shot.
class ReviewScreen extends ConsumerStatefulWidget {
  const ReviewScreen({super.key});

  @override
  ConsumerState<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends ConsumerState<ReviewScreen>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.read(reviewNotifierProvider.notifier).initialize();
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.read(reviewNotifierProvider.notifier).onAppResumed();
    }
  }

  Future<void> _openDeletionReview() async {
    await context.pushNamed('deletions');
    if (mounted) {
      await ref
          .read(reviewNotifierProvider.notifier)
          .syncAfterDeletionScreen(clearedUndo: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(reviewNotifierProvider);
    final notifier = ref.read(reviewNotifierProvider.notifier);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Shot'),
        actions: [
          if (state.permissionStatus.hasAccess)
            IconButton(
              tooltip: 'Refresh screenshots',
              icon: const Icon(Icons.refresh_rounded),
              onPressed:
                  state.phase == ReviewPhase.loading ? null : notifier.refresh,
            ),
        ],
      ),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _HeaderBar(state: state),
            if (state.isLimitedAccess)
              _LimitedBanner(
                onManage: notifier.presentLimitedPicker,
                onSettings: notifier.openSettings,
              ),
            Expanded(child: _buildBody(context, state)),
            if (state.permissionStatus.hasAccess &&
                (state.phase == ReviewPhase.reviewing ||
                    state.phase == ReviewPhase.completed))
              _BottomControls(
                canUndo: state.canUndo,
                pendingDeleteCount: state.pendingDeleteCount,
                onUndo: notifier.undoLastSwipe,
                onOpenDeletions: _openDeletionReview,
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context, ReviewSessionState state) {
    final notifier = ref.read(reviewNotifierProvider.notifier);

    switch (state.phase) {
      case ReviewPhase.initial:
      case ReviewPhase.loading:
        return const Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(color: AppColors.olive),
              SizedBox(height: 16),
              Text(
                'Loading screenshots…',
                style: AppTypography.bodyMedium,
              ),
            ],
          ),
        );

      case ReviewPhase.permissionDenied:
        return _PermissionPrompt(
          status: state.permissionStatus,
          onRequest: notifier.requestPermission,
          onOpenSettings: notifier.openSettings,
        );

      case ReviewPhase.error:
        return _ErrorState(
          message: state.errorMessage ?? 'Unable to load screenshots.',
          onRetry: notifier.refresh,
        );

      case ReviewPhase.empty:
        return Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.photo_library_outlined,
                  size: 48,
                  color: AppColors.olive,
                ),
                const SizedBox(height: 16),
                Text(
                  state.isLimitedAccess
                      ? 'No screenshots selected'
                      : 'No screenshots found',
                  style: AppTypography.titleLarge,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  state.isLimitedAccess
                      ? 'Select screenshots in your library to start reviewing.'
                      : 'Your device screenshot library is empty.',
                  style: AppTypography.bodyMedium,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 20),
                if (state.isLimitedAccess)
                  ElevatedButton(
                    onPressed: notifier.presentLimitedPicker,
                    child: const Text('Select Screenshots'),
                  )
                else
                  OutlinedButton(
                    onPressed: notifier.refresh,
                    child: const Text('Refresh'),
                  ),
              ],
            ),
          ),
        );

      case ReviewPhase.completed:
        return Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.check_circle_outline_rounded,
                    size: 48,
                    color: AppColors.olive,
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'All caught up',
                    style: AppTypography.titleLarge,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${state.keptCount} kept · ${state.pendingDeleteCount} marked for deletion',
                    style: AppTypography.bodyMedium,
                    textAlign: TextAlign.center,
                  ),
                  if (state.pendingDeleteCount > 0) ...[
                    const SizedBox(height: 20),
                    ElevatedButton(
                      onPressed: _openDeletionReview,
                      child: Text(
                        'Review Deletions (${state.pendingDeleteCount})',
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );

      case ReviewPhase.reviewing:
        final item = state.currentItem;
        if (item == null) {
          return const Center(
            child: CircularProgressIndicator(color: AppColors.olive),
          );
        }
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
          child: Column(
            children: [
              Expanded(
                child: SwipeableScreenshotCard(
                  item: item,
                  onSwipeRight: notifier.swipeRight,
                  onSwipeLeft: notifier.swipeLeft,
                ),
              ),
              const SizedBox(height: 10),
              const Text(
                'Swipe left to delete · Swipe right to keep',
                style: AppTypography.label,
              ),
            ],
          ),
        );
    }
  }
}

class _HeaderBar extends StatelessWidget {
  final ReviewSessionState state;

  const _HeaderBar({required this.state});

  @override
  Widget build(BuildContext context) {
    final progressText = state.totalCount > 0 &&
            state.permissionStatus.hasAccess
        ? '${state.phase == ReviewPhase.completed ? state.totalCount : state.currentPosition} of ${state.totalCount}'
        : null;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          const Expanded(
            child: Text(
              'Shot - Keep what matters.',
              style: AppTypography.titleMedium,
            ),
          ),
          if (progressText != null)
            Text(
              progressText,
              style: AppTypography.label,
            ),
        ],
      ),
    );
  }
}

class _BottomControls extends StatelessWidget {
  final bool canUndo;
  final int pendingDeleteCount;
  final VoidCallback onUndo;
  final VoidCallback onOpenDeletions;

  const _BottomControls({
    required this.canUndo,
    required this.pendingDeleteCount,
    required this.onUndo,
    required this.onOpenDeletions,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      child: Row(
        children: [
          OutlinedButton.icon(
            onPressed: canUndo ? onUndo : null,
            icon: const Icon(Icons.undo_rounded, size: 18),
            label: const Text('Undo'),
          ),
          const Spacer(),
          ElevatedButton.icon(
            onPressed: pendingDeleteCount > 0 ? onOpenDeletions : null,
            style: ElevatedButton.styleFrom(
              backgroundColor: pendingDeleteCount > 0
                  ? AppColors.deleteRed
                  : AppColors.border,
              foregroundColor: Colors.white,
            ),
            icon: const Icon(Icons.delete_outline_rounded, size: 18),
            label: Text('Deletions ($pendingDeleteCount)'),
          ),
        ],
      ),
    );
  }
}

class _LimitedBanner extends StatelessWidget {
  final VoidCallback onManage;
  final VoidCallback onSettings;

  const _LimitedBanner({
    required this.onManage,
    required this.onSettings,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.olive.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          const Icon(Icons.info_outline_rounded,
              size: 18, color: AppColors.olive),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Limited access: only selected screenshots are visible.',
              style: AppTypography.bodyMedium
                  .copyWith(color: AppColors.textPrimary, fontSize: 13),
            ),
          ),
          TextButton(
            onPressed: onManage,
            child: const Text('Manage'),
          ),
          TextButton(
            onPressed: onSettings,
            child: const Text('Settings'),
          ),
        ],
      ),
    );
  }
}

class _PermissionPrompt extends StatelessWidget {
  final MediaPermissionStatus status;
  final VoidCallback onRequest;
  final VoidCallback onOpenSettings;

  const _PermissionPrompt({
    required this.status,
    required this.onRequest,
    required this.onOpenSettings,
  });

  @override
  Widget build(BuildContext context) {
    final isPermanent = status == MediaPermissionStatus.permanentlyDenied;
    final isRestricted = status == MediaPermissionStatus.restricted;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.photo_camera_back_outlined,
                  size: 44, color: AppColors.olive),
              const SizedBox(height: 16),
              Text(
                isRestricted
                    ? 'Photo Library Restricted'
                    : isPermanent
                        ? 'Permission Required in Settings'
                        : 'Access Your Screenshots',
                style: AppTypography.titleLarge,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 10),
              Text(
                isRestricted
                    ? 'Access to your photo library is restricted by device policy.'
                    : isPermanent
                        ? 'Please enable photo library access in device settings to review screenshots.'
                        : 'Shot scans your device locally so you can review and declutter screenshots.',
                style: AppTypography.bodyMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              if (isPermanent)
                ElevatedButton(
                  onPressed: onOpenSettings,
                  child: const Text('Open Settings'),
                )
              else if (!isRestricted)
                ElevatedButton(
                  onPressed: onRequest,
                  child: const Text('Grant Access'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;

  const _ErrorState({
    required this.message,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline_rounded,
                size: 44, color: AppColors.deleteRed),
            const SizedBox(height: 12),
            const Text('Something went wrong', style: AppTypography.titleLarge),
            const SizedBox(height: 8),
            Text(
              message,
              style: AppTypography.bodyMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: onRetry,
              child: const Text('Try Again'),
            ),
          ],
        ),
      ),
    );
  }
}

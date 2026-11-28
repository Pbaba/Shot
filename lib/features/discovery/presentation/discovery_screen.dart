import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/colors.dart';
import '../../../app/theme/typography.dart';
import '../../../domain/models/media_permission_status.dart';
import '../providers/discovery_providers.dart';
import '../state/discovery_state.dart';
import '../widgets/screenshot_thumbnail_tile.dart';

class DiscoveryScreen extends ConsumerStatefulWidget {
  const DiscoveryScreen({super.key});

  @override
  ConsumerState<DiscoveryScreen> createState() => _DiscoveryScreenState();
}

class _DiscoveryScreenState extends ConsumerState<DiscoveryScreen>
    with WidgetsBindingObserver {
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _scrollController.addListener(_onScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.read(discoveryNotifierProvider.notifier).initialize();
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _scrollController
      ..removeListener(_onScroll)
      ..dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.read(discoveryNotifierProvider.notifier).onAppResumed();
    }
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final threshold = _scrollController.position.maxScrollExtent - 320;
    if (_scrollController.position.pixels >= threshold) {
      ref.read(discoveryNotifierProvider.notifier).loadNextPage();
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(discoveryNotifierProvider);
    final notifier = ref.read(discoveryNotifierProvider.notifier);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Shot'),
        actions: [
          if (state.permissionStatus.hasAccess)
            IconButton(
              tooltip: 'Refresh screenshots',
              icon: const Icon(Icons.refresh_rounded),
              onPressed: state.status == DiscoveryStatus.loading
                  ? null
                  : notifier.refresh,
            ),
        ],
      ),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _PurposeHeader(state: state),
            if (state.isLimitedAccess)
              _LimitedAccessBanner(
                onManageSelection: notifier.presentLimitedPicker,
                onOpenSettings: notifier.openSettings,
              ),
            Expanded(
              child: _buildBody(context, state),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context, DiscoveryState state) {
    final notifier = ref.read(discoveryNotifierProvider.notifier);

    switch (state.status) {
      case DiscoveryStatus.initial:
      case DiscoveryStatus.loading:
        return const Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(color: AppColors.olive),
              SizedBox(height: 16),
              Text(
                'Scanning device screenshots…',
                style: AppTypography.bodyMedium,
              ),
            ],
          ),
        );

      case DiscoveryStatus.permissionDenied:
        return _PermissionView(
          status: state.permissionStatus,
          onRequestPermission: notifier.requestPermission,
          onOpenSettings: notifier.openSettings,
        );

      case DiscoveryStatus.error:
        return _ErrorView(
          message:
              state.errorMessage ?? 'Something went wrong loading screenshots.',
          onRetry: notifier.refresh,
        );

      case DiscoveryStatus.empty:
        return RefreshIndicator(
          color: AppColors.olive,
          onRefresh: notifier.refresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(24),
            children: [
              const SizedBox(height: 64),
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
                    ? 'You granted limited photo access. Select screenshots to review them in Shot.'
                    : 'Your device screenshot library is currently empty. Pull down to refresh.',
                style: AppTypography.bodyMedium,
                textAlign: TextAlign.center,
              ),
              if (state.isLimitedAccess) ...[
                const SizedBox(height: 20),
                Center(
                  child: ElevatedButton(
                    onPressed: notifier.presentLimitedPicker,
                    child: const Text('Select Screenshots'),
                  ),
                ),
              ],
            ],
          ),
        );

      case DiscoveryStatus.loaded:
      case DiscoveryStatus.loadingMore:
      case DiscoveryStatus.limitedAccess:
        return RefreshIndicator(
          color: AppColors.olive,
          onRefresh: notifier.refresh,
          child: CustomScrollView(
            controller: _scrollController,
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                sliver: SliverGrid(
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 3,
                    crossAxisSpacing: 10,
                    mainAxisSpacing: 10,
                    childAspectRatio: 0.72,
                  ),
                  delegate: SliverChildBuilderDelegate(
                    (context, index) {
                      return ScreenshotThumbnailTile(item: state.items[index]);
                    },
                    childCount: state.items.length,
                  ),
                ),
              ),
              if (state.isLoadingMore)
                const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: 20),
                    child: Center(
                      child: SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: AppColors.olive,
                        ),
                      ),
                    ),
                  ),
                ),
              if (state.paginationErrorMessage != null)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                    child: OutlinedButton.icon(
                      onPressed: notifier.loadNextPage,
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                      label: const Text('Could not load more. Tap to retry.'),
                    ),
                  ),
                ),
            ],
          ),
        );
    }
  }
}

class _PurposeHeader extends StatelessWidget {
  final DiscoveryState state;

  const _PurposeHeader({required this.state});

  @override
  Widget build(BuildContext context) {
    final countText = state.permissionStatus.hasAccess && state.items.isNotEmpty
        ? '${state.items.length}'
            '${state.totalCount > state.items.length ? ' of ${state.totalCount}' : ''}'
            ' screenshots'
        : null;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Shot - Keep what matters.',
                  style: AppTypography.titleMedium,
                ),
                const SizedBox(height: 2),
                Text(
                  'Discover and declutter your device screenshots locally.',
                  style: AppTypography.bodyMedium.copyWith(fontSize: 13),
                ),
              ],
            ),
          ),
          if (countText != null)
            Padding(
              padding: const EdgeInsets.only(left: 12),
              child: Text(
                countText,
                style: AppTypography.label,
              ),
            ),
        ],
      ),
    );
  }
}

class _LimitedAccessBanner extends StatelessWidget {
  final VoidCallback onManageSelection;
  final VoidCallback onOpenSettings;

  const _LimitedAccessBanner({
    required this.onManageSelection,
    required this.onOpenSettings,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.olive.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.info_outline_rounded,
            size: 18,
            color: AppColors.olive,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Limited access: only selected screenshots are visible.',
              style: AppTypography.bodyMedium.copyWith(
                color: AppColors.textPrimary,
                fontSize: 13,
              ),
            ),
          ),
          TextButton(
            onPressed: onManageSelection,
            style: TextButton.styleFrom(
              foregroundColor: AppColors.oliveDark,
              padding: const EdgeInsets.symmetric(horizontal: 10),
            ),
            child: const Text('Manage'),
          ),
          TextButton(
            onPressed: onOpenSettings,
            style: TextButton.styleFrom(
              foregroundColor: AppColors.textSecondary,
              padding: const EdgeInsets.symmetric(horizontal: 6),
            ),
            child: const Text('Settings'),
          ),
        ],
      ),
    );
  }
}

class _PermissionView extends StatelessWidget {
  final MediaPermissionStatus status;
  final VoidCallback onRequestPermission;
  final VoidCallback onOpenSettings;

  const _PermissionView({
    required this.status,
    required this.onRequestPermission,
    required this.onOpenSettings,
  });

  @override
  Widget build(BuildContext context) {
    final isPermanent = status == MediaPermissionStatus.permanentlyDenied;
    final isRestricted = status == MediaPermissionStatus.restricted;

    final String title;
    final String body;
    if (isRestricted) {
      title = 'Photo Library Restricted';
      body =
          'Access to your photo library is restricted by device policy or parental controls.';
    } else if (isPermanent) {
      title = 'Permission Required in Settings';
      body =
          'Shot needs photo library access to discover your screenshots. Please enable access in your device settings.';
    } else {
      title = 'Access Your Screenshots';
      body =
          'Shot scans your device locally to find screenshots so you can review and declutter them—nothing leaves your device.';
    }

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
                Icons.photo_camera_back_outlined,
                size: 44,
                color: AppColors.olive,
              ),
              const SizedBox(height: 16),
              Text(
                title,
                style: AppTypography.titleLarge,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 10),
              Text(
                body,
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
                  onPressed: onRequestPermission,
                  child: const Text('Grant Access'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;

  const _ErrorView({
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
            const Icon(
              Icons.error_outline_rounded,
              size: 44,
              color: AppColors.deleteRed,
            ),
            const SizedBox(height: 14),
            const Text(
              'Unable to Load Screenshots',
              style: AppTypography.titleLarge,
              textAlign: TextAlign.center,
            ),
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

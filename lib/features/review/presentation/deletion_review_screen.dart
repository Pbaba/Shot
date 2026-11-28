import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/colors.dart';
import '../../../app/theme/typography.dart';
import '../../discovery/widgets/screenshot_thumbnail_tile.dart';
import '../providers/review_providers.dart';
import 'completion_screen.dart';

/// Displays screenshots marked for deletion, allows restoring individual items
/// to kept, and executes confirmed batch deletion via `ReconciliationService`.
class DeletionReviewScreen extends ConsumerStatefulWidget {
  const DeletionReviewScreen({super.key});

  @override
  ConsumerState<DeletionReviewScreen> createState() =>
      _DeletionReviewScreenState();
}

class _DeletionReviewScreenState extends ConsumerState<DeletionReviewScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref
            .read(deletionReviewNotifierProvider.notifier)
            .loadPendingDeletions();
      }
    });
  }

  Future<void> _confirmAndDelete(int count) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text(
          'Delete $count ${count == 1 ? 'screenshot' : 'screenshots'}?',
          style: AppTypography.titleMedium,
        ),
        content: Text(
          'This will ask your device to permanently delete $count ${count == 1 ? 'screenshot' : 'screenshots'}.',
          style: AppTypography.bodyMedium,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.deleteRed,
              foregroundColor: Colors.white,
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    final notifier = ref.read(deletionReviewNotifierProvider.notifier);
    final result = await notifier.executeBatchDeletion();
    if (!mounted || result == null) return;

    final state = ref.read(deletionReviewNotifierProvider);
    context.goNamed(
      'completion',
      extra: CompletionArgs(
        result: result,
        keptCount: state.keptCount,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(deletionReviewNotifierProvider);
    final notifier = ref.read(deletionReviewNotifierProvider.notifier);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Deletion Review'),
      ),
      body: SafeArea(
        child: state.isLoading
            ? const Center(
                child: CircularProgressIndicator(color: AppColors.olive),
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                    child: Text(
                      '${state.items.length} ${state.items.length == 1 ? 'screenshot' : 'screenshots'} awaiting deletion',
                      style: AppTypography.bodyMedium,
                    ),
                  ),
                  if (state.errorMessage != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                      child: Text(
                        state.errorMessage!,
                        style: AppTypography.bodyMedium.copyWith(
                          color: AppColors.deleteRed,
                        ),
                      ),
                    ),
                  Expanded(
                    child: state.items.isEmpty
                        ? const Center(
                            child: Text(
                              'No screenshots awaiting deletion.',
                              style: AppTypography.bodyMedium,
                            ),
                          )
                        : GridView.builder(
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                            gridDelegate:
                                const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 3,
                              crossAxisSpacing: 10,
                              mainAxisSpacing: 10,
                              childAspectRatio: 0.68,
                            ),
                            itemCount: state.items.length,
                            itemBuilder: (context, index) {
                              final item = state.items[index];
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Expanded(
                                    child: ScreenshotThumbnailTile(item: item),
                                  ),
                                  const SizedBox(height: 4),
                                  SizedBox(
                                    height: 30,
                                    child: OutlinedButton(
                                      onPressed: state.isDeleting
                                          ? null
                                          : () =>
                                              notifier.restoreToKept(item.id),
                                      style: OutlinedButton.styleFrom(
                                        padding: EdgeInsets.zero,
                                        textStyle: AppTypography.label,
                                      ),
                                      child: const Text('Keep'),
                                    ),
                                  ),
                                ],
                              );
                            },
                          ),
                  ),
                  if (state.items.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                      child: ElevatedButton(
                        onPressed: state.isDeleting
                            ? null
                            : () => _confirmAndDelete(state.items.length),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.deleteRed,
                          foregroundColor: Colors.white,
                        ),
                        child: state.isDeleting
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : Text(
                                'Delete All (${state.items.length})',
                              ),
                      ),
                    ),
                ],
              ),
      ),
    );
  }
}

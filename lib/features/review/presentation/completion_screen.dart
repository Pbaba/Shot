import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/colors.dart';
import '../../../app/theme/typography.dart';
import '../../../domain/models/reconciliation_result.dart';

class CompletionArgs {
  final ReconciliationResult result;
  final int keptCount;

  const CompletionArgs({
    required this.result,
    required this.keptCount,
  });
}

/// Minimal post-deletion summary screen.
class CompletionScreen extends StatelessWidget {
  final CompletionArgs? args;

  const CompletionScreen({super.key, this.args});

  @override
  Widget build(BuildContext context) {
    final result = args?.result ?? ReconciliationResult.empty();
    final keptCount = args?.keptCount ?? 0;
    final couldNotDelete = result.totalUnresolved + result.alreadyMissingCount;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Summary'),
        automaticallyImplyLeading: false,
      ),
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Cleanup Complete',
                    style: AppTypography.titleLarge,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 20),
                  _SummaryRow(
                    label: 'Screenshots kept',
                    value: '$keptCount',
                    color: AppColors.keepGreen,
                  ),
                  const Divider(color: AppColors.border, height: 24),
                  _SummaryRow(
                    label: 'Successfully deleted',
                    value: '${result.deletedConfirmedCount}',
                    color: AppColors.textPrimary,
                  ),
                  const Divider(color: AppColors.border, height: 24),
                  _SummaryRow(
                    label: 'Could not be deleted',
                    value: '$couldNotDelete',
                    color: couldNotDelete > 0
                        ? AppColors.deleteRed
                        : AppColors.textSecondary,
                  ),
                  const SizedBox(height: 24),
                  ElevatedButton(
                    onPressed: () => context.goNamed('home'),
                    child: const Text('Done'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _SummaryRow({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: AppTypography.bodyLarge),
        Text(
          value,
          style: AppTypography.titleMedium.copyWith(color: color),
        ),
      ],
    );
  }
}

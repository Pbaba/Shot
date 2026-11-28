import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/providers/database_providers.dart';
import '../../discovery/providers/discovery_providers.dart';
import '../state/deletion_review_state.dart';
import '../state/review_session_state.dart';
import 'deletion_review_notifier.dart';
import 'review_notifier.dart';

final reviewSessionIdProvider = Provider<String>((ref) {
  return DateTime.now().millisecondsSinceEpoch.toString();
});

final reviewNotifierProvider =
    StateNotifierProvider<ReviewNotifier, ReviewSessionState>((ref) {
  return ReviewNotifier(
    reviewRepositoryBuilder: () => ref.read(reviewRepositoryProvider),
    permissionService: ref.watch(mediaPermissionServiceProvider),
    sessionId: ref.watch(reviewSessionIdProvider),
  );
});

final deletionReviewNotifierProvider =
    StateNotifierProvider<DeletionReviewNotifier, DeletionReviewState>((ref) {
  return DeletionReviewNotifier(
    reviewRepository: ref.watch(reviewRepositoryProvider),
    sessionId: ref.watch(reviewSessionIdProvider),
  );
});

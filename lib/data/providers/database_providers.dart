import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/repositories/i_review_repository.dart';
import '../../features/discovery/providers/discovery_providers.dart';
import '../../services/permission_service.dart';
import '../../services/reconciliation_service.dart';
import '../database/app_database.dart';
import '../database/daos/history_dao.dart';
import '../database/daos/review_dao.dart';
import '../repositories/review_repository.dart';

final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});

final reviewDaoProvider = Provider<ReviewDao>((ref) {
  return ref.watch(appDatabaseProvider).reviewDao;
});

final historyDaoProvider = Provider<HistoryDao>((ref) {
  return ref.watch(appDatabaseProvider).historyDao;
});

final ipPermissionServiceProvider = Provider<IPermissionService>((ref) {
  return ref.watch(mediaPermissionServiceProvider) as IPermissionService;
});

final reconciliationServiceProvider = Provider<ReconciliationService>((ref) {
  return ReconciliationService(
    reviewDao: ref.watch(reviewDaoProvider),
    permissionService: ref.watch(ipPermissionServiceProvider),
    mediaLibraryService: ref.watch(mediaLibraryServiceProvider),
  );
});

final reviewRepositoryProvider = Provider<IReviewRepository>((ref) {
  return ReviewRepository(
    reviewDao: ref.watch(reviewDaoProvider),
    historyDao: ref.watch(historyDaoProvider),
    mediaLibraryService: ref.watch(mediaLibraryServiceProvider),
    reconciliationService: ref.watch(reconciliationServiceProvider),
  );
});

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../features/review/presentation/completion_screen.dart';
import '../features/review/presentation/deletion_review_screen.dart';
import '../features/review/presentation/review_screen.dart';

final GlobalKey<NavigatorState> rootNavigatorKey = GlobalKey<NavigatorState>();

final GoRouter appRouter = GoRouter(
  navigatorKey: rootNavigatorKey,
  initialLocation: '/',
  routes: <RouteBase>[
    GoRoute(
      path: '/',
      name: 'home',
      builder: (BuildContext context, GoRouterState state) {
        return const ReviewScreen();
      },
      routes: <RouteBase>[
        GoRoute(
          path: 'review',
          name: 'review',
          builder: (BuildContext context, GoRouterState state) {
            return const ReviewScreen();
          },
        ),
        GoRoute(
          path: 'deletions',
          name: 'deletions',
          builder: (BuildContext context, GoRouterState state) {
            return const DeletionReviewScreen();
          },
        ),
        GoRoute(
          path: 'completion',
          name: 'completion',
          builder: (BuildContext context, GoRouterState state) {
            final args = state.extra is CompletionArgs
                ? state.extra as CompletionArgs
                : null;
            return CompletionScreen(args: args);
          },
        ),
      ],
    ),
  ],
);

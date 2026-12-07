import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../features/dashboard/screens/dashboard_screen.dart';
import '../../features/fixed_expenses/screens/fixed_expenses_screen.dart';
import '../../features/transactions/screens/transactions_screen.dart';
import 'app_routes.dart';
import 'app_shell_scaffold.dart';

/// Creates the application [GoRouter] using [StatefulShellRoute.indexedStack]
/// for the three primary navigation branches.
GoRouter createAppRouter({String initialLocation = AppRoutes.homePath}) {
  return GoRouter(
    initialLocation: initialLocation,
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return AppShellScaffold(navigationShell: navigationShell);
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.homePath,
                name: AppRoutes.homeName,
                builder: (BuildContext context, GoRouterState state) {
                  return const DashboardScreen();
                },
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.transactionsPath,
                name: AppRoutes.transactionsName,
                builder: (BuildContext context, GoRouterState state) {
                  return const TransactionsScreen();
                },
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.fixedExpensesPath,
                name: AppRoutes.fixedExpensesName,
                builder: (BuildContext context, GoRouterState state) {
                  return const FixedExpensesScreen();
                },
              ),
            ],
          ),
        ],
      ),
    ],
  );
}

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:roomsync/features/activity/presentation/activity_screen.dart';
import 'package:roomsync/features/auth/presentation/auth_controller.dart';
import 'package:roomsync/features/auth/presentation/login_screen.dart';
import 'package:roomsync/features/auth/presentation/register_screen.dart';
import 'package:roomsync/features/auth/presentation/splash_screen.dart';
import 'package:roomsync/features/bills/presentation/bills_screen.dart';
import 'package:roomsync/features/chores/presentation/chores_screen.dart';
import 'package:roomsync/features/expenses/presentation/expense_detail_screen.dart';
import 'package:roomsync/features/expenses/presentation/expense_form_screen.dart';
import 'package:roomsync/features/expenses/presentation/expenses_list_screen.dart';
import 'package:roomsync/features/households/presentation/household_detail_screen.dart';
import 'package:roomsync/features/households/presentation/households_list_screen.dart';
import 'package:roomsync/features/settings/presentation/settings_screen.dart';
import 'package:roomsync/features/settlements/presentation/balances_and_settlements_screen.dart';
import 'package:roomsync/features/shopping/presentation/shopping_list_detail_screen.dart';
import 'package:roomsync/features/shopping/presentation/shopping_lists_screen.dart';
import 'package:roomsync/features/sync/presentation/sync_status_screen.dart';

class _RouterRefreshNotifier extends ChangeNotifier {
  void refresh() => notifyListeners();
}

final appRouterProvider = Provider<GoRouter>((ref) {
  final refreshNotifier = _RouterRefreshNotifier();

  ref.listen<AuthState>(authControllerProvider, (_, _) {
    refreshNotifier.refresh();
  });
  ref.onDispose(refreshNotifier.dispose);

  final router = GoRouter(
    initialLocation: '/splash',
    refreshListenable: refreshNotifier,
    redirect: (context, state) {
      final authStatus = ref.read(authControllerProvider).status;
      final location = state.matchedLocation;

      if (authStatus == AuthStatus.unknown) {
        return location == '/splash' ? null : '/splash';
      }

      final isAuthRoute = location == '/login' || location == '/register';

      if (authStatus == AuthStatus.unauthenticated) {
        return isAuthRoute ? null : '/login';
      }

      if (location == '/splash' || isAuthRoute || location == '/') {
        return '/households';
      }

      return null;
    },
    routes: [
      GoRoute(
        path: '/splash',
        name: 'splash',
        builder: (context, state) => const SplashScreen(),
      ),
      GoRoute(
        path: '/login',
        name: 'login',
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: '/register',
        name: 'register',
        builder: (context, state) => const RegisterScreen(),
      ),
      GoRoute(
        path: '/households',
        name: 'households',
        builder: (context, state) => const HouseholdsListScreen(),
      ),
      GoRoute(
        path: '/sync',
        name: 'sync_status',
        builder: (context, state) => const SyncStatusScreen(),
      ),
      GoRoute(
        path: '/settings',
        name: 'settings',
        builder: (context, state) => const SettingsScreen(),
      ),
      GoRoute(
        path: '/households/:householdId',
        name: 'household_detail',
        builder: (context, state) {
          final householdId = state.pathParameters['householdId'] ?? '';
          return HouseholdDetailScreen(householdId: householdId);
        },
      ),
      GoRoute(
        path: '/households/:householdId/expenses',
        name: 'household_expenses',
        builder: (context, state) {
          final householdId = state.pathParameters['householdId'] ?? '';
          return ExpensesListScreen(householdId: householdId);
        },
      ),
      GoRoute(
        path: '/households/:householdId/expenses/new',
        name: 'expense_create',
        builder: (context, state) {
          final householdId = state.pathParameters['householdId'] ?? '';
          return ExpenseFormScreen(householdId: householdId);
        },
      ),
      GoRoute(
        path: '/households/:householdId/expenses/:expenseId',
        name: 'expense_detail',
        builder: (context, state) {
          final householdId = state.pathParameters['householdId'] ?? '';
          final expenseId = state.pathParameters['expenseId'] ?? '';
          return ExpenseDetailScreen(
            householdId: householdId,
            expenseId: expenseId,
          );
        },
      ),
      GoRoute(
        path: '/households/:householdId/expenses/:expenseId/edit',
        name: 'expense_edit',
        builder: (context, state) {
          final householdId = state.pathParameters['householdId'] ?? '';
          final expenseId = state.pathParameters['expenseId'] ?? '';
          return ExpenseFormScreen(
            householdId: householdId,
            expenseId: expenseId,
          );
        },
      ),
      GoRoute(
        path: '/households/:householdId/balances',
        name: 'household_balances',
        builder: (context, state) {
          final householdId = state.pathParameters['householdId'] ?? '';
          return BalancesAndSettlementsScreen(householdId: householdId);
        },
      ),
      GoRoute(
        path: '/households/:householdId/chores',
        name: 'household_chores',
        builder: (context, state) {
          final householdId = state.pathParameters['householdId'] ?? '';
          return ChoresScreen(householdId: householdId);
        },
      ),
      GoRoute(
        path: '/households/:householdId/activity',
        name: 'household_activity',
        builder: (context, state) {
          final householdId = state.pathParameters['householdId'] ?? '';
          return ActivityScreen(householdId: householdId);
        },
      ),
      GoRoute(
        path: '/households/:householdId/shopping',
        name: 'household_shopping',
        builder: (context, state) {
          final householdId = state.pathParameters['householdId'] ?? '';
          return ShoppingListsScreen(householdId: householdId);
        },
      ),
      GoRoute(
        path: '/households/:householdId/shopping/:listId',
        name: 'shopping_list_detail',
        builder: (context, state) {
          final householdId = state.pathParameters['householdId'] ?? '';
          final listId = state.pathParameters['listId'] ?? '';
          return ShoppingListDetailScreen(
            householdId: householdId,
            listId: listId,
          );
        },
      ),
      GoRoute(
        path: '/households/:householdId/bills',
        name: 'household_bills',
        builder: (context, state) {
          final householdId = state.pathParameters['householdId'] ?? '';
          return BillsScreen(householdId: householdId);
        },
      ),
    ],
  );

  ref.onDispose(router.dispose);
  return router;
});

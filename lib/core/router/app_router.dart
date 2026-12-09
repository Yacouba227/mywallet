import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/database/app_database.dart';
import '../../features/budgets/allocation_editor_screen.dart';
import '../../features/budgets/budgets_screen.dart';
import '../../features/dashboard/dashboard_screen.dart';
import '../../features/income/income_screen.dart';
import '../../features/onboarding/onboarding_screen.dart';
import '../../features/savings/goal_detail_screen.dart';
import '../../features/savings/goal_form_screen.dart';
import '../../features/savings/savings_providers.dart';
import '../../features/savings/savings_screen.dart';
import '../../features/reports/reports_screen.dart';
import '../../features/security/pin_setup_screen.dart';
import '../../features/settings/settings_screen.dart';
import '../../features/shell/main_shell.dart';
import '../../features/transactions/transaction_form_screen.dart';
import '../../features/transactions/transactions_screen.dart';

abstract final class AppRoutes {
  static const onboarding = '/onboarding';
  static const dashboard = '/';
  static const transactions = '/transactions';
  static const budgets = '/budgets';
  static const savings = '/savings';
  static const addTransaction = '/add';
  static const editTransaction = '/edit';
  static const settings = '/settings';
  static const allocation = '/allocation';
  static const income = '/income';
  static const reports = '/reports';
  static String pinSetup(PinSetupMode mode) =>
      '/security/pin?mode=${mode.name}';
  static const newGoal = '/goal/new';
  static String goal(int id) => '/goal/$id';
  static String editGoal(int id) => '/goal/$id/edit';
}

final _rootKey = GlobalKey<NavigatorState>();

GoRouter createRouter({required String initialLocation}) => GoRouter(
  navigatorKey: _rootKey,
  initialLocation: initialLocation,
  routes: [
    GoRoute(
      path: AppRoutes.onboarding,
      builder: (_, _) => const OnboardingScreen(),
    ),
    StatefulShellRoute.indexedStack(
      builder: (_, _, shell) => MainShell(navigationShell: shell),
      branches: [
        _branch(AppRoutes.dashboard, const DashboardScreen()),
        _branch(AppRoutes.transactions, const TransactionsScreen()),
        _branch(AppRoutes.budgets, const BudgetsScreen()),
        _branch(AppRoutes.savings, const SavingsScreen()),
      ],
    ),
    GoRoute(
      path: AppRoutes.addTransaction,
      parentNavigatorKey: _rootKey,
      pageBuilder: (_, state) => MaterialPage(
        fullscreenDialog: true,
        child: TransactionFormScreen(
          initialKind: state.uri.queryParameters['kind'] == 'income'
              ? TxKind.income
              : TxKind.expense,
        ),
      ),
    ),
    GoRoute(
      path: AppRoutes.editTransaction,
      parentNavigatorKey: _rootKey,
      pageBuilder: (_, state) => MaterialPage(
        fullscreenDialog: true,
        child: TransactionFormScreen(initial: state.extra as MoneyTransaction?),
      ),
    ),
    _page(AppRoutes.settings, (_) => const SettingsScreen()),
    _page(AppRoutes.allocation, (_) => const AllocationEditorScreen()),
    _page(AppRoutes.income, (_) => const IncomeScreen()),
    _page(AppRoutes.reports, (_) => const ReportsScreen()),
    _page(
      '/security/pin',
      (state) => PinSetupScreen(
        mode: PinSetupMode.values.byName(
          state.uri.queryParameters['mode'] ?? PinSetupMode.create.name,
        ),
      ),
    ),
    _page(
      AppRoutes.newGoal,
      (state) => GoalFormScreen(presetId: state.uri.queryParameters['preset']),
    ),
    _page('/goal/:id', (state) => GoalDetailScreen(goalId: _id(state))),
    _page('/goal/:id/edit', (state) => _EditGoalLoader(goalId: _id(state))),
  ],
);

int _id(GoRouterState state) => int.tryParse(state.pathParameters['id']!) ?? -1;

/// Écran plein, au-dessus de la barre de navigation.
GoRoute _page(String path, Widget Function(GoRouterState) build) => GoRoute(
  path: path,
  parentNavigatorKey: _rootKey,
  builder: (_, state) => build(state),
);

class _EditGoalLoader extends ConsumerWidget {
  const _EditGoalLoader({required this.goalId});

  final int goalId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final goal = ref.watch(goalProgressProvider(goalId)).valueOrNull?.goal;
    if (goal == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    return GoalFormScreen(goal: goal);
  }
}

StatefulShellBranch _branch(String path, Widget screen) => StatefulShellBranch(
  routes: [GoRoute(path: path, builder: (_, _) => screen)],
);

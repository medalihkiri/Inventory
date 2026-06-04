/// GoRouter configuration.
/// Authentication state determines redirect logic.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../features/auth/presentation/pages/login_page.dart';
import '../../features/dashboard/presentation/pages/dashboard_page.dart';
import '../../features/products/presentation/pages/products_page.dart';
import '../../features/stock/presentation/pages/stock_page.dart';
import '../../features/sales/presentation/pages/sales_page.dart';
import '../../features/history/presentation/pages/history_page.dart';
import '../../features/sync_status/presentation/pages/sync_status_page.dart';
import '../../features/settings/presentation/pages/settings_page.dart';
import '../../shared/widgets/app_shell.dart';
import '../security/secure_storage.dart';

// ── Route names ───────────────────────────────────────────────────
class Routes {
  static const login      = '/login';
  static const dashboard  = '/dashboard';
  static const products   = '/products';
  static const stock      = '/stock';
  static const sales      = '/sales';
  static const history    = '/history';
  static const syncStatus = '/sync';
  static const settings   = '/settings';
}

final routerProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: Routes.dashboard,
    redirect: (context, state) async {
      final hasSession = await SecureStorage.hasValidSession();
      final isOnLogin  = state.matchedLocation == Routes.login;
      if (!hasSession && !isOnLogin) return Routes.login;
      if (hasSession  && isOnLogin)  return Routes.dashboard;
      return null;
    },
    routes: [
      GoRoute(path: Routes.login, builder: (_, __) => const LoginPage()),
      ShellRoute(
        builder: (context, state, child) => AppShell(child: child),
        routes: [
          GoRoute(path: Routes.dashboard,  builder: (_, __) => const DashboardPage()),
          GoRoute(path: Routes.products,   builder: (_, __) => const ProductsPage()),
          GoRoute(path: Routes.stock,      builder: (_, __) => const StockPage()),
          GoRoute(path: Routes.sales,      builder: (_, __) => const SalesPage()),
          GoRoute(path: Routes.history,    builder: (_, __) => const HistoryPage()),
          GoRoute(path: Routes.syncStatus, builder: (_, __) => const SyncStatusPage()),
          GoRoute(path: Routes.settings,   builder: (_, __) => const SettingsPage()),
        ],
      ),
    ],
    errorBuilder: (context, state) => Scaffold(
      body: Center(child: Text('Page not found: ${state.error}')),
    ),
  );
});

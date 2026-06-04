/// Application shell with sidebar navigation.
library;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../theme/app_theme.dart';
import '../../core/router/app_router.dart';

class AppShell extends StatelessWidget {
  final Widget child;
  const AppShell({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final location = GoRouterState.of(context).matchedLocation;

    return Scaffold(
      body: Row(
        children: [
          _Sidebar(currentRoute: location),
          const VerticalDivider(width: 1),
          Expanded(child: child),
        ],
      ),
    );
  }
}

class _Sidebar extends StatelessWidget {
  final String currentRoute;
  const _Sidebar({required this.currentRoute});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 220,
      color: AppTheme.surface,
      child: Column(
        children: [
          // ── Logo ────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.all(20),
            child: Row(
              children: [
                Container(
                  width: 36, height: 36,
                  decoration: BoxDecoration(
                    color: AppTheme.primary,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(Icons.inventory_2_rounded, color: Colors.white, size: 20),
                ),
                const SizedBox(width: 12),
                const Text('Inventroy', style: TextStyle(
                  color: AppTheme.textPrimary,
                  fontWeight: FontWeight.w700,
                  fontSize: 18,
                )),
              ],
            ),
          ),

          const Divider(height: 1),
          const SizedBox(height: 8),

          // ── Nav items ────────────────────────────────────────
          _NavItem(icon: Icons.dashboard_rounded,      label: 'Dashboard',     route: Routes.dashboard,  current: currentRoute),
          _NavItem(icon: Icons.inventory_rounded,      label: 'Products',      route: Routes.products,   current: currentRoute),
          _NavItem(icon: Icons.warehouse_rounded,      label: 'Stock',         route: Routes.stock,      current: currentRoute),
          _NavItem(icon: Icons.point_of_sale_rounded,  label: 'Sales',         route: Routes.sales,      current: currentRoute),
          _NavItem(icon: Icons.history_rounded,        label: 'History',       route: Routes.history,    current: currentRoute),
          _NavItem(icon: Icons.sync_rounded,           label: 'Sync Status',   route: Routes.syncStatus, current: currentRoute),

          const Spacer(),
          const Divider(height: 1),

          _NavItem(icon: Icons.settings_rounded, label: 'Settings', route: Routes.settings, current: currentRoute),
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  final IconData icon;
  final String   label;
  final String   route;
  final String   current;

  const _NavItem({
    required this.icon,
    required this.label,
    required this.route,
    required this.current,
  });

  @override
  Widget build(BuildContext context) {
    final isActive = current == route;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      child: Material(
        color: isActive ? AppTheme.primary.withOpacity(0.15) : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () => context.go(route),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                Icon(icon,
                  size: 20,
                  color: isActive ? AppTheme.primary : AppTheme.textSecondary,
                ),
                const SizedBox(width: 12),
                Text(label,
                  style: TextStyle(
                    color:      isActive ? AppTheme.primary : AppTheme.textSecondary,
                    fontWeight: isActive ? FontWeight.w600 : FontWeight.w500,
                    fontSize: 14,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

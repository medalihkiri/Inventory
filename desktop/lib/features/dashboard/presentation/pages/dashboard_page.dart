/// Dashboard page — overview metrics, low stock alerts, sync status.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:drift/drift.dart' hide Column;
import 'package:go_router/go_router.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/providers/app_providers.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/constants/currency.dart';
import '../../../../shared/theme/app_theme.dart';

class DashboardPage extends ConsumerWidget {
  const DashboardPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final db = ref.watch(databaseProvider);

    return Scaffold(
      backgroundColor: AppTheme.background,
      body: CustomScrollView(
        slivers: [
          // ── Header ──────────────────────────────────────────
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(32, 32, 32, 24),
              child: Row(
                children: [
                  const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Dashboard', style: TextStyle(
                        color: AppTheme.textPrimary, fontSize: 28, fontWeight: FontWeight.w700,
                      )),
                      SizedBox(height: 4),
                      Text('Overview of your inventory', style: TextStyle(
                        color: AppTheme.textSecondary, fontSize: 14,
                      )),
                    ],
                  ),
                  const Spacer(),
                  // Quick actions
                  OutlinedButton.icon(
                    icon: const Icon(Icons.point_of_sale_rounded),
                    label: const Text('New Sale'),
                    onPressed: () => context.go(Routes.sales),
                  ),
                  const SizedBox(width: 12),
                  ElevatedButton.icon(
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('Add Product'),
                    onPressed: () => context.go(Routes.products),
                  ),
                ],
              ),
            ),
          ),

          // ── KPI Cards ────────────────────────────────────────
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: FutureBuilder<_DashboardData>(
                future: _loadDashboardData(db),
                builder: (context, snapshot) {
                  final data = snapshot.data;
                  return Row(
                    children: [
                      _KpiCard(
                        label: 'Total Products',
                        value: '${data?.totalProducts ?? 0}',
                        icon: Icons.inventory_rounded,
                        color: AppTheme.primary,
                      ),
                      const SizedBox(width: 16),
                      _KpiCard(
                        label: 'Low Stock Items',
                        value: '${data?.lowStockCount ?? 0}',
                        icon: Icons.warning_amber_rounded,
                        color: AppTheme.warning,
                        isAlert: (data?.lowStockCount ?? 0) > 0,
                      ),
                      const SizedBox(width: 16),
                      _KpiCard(
                        label: "Today's Sales",
                        value: TndCurrency.format(data?.todaySales ?? 0.0),
                        icon: Icons.payments_rounded,
                        color: AppTheme.success,
                      ),
                      const SizedBox(width: 16),
                      _KpiCard(
                        label: 'Pending Sync',
                        value: '${data?.pendingSync ?? 0}',
                        icon: Icons.cloud_upload_rounded,
                        color: AppTheme.info,
                      ),
                    ],
                  );
                },
              ),
            ),
          ),

          const SliverToBoxAdapter(child: SizedBox(height: 32)),

          // ── Low stock alert list ──────────────────────────────
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Low Stock Alerts', style: TextStyle(
                    color: AppTheme.textPrimary, fontSize: 18, fontWeight: FontWeight.w600,
                  )),
                  const SizedBox(height: 16),
                  _LowStockList(db: db),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<_DashboardData> _loadDashboardData(AppDatabase db) async {
    final products   = await db.select(db.products).get();
    final alive      = products.where((p) => p.deletedAt == null && p.isActive);
    final stockLevels = await db.select(db.stockLevels).get();
    final lowStock   = stockLevels.where((s) =>
        s.deletedAt == null && s.quantity <= s.lowStockThreshold);

    final today  = DateTime.now();
    final start  = DateTime(today.year, today.month, today.day).toIso8601String();
    final sales  = await (db.select(db.sales)
        ..where((s) =>
            s.createdAt.isBiggerOrEqual(Variable(start)) &
            s.status.equals('completed') &
            s.deletedAt.isNull())).get();

    final todayTotal = sales.fold(0.0, (sum, s) => sum + s.total);
    final pending    = products.where((p) => p.isDirty).length +
                       stockLevels.where((s) => s.isDirty).length;

    return _DashboardData(
      totalProducts: alive.length,
      lowStockCount: lowStock.length,
      todaySales:    todayTotal,
      pendingSync:   pending,
    );
  }
}

class _DashboardData {
  final int    totalProducts;
  final int    lowStockCount;
  final double todaySales;
  final int    pendingSync;
  const _DashboardData({
    required this.totalProducts, required this.lowStockCount,
    required this.todaySales,    required this.pendingSync,
  });
}

class _KpiCard extends StatelessWidget {
  final String   label;
  final String   value;
  final IconData icon;
  final Color    color;
  final bool     isAlert;

  const _KpiCard({
    required this.label, required this.value,
    required this.icon,  required this.color,
    this.isAlert = false,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: AppTheme.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isAlert ? color.withOpacity(0.4) : AppTheme.border,
            width: isAlert ? 1.5 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: color.withOpacity(0.15),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(icon, color: color, size: 20),
                ),
                const Spacer(),
                if (isAlert) Icon(Icons.circle, color: color, size: 8),
              ],
            ),
            const SizedBox(height: 16),
            Text(value, style: const TextStyle(
              color: AppTheme.textPrimary, fontSize: 22, fontWeight: FontWeight.w700,
            )),
            const SizedBox(height: 4),
            Text(label, style: const TextStyle(
              color: AppTheme.textSecondary, fontSize: 13,
            )),
          ],
        ),
      ),
    );
  }
}

class _LowStockList extends StatelessWidget {
  final AppDatabase db;
  const _LowStockList({required this.db});

  @override
  Widget build(BuildContext context) {
    return FutureBuilder(
      future: _load(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) return const LinearProgressIndicator();
        final items = snapshot.data!;
        if (items.isEmpty) {
          return Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: AppTheme.surface, borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppTheme.border),
            ),
            child: const Row(
              children: [
                Icon(Icons.check_circle_rounded, color: AppTheme.success),
                SizedBox(width: 12),
                Text('All products are well stocked!', style: TextStyle(color: AppTheme.textSecondary)),
              ],
            ),
          );
        }
        return Container(
          decoration: BoxDecoration(
            color: AppTheme.surface, borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppTheme.border),
          ),
          child: Column(
            children: items.map((item) => _LowStockRow(item: item)).toList(),
          ),
        );
      },
    );
  }

  Future<List<_LowStockItem>> _load() async {
    final results = await (db.select(db.stockLevels).join([
      innerJoin(db.products, db.products.id.equalsExp(db.stockLevels.productId)),
    ])
      ..where(db.stockLevels.quantity.isSmallerOrEqual(db.stockLevels.lowStockThreshold))
      ..where(db.stockLevels.deletedAt.isNull())
      ..where(db.products.deletedAt.isNull())
      ..orderBy([OrderingTerm.asc(db.stockLevels.quantity)])).get();

    return results.map((r) => _LowStockItem(
      name:      r.readTable(db.products).name,
      quantity:  r.readTable(db.stockLevels).quantity,
      threshold: r.readTable(db.stockLevels).lowStockThreshold,
    )).toList();
  }
}

class _LowStockItem {
  final String name;
  final int quantity;
  final int threshold;
  const _LowStockItem({required this.name, required this.quantity, required this.threshold});
}

class _LowStockRow extends StatelessWidget {
  final _LowStockItem item;
  const _LowStockRow({super.key, required this.item});

  @override
  Widget build(BuildContext context) {
    final isOut = item.quantity == 0;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          Icon(
            isOut ? Icons.remove_circle_rounded : Icons.warning_amber_rounded,
            color: isOut ? AppTheme.error : AppTheme.warning, size: 18,
          ),
          const SizedBox(width: 12),
          Expanded(child: Text(item.name, style: const TextStyle(color: AppTheme.textPrimary, fontSize: 14))),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: (isOut ? AppTheme.error : AppTheme.warning).withOpacity(0.15),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              isOut ? 'Out of stock' : '${item.quantity} left',
              style: TextStyle(
                color:      isOut ? AppTheme.error : AppTheme.warning,
                fontSize:   12, fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// databaseProvider is defined in core/providers/app_providers.dart

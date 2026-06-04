/// History page — unified audit log of past sales.
/// Shows completed sales, totals, and allows receipt viewing.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:drift/drift.dart' hide Column;

import '../../../../core/database/app_database.dart';
import '../../../../core/providers/app_providers.dart';
import '../../../../core/constants/currency.dart';
import '../../../../shared/theme/app_theme.dart';

class HistoryPage extends ConsumerStatefulWidget {
  const HistoryPage({super.key});

  @override
  ConsumerState<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends ConsumerState<HistoryPage> {
  String _search = '';
  DateTime? _startDate;
  DateTime? _endDate;

  @override
  Widget build(BuildContext context) {
    final db = ref.watch(databaseProvider);

    return Scaffold(
      backgroundColor: AppTheme.background,
      body: Column(
        children: [
          // ── Header & Filters ──────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(32, 32, 32, 16),
            child: Row(
              children: [
                const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Sales History', style: TextStyle(color: AppTheme.textPrimary, fontSize: 28, fontWeight: FontWeight.w700)),
                    Text('Review past transactions', style: TextStyle(color: AppTheme.textSecondary, fontSize: 14)),
                  ],
                ),
                const Spacer(),
                SizedBox(
                  width: 250,
                  child: TextField(
                    decoration: const InputDecoration(
                      hintText: 'Search by Sale ID…',
                      prefixIcon: Icon(Icons.search_rounded),
                    ),
                    onChanged: (v) => setState(() => _search = v.trim()),
                  ),
                ),
              ],
            ),
          ),

          // ── Sales List ─────────────────────────────────────────
          Expanded(
            child: FutureBuilder<List<Sale>>(
              future: _loadSales(db),
              builder: (context, snapshot) {
                if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
                
                final sales = snapshot.data!;
                if (sales.isEmpty) {
                  return const Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.history_rounded, size: 80, color: AppTheme.surfaceAlt),
                        SizedBox(height: 16),
                        Text('No transactions found', style: TextStyle(color: AppTheme.textSecondary)),
                      ],
                    ),
                  );
                }

                return ListView.separated(
                  padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
                  itemCount: sales.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 12),
                  itemBuilder: (context, index) {
                    final sale = sales[index];
                    return _SaleCard(sale: sale, db: db);
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Future<List<Sale>> _loadSales(AppDatabase db) async {
    var query = db.select(db.sales)..orderBy([(s) => OrderingTerm.desc(s.createdAt)]);
    
    // Apply soft deletes
    query.where((s) => s.deletedAt.isNull());

    if (_search.isNotEmpty) {
      query.where((s) => s.id.like('%$_search%'));
    }

    return await query.get();
  }
}

class _SaleCard extends StatefulWidget {
  final Sale sale;
  final AppDatabase db;

  const _SaleCard({required this.sale, required this.db});

  @override
  State<_SaleCard> createState() => _SaleCardState();
}

class _SaleCardState extends State<_SaleCard> {
  bool _expanded = false;
  List<SaleItem>? _items;

  Future<void> _loadItems() async {
    if (_items != null) return;
    final items = await (widget.db.select(widget.db.saleItems)
      ..where((si) => si.saleId.equals(widget.sale.id))).get();
    
    if (mounted) setState(() => _items = items);
  }

  @override
  Widget build(BuildContext context) {
    final sale = widget.sale;
    final date = DateTime.tryParse(sale.createdAt)?.toLocal() ?? DateTime.now();

    return Container(
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        children: [
          // Basic Info Row
          InkWell(
            onTap: () {
              setState(() => _expanded = !_expanded);
              if (_expanded) _loadItems();
            },
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppTheme.success.withOpacity(0.15),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.receipt_long_rounded, color: AppTheme.success, size: 24),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Sale #${sale.id.substring(0, 8).toUpperCase()}', 
                          style: const TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w600, fontSize: 16)),
                        const SizedBox(height: 4),
                        Text(_formatDate(date), style: const TextStyle(color: AppTheme.textSecondary, fontSize: 13)),
                      ],
                    ),
                  ),
                  const SizedBox(width: 16),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(TndCurrency.format(sale.total), 
                        style: const TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w700, fontSize: 18)),
                      if (sale.discount > 0)
                        Text('Discount: ${TndCurrency.format(sale.discount)}', 
                          style: const TextStyle(color: AppTheme.warning, fontSize: 12)),
                    ],
                  ),
                  const SizedBox(width: 16),
                  Icon(_expanded ? Icons.expand_less_rounded : Icons.expand_more_rounded, 
                    color: AppTheme.textSecondary),
                ],
              ),
            ),
          ),
          
          // Expanded Items Details
          if (_expanded) ...[
            const Divider(height: 1, color: AppTheme.border),
            Container(
              padding: const EdgeInsets.all(20),
              decoration: const BoxDecoration(
                color: AppTheme.surfaceAlt,
                borderRadius: BorderRadius.only(bottomLeft: Radius.circular(12), bottomRight: Radius.circular(12)),
              ),
              child: _items == null 
                  ? const Center(child: Padding(padding: EdgeInsets.all(16), child: CircularProgressIndicator()))
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text('Items Purchased', 
                          style: TextStyle(color: AppTheme.textSecondary, fontSize: 12, fontWeight: FontWeight.w600, letterSpacing: 0.5)),
                        const SizedBox(height: 12),
                        ..._items!.map((item) => Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            children: [
                              Text('${item.quantity}x', style: const TextStyle(color: AppTheme.textSecondary, fontWeight: FontWeight.w600)),
                              const SizedBox(width: 12),
                              Expanded(child: Text(item.productName, style: const TextStyle(color: AppTheme.textPrimary))),
                              Text(TndCurrency.format(item.total), style: const TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w500)),
                            ],
                          ),
                        )),
                      ],
                    ),
            ),
          ]
        ],
      ),
    );
  }

  String _formatDate(DateTime d) {
    return '${d.day.toString().padLeft(2,'0')}/${d.month.toString().padLeft(2,'0')}/${d.year} '
           '${d.hour.toString().padLeft(2,'0')}:${d.minute.toString().padLeft(2,'0')}';
  }
}

/// Stock Operations page — apply movements, view current levels.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:drift/drift.dart' hide Column;
import 'package:uuid/uuid.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/providers/app_providers.dart';
import '../../../../shared/theme/app_theme.dart';

class StockPage extends ConsumerStatefulWidget {
  const StockPage({super.key});
  @override
  ConsumerState<StockPage> createState() => _StockPageState();
}

class _StockPageState extends ConsumerState<StockPage> {
  String _selectedType = 'in';

  @override
  Widget build(BuildContext context) {
    final db = ref.watch(databaseProvider);

    return Scaffold(
      backgroundColor: AppTheme.background,
      body: Row(
        children: [
          // ── Stock movement form (left panel) ─────────────────
          Container(
            width: 320,
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: AppTheme.surface,
              border: Border(right: BorderSide(color: AppTheme.border)),
            ),
            child: _MovementForm(db: db, onApplied: () => setState(() {})),
          ),

          // ── Stock levels table (right panel) ─────────────────
          Expanded(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 28, 24, 16),
                  child: Row(
                    children: const [
                      Text('Stock Levels', style: TextStyle(color: AppTheme.textPrimary, fontSize: 22, fontWeight: FontWeight.w700)),
                      Spacer(),
                    ],
                  ),
                ),
                Expanded(
                  child: FutureBuilder(
                    future: _loadStock(db),
                    builder: (_, snap) {
                      if (!snap.hasData) return const Center(child: CircularProgressIndicator());
                      final items = snap.data!;
                      return ListView.separated(
                        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
                        itemCount: items.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (_, i) => _StockRow(item: items[i]),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<List<_StockItem>> _loadStock(AppDatabase db) async {
    final results = await (db.select(db.stockLevels).join([
      innerJoin(db.products, db.products.id.equalsExp(db.stockLevels.productId)),
    ])
      ..where(db.stockLevels.deletedAt.isNull())
      ..where(db.products.deletedAt.isNull())
      ..orderBy([OrderingTerm.asc(db.products.name)])).get();

    return results.map((r) => _StockItem(
      productName: r.readTable(db.products).name,
      barcode:     r.readTable(db.products).barcode,
      quantity:    r.readTable(db.stockLevels).quantity,
      threshold:   r.readTable(db.stockLevels).lowStockThreshold,
      location:    r.readTable(db.stockLevels).location,
    )).toList();
  }
}

class _StockItem {
  final String  productName;
  final String? barcode;
  final int     quantity;
  final int     threshold;
  final String  location;
  const _StockItem({required this.productName, this.barcode, required this.quantity, required this.threshold, required this.location});
}

class _StockRow extends StatelessWidget {
  final _StockItem item;
  const _StockRow({super.key, required this.item});

  @override
  Widget build(BuildContext context) {
    final isLow = item.quantity <= item.threshold;
    final isOut = item.quantity == 0;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: isOut ? AppTheme.error.withOpacity(0.3) : isLow ? AppTheme.warning.withOpacity(0.3) : AppTheme.border),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(item.productName, style: const TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w500)),
              if (item.barcode != null) Text(item.barcode!, style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12)),
            ]),
          ),
          Text(item.location, style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12)),
          const SizedBox(width: 16),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: (isOut ? AppTheme.error : isLow ? AppTheme.warning : AppTheme.success).withOpacity(0.15),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text('${item.quantity} units',
              style: TextStyle(
                color: isOut ? AppTheme.error : isLow ? AppTheme.warning : AppTheme.success,
                fontWeight: FontWeight.w600, fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MovementForm extends StatefulWidget {
  final AppDatabase db;
  final VoidCallback onApplied;
  const _MovementForm({required this.db, required this.onApplied});

  @override
  State<_MovementForm> createState() => _MovementFormState();
}

class _MovementFormState extends State<_MovementForm> {
  final _form       = GlobalKey<FormState>();
  final _barcodeCtrl = TextEditingController();
  final _qtyCtrl    = TextEditingController(text: '1');
  final _noteCtrl   = TextEditingController();
  String  _type     = 'in';
  String? _error;
  bool    _saving   = false;

  @override
  Widget build(BuildContext context) {
    return Form(
      key: _form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Apply Movement', style: TextStyle(color: AppTheme.textPrimary, fontSize: 18, fontWeight: FontWeight.w600)),
          const SizedBox(height: 24),
          const Text('Movement Type', style: TextStyle(color: AppTheme.textSecondary, fontSize: 12)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, children: ['in', 'out', 'adjust', 'return'].map((t) {
            final color = t == 'in' ? AppTheme.success : t == 'out' || t == 'adjust' ? AppTheme.warning : AppTheme.info;
            return ChoiceChip(
              label: Text(t.toUpperCase()),
              selected: _type == t,
              selectedColor: color.withOpacity(0.2),
              labelStyle: TextStyle(color: _type == t ? color : AppTheme.textSecondary, fontWeight: FontWeight.w600),
              onSelected: (_) => setState(() => _type = t),
            );
          }).toList()),
          const SizedBox(height: 20),
          TextFormField(
            controller: _barcodeCtrl,
            autofocus: true,
            decoration: const InputDecoration(
              labelText: 'Barcode or Product Name',
              prefixIcon: Icon(Icons.qr_code_rounded),
            ),
            validator: (v) => v!.isEmpty ? 'Required' : null,
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _qtyCtrl,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Quantity'),
            validator: (v) => (int.tryParse(v ?? '') ?? 0) <= 0 ? 'Enter a valid quantity' : null,
          ),
          const SizedBox(height: 12),
          TextFormField(controller: _noteCtrl, decoration: const InputDecoration(labelText: 'Note (optional)')),
          const SizedBox(height: 24),
          if (_error != null) ...[
            Text(_error!, style: const TextStyle(color: AppTheme.error, fontSize: 12)),
            const SizedBox(height: 8),
          ],
          ElevatedButton.icon(
            icon: const Icon(Icons.check_rounded),
            label: const Text('Apply Movement'),
            onPressed: _saving ? null : _apply,
          ),
        ],
      ),
    );
  }

  Future<void> _apply() async {
    if (!_form.currentState!.validate()) return;
    setState(() { _saving = true; _error = null; });
    try {
      final term = _barcodeCtrl.text.trim();
      final products = await (widget.db.select(widget.db.products)
        ..where((p) => p.barcode.equals(term) | p.name.lower().like('%${term.toLowerCase()}%'))
        ..where((p) => p.deletedAt.isNull()) ..limit(1)).get();
      if (products.isEmpty) { setState(() => _error = 'Product not found'); return; }
      final product = products.first;

      final sl = await (widget.db.select(widget.db.stockLevels)
        ..where((s) => s.productId.equals(product.id) & s.location.equals('main'))).getSingleOrNull();
      if (sl == null) { setState(() => _error = 'No stock level for this product'); return; }

      final qty   = int.parse(_qtyCtrl.text);
      final delta = _type == 'out' || _type == 'adjust' ? -qty : qty;
      final after = sl.quantity + delta;
      if (after < 0) { setState(() => _error = 'Insufficient stock (current: ${sl.quantity})'); return; }

      final now = DateTime.now().toIso8601String();
      
      await widget.db.transaction(() async {
        // Update stock level
        await (widget.db.update(widget.db.stockLevels)..where((s) => s.id.equals(sl.id)))
            .write(StockLevelsCompanion(quantity: Value(after), updatedAt: Value(now), isDirty: const Value(true)));
            
        // Create movement record
        await widget.db.into(widget.db.stockMovements).insert(StockMovementsCompanion(
          id:             Value(const Uuid().v4()),
          merchantId:     Value(product.merchantId),
          productId:      Value(product.id),
          stockLevelId:   Value(sl.id),
          type:           Value(_type),
          quantity:       Value(qty),
          quantityBefore: Value(sl.quantity),
          quantityAfter:  Value(after),
          note:           Value(_noteCtrl.text.isEmpty ? null : _noteCtrl.text.trim()),
          createdAt:      Value(now),
        ));
      });

      _barcodeCtrl.clear(); _qtyCtrl.text = '1'; _noteCtrl.clear();
      widget.onApplied();
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}

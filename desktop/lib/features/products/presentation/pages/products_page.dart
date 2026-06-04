/// Products page — search, CRUD, barcode lookup.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:drift/drift.dart' hide Column, Table;
import 'package:uuid/uuid.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/providers/app_providers.dart';
import '../../../../core/constants/currency.dart';
import '../../../../shared/theme/app_theme.dart';

class ProductsPage extends ConsumerStatefulWidget {
  const ProductsPage({super.key});

  @override
  ConsumerState<ProductsPage> createState() => _ProductsPageState();
}

class _ProductsPageState extends ConsumerState<ProductsPage> {
  final _searchCtrl = TextEditingController();
  String _search = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final db = ref.watch(databaseProvider);

    return Scaffold(
      backgroundColor: AppTheme.background,
      body: Column(
        children: [
          // ── Header ──────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(32, 32, 32, 16),
            child: Row(
              children: [
                const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Products', style: TextStyle(color: AppTheme.textPrimary, fontSize: 28, fontWeight: FontWeight.w700)),
                    Text('Manage your product catalog', style: TextStyle(color: AppTheme.textSecondary, fontSize: 14)),
                  ],
                ),
                const Spacer(),
                SizedBox(
                  width: 300,
                  child: TextField(
                    controller: _searchCtrl,
                    decoration: const InputDecoration(
                      hintText: 'Search by name or barcode…',
                      prefixIcon: Icon(Icons.search_rounded),
                    ),
                    onChanged: (v) => setState(() => _search = v.toLowerCase()),
                  ),
                ),
                const SizedBox(width: 12),
                ElevatedButton.icon(
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('Add Product'),
                  onPressed: () => _showProductDialog(context, db),
                ),
              ],
            ),
          ),

          // ── Table ────────────────────────────────────────────
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: FutureBuilder<List<Product>>(
                future: _loadProducts(db),
                builder: (context, snapshot) {
                  if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
                  final products = snapshot.data!
                      .where((p) => _search.isEmpty ||
                          p.name.toLowerCase().contains(_search) ||
                          (p.barcode?.toLowerCase().contains(_search) ?? false))
                      .toList();

                  if (products.isEmpty) {
                    return const Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.inventory_2_rounded, size: 80, color: AppTheme.surfaceAlt),
                          SizedBox(height: 16),
                          Text('No products found', style: TextStyle(color: AppTheme.textSecondary)),
                        ],
                      ),
                    );
                  }

                  return Container(
                    decoration: BoxDecoration(
                      color: AppTheme.surface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppTheme.border),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: SingleChildScrollView(
                        child: Table(
                          columnWidths: const {
                            0: FlexColumnWidth(3),
                            1: FlexColumnWidth(2),
                            2: FlexColumnWidth(1.5),
                            3: FlexColumnWidth(1),
                            4: FlexColumnWidth(1),
                          },
                          children: [
                            TableRow(
                              decoration: const BoxDecoration(color: AppTheme.surfaceAlt),
                              children: ['Product Name', 'Barcode', 'Price (TND)', 'Status', 'Actions']
                                  .map((h) => Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                                    child: Text(h, style: const TextStyle(
                                      color: AppTheme.textSecondary, fontSize: 12, fontWeight: FontWeight.w600,
                                    )),
                                  )).toList(),
                            ),
                            ...products.map((p) => TableRow(
                              decoration: const BoxDecoration(
                                border: Border(top: BorderSide(color: AppTheme.border)),
                              ),
                              children: [
                                Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(p.name, style: const TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w500)),
                                      if (p.category != null)
                                        Text(p.category!, style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12)),
                                    ],
                                  ),
                                ),
                                Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                                  child: p.barcode != null
                                      ? Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                          decoration: BoxDecoration(
                                            color: AppTheme.surfaceAlt,
                                            borderRadius: BorderRadius.circular(4),
                                          ),
                                          child: Text(p.barcode!, style: const TextStyle(
                                            color: AppTheme.textSecondary, fontSize: 12, fontFamily: 'monospace',
                                          )),
                                        )
                                      : const Text('—', style: TextStyle(color: AppTheme.textDisabled)),
                                ),
                                Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                                  child: Text(TndCurrency.format(p.unitPrice),
                                    style: const TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w600),
                                  ),
                                ),
                                Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: (p.isActive ? AppTheme.success : AppTheme.textDisabled).withOpacity(0.15),
                                      borderRadius: BorderRadius.circular(20),
                                    ),
                                    child: Text(p.isActive ? 'Active' : 'Inactive',
                                      style: TextStyle(
                                        color: p.isActive ? AppTheme.success : AppTheme.textDisabled,
                                        fontSize: 12, fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ),
                                Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                                  child: Row(
                                    children: [
                                      IconButton(
                                        icon: const Icon(Icons.edit_rounded, size: 18),
                                        color: AppTheme.textSecondary,
                                        onPressed: () => _showProductDialog(context, db, existing: p),
                                        tooltip: 'Edit',
                                      ),
                                      IconButton(
                                        icon: const Icon(Icons.delete_outline_rounded, size: 18),
                                        color: AppTheme.error,
                                        onPressed: () => _deleteProduct(db, p.id),
                                        tooltip: 'Delete',
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            )),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
          const SizedBox(height: 32),
        ],
      ),
    );
  }

  Future<List<Product>> _loadProducts(AppDatabase db) {
    return (db.select(db.products)..where((p) => p.deletedAt.isNull())
      ..orderBy([(p) => OrderingTerm.asc(p.name)])).get();
  }

  void _deleteProduct(AppDatabase db, String id) async {
    final now = DateTime.now().toIso8601String();
    await (db.update(db.products)..where((p) => p.id.equals(id)))
        .write(ProductsCompanion(deletedAt: Value(now), isDirty: const Value(true)));
    setState(() {});
  }

  void _showProductDialog(BuildContext ctx, AppDatabase db, {Product? existing}) {
    showDialog(context: ctx, builder: (_) => _ProductDialog(db: db, existing: existing))
        .then((_) => setState(() {}));
  }
}

class _ProductDialog extends StatefulWidget {
  final AppDatabase db;
  final Product? existing;
  const _ProductDialog({required this.db, this.existing});

  @override
  State<_ProductDialog> createState() => _ProductDialogState();
}

class _ProductDialogState extends State<_ProductDialog> {
  final _form      = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.existing?.name);
  late final _barcode   = TextEditingController(text: widget.existing?.barcode);
  late final _price     = TextEditingController(text: widget.existing?.unitPrice.toStringAsFixed(3));
  late final _category  = TextEditingController(text: widget.existing?.category);
  late final _desc      = TextEditingController(text: widget.existing?.description);
  bool _saving = false;

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.existing != null;
    return AlertDialog(
      title: Text(isEdit ? 'Edit Product' : 'New Product'),
      content: SizedBox(
        width: 480,
        child: Form(
          key: _form,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextFormField(controller: _name,    decoration: const InputDecoration(labelText: 'Name *'), validator: (v) => v!.isEmpty ? 'Required' : null),
            const SizedBox(height: 12),
            TextFormField(controller: _barcode, decoration: const InputDecoration(labelText: 'Barcode', prefixIcon: Icon(Icons.qr_code_rounded))),
            const SizedBox(height: 12),
            TextFormField(controller: _price,   decoration: const InputDecoration(labelText: 'Unit Price (TND) *', suffixText: 'DT'),
              keyboardType: TextInputType.number,
              validator: (v) => double.tryParse(v ?? '') == null ? 'Enter a valid price' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(controller: _category, decoration: const InputDecoration(labelText: 'Category')),
            const SizedBox(height: 12),
            TextFormField(controller: _desc,     decoration: const InputDecoration(labelText: 'Description'), maxLines: 2),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        ElevatedButton(
          onPressed: _saving ? null : _save,
          child: _saving
              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
              : Text(isEdit ? 'Save' : 'Create'),
        ),
      ],
    );
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    final now = DateTime.now().toIso8601String();
    final companion = ProductsCompanion(
      id:          Value(widget.existing?.id ?? const Uuid().v4()),
      merchantId:  Value(widget.existing?.merchantId ?? ''),
      name:        Value(_name.text.trim()),
      barcode:     Value(_barcode.text.isEmpty ? null : _barcode.text.trim()),
      unitPrice:   Value(double.parse(_price.text)),
      category:    Value(_category.text.isEmpty ? null : _category.text.trim()),
      description: Value(_desc.text.isEmpty ? null : _desc.text.trim()),
      createdAt:   Value(widget.existing?.createdAt ?? now),
      updatedAt:   Value(now),
      isDirty:     const Value(true),
      syncStatus:  const Value('pending'),
    );
    await widget.db.into(widget.db.products).insertOnConflictUpdate(companion);
    if (mounted) Navigator.pop(context);
  }
}

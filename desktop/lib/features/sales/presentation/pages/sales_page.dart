/// Sales POS — Point of Sale terminal.
/// Supports USB barcode scanner input, manual search, offline-first sale creation.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:drift/drift.dart' hide Column;
import 'package:uuid/uuid.dart';

import '../../../../core/database/app_database.dart';
import '../../../../core/providers/app_providers.dart';
import '../../../../core/security/secure_storage.dart';
import '../../../../core/constants/currency.dart';
import '../../../../shared/theme/app_theme.dart';

class SalesPage extends ConsumerStatefulWidget {
  const SalesPage({super.key});

  @override
  ConsumerState<SalesPage> createState() => _SalesPageState();
}

class _SalesPageState extends ConsumerState<SalesPage> {
  final _barcodeCtrl  = TextEditingController();
  final _discountCtrl = TextEditingController(text: '0.000');
  final _barcodeFocus = FocusNode();
  bool    _completing = false;
  String? _error;
  String? _success;

  // Quick search results shown below the barcode field
  List<Product> _searchResults = [];
  Timer? _searchDebounce;

  @override
  void dispose() {
    _barcodeCtrl.dispose();
    _discountCtrl.dispose();
    _barcodeFocus.dispose();
    _searchDebounce?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cart     = ref.watch(cartProvider);
    final notifier = ref.read(cartProvider.notifier);
    final discount = double.tryParse(_discountCtrl.text) ?? 0.0;
    final subtotal = notifier.subtotal;
    final total    = math.max(0.0, subtotal - discount);

    return Scaffold(
      backgroundColor: AppTheme.background,
      body: Column(
        children: [
          // ── Header ──────────────────────────────────────────
          _SaleHeader(
            itemCount: notifier.itemCount,
            onClear: cart.isEmpty ? null : () {
              ref.read(cartProvider.notifier).clear();
              setState(() { _error = null; _success = null; });
            },
          ),

          // ── Main POS area ────────────────────────────────────
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ── Left: search + cart ──────────────────────
                Expanded(
                  child: Column(
                    children: [
                      // Barcode / search input
                      _BarcodeSearchBar(
                        controller: _barcodeCtrl,
                        focusNode:  _barcodeFocus,
                        results:    _searchResults,
                        onChanged:  _onSearchChanged,
                        onSubmit:   _handleBarcodeSubmit,
                        onResultTap: (product) {
                          ref.read(cartProvider.notifier).addProduct(product);
                          _barcodeCtrl.clear();
                          setState(() { _searchResults = []; _error = null; });
                          _barcodeFocus.requestFocus();
                        },
                      ),

                      // Error / success banners
                      if (_error != null)
                        _Banner(message: _error!, isError: true, onDismiss: () => setState(() => _error = null)),
                      if (_success != null)
                        _Banner(message: _success!, isError: false, onDismiss: () => setState(() => _success = null)),

                      // Cart items list
                      Expanded(
                        child: cart.isEmpty
                            ? const _EmptyCart()
                            : _CartItemList(
                                cart: cart,
                                onQuantityChange: (productId, qty) {
                                  ref.read(cartProvider.notifier).setQuantity(productId, qty);
                                },
                                onRemove: (productId) {
                                  ref.read(cartProvider.notifier).remove(productId);
                                },
                              ),
                      ),
                    ],
                  ),
                ),

                // ── Right: payment panel ─────────────────────
                _PaymentPanel(
                  cart:        cart,
                  subtotal:    subtotal,
                  discount:    discount,
                  total:       total,
                  discountCtrl: _discountCtrl,
                  completing:  _completing,
                  onDiscountChanged: (_) => setState(() {}),
                  onComplete:  cart.isEmpty ? null : _completeSale,
                  onClear:     cart.isEmpty ? null : () {
                    ref.read(cartProvider.notifier).clear();
                    setState(() { _error = null; _success = null; });
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Search ──────────────────────────────────────────────────────

  void _onSearchChanged(String value) {
    _searchDebounce?.cancel();
    if (value.trim().length < 2) {
      setState(() => _searchResults = []);
      return;
    }
    _searchDebounce = Timer(const Duration(milliseconds: 300), () => _doSearch(value.trim()));
  }

  Future<void> _doSearch(String term) async {
    final db = ref.read(databaseProvider);
    final results = await (db.select(db.products)
      ..where((p) =>
          p.name.lower().like('%${term.toLowerCase()}%') |
          p.barcode.like('%$term%') |
          p.category.lower().like('%${term.toLowerCase()}%'))
      ..where((p) => p.deletedAt.isNull() & p.isActive.equals(true))
      ..limit(8)).get();
    if (mounted) setState(() => _searchResults = results);
  }

  // ── Barcode submit (Enter key / USB scanner) ────────────────────

  Future<void> _handleBarcodeSubmit(String value) async {
    final term = value.trim();
    if (term.isEmpty) return;

    final db = ref.read(databaseProvider);

    // Try exact barcode match first
    final byBarcode = await (db.select(db.products)
      ..where((p) => p.barcode.equals(term) & p.deletedAt.isNull())
      ..limit(1)).get();

    if (byBarcode.isNotEmpty) {
      ref.read(cartProvider.notifier).addProduct(byBarcode.first);
      _barcodeCtrl.clear();
      setState(() { _searchResults = []; _error = null; });
      _barcodeFocus.requestFocus();
      return;
    }

    // Fallback: name search
    final byName = await (db.select(db.products)
      ..where((p) =>
          p.name.lower().like('%${term.toLowerCase()}%') &
          p.deletedAt.isNull())
      ..limit(6)).get();

    if (byName.length == 1) {
      ref.read(cartProvider.notifier).addProduct(byName.first);
      _barcodeCtrl.clear();
      setState(() { _searchResults = []; _error = null; });
      _barcodeFocus.requestFocus();
    } else if (byName.isEmpty) {
      setState(() => _error = 'No product found for "$term"');
    } else {
      // Multiple matches — show them in dropdown
      setState(() => _searchResults = byName);
    }
  }

  // ── Complete Sale ───────────────────────────────────────────────

  Future<void> _completeSale() async {
    final cart = ref.read(cartProvider);
    if (cart.isEmpty) return;

    setState(() { _completing = true; _error = null; _success = null; });

    try {
      final db         = ref.read(databaseProvider);
      final merchantId = await SecureStorage.getMerchantId() ?? '';
      final userId     = await SecureStorage.getUserId();
      final deviceId   = await SecureStorage.getDeviceId();
      final discount   = double.tryParse(_discountCtrl.text) ?? 0.0;
      final subtotal   = ref.read(cartProvider.notifier).subtotal;
      final total      = math.max(0.0, subtotal - discount);
      final saleId     = const Uuid().v4();
      final now        = DateTime.now().toIso8601String();

      // Pre-validate stock before opening transaction
      for (final item in cart) {
        final sl = await (db.select(db.stockLevels)
          ..where((s) =>
              s.productId.equals(item.product.id) &
              s.location.equals('main') &
              s.deletedAt.isNull()))
            .getSingleOrNull();

        final available = sl?.quantity ?? 0;
        if (available < item.quantity) {
          throw Exception(
            'Insufficient stock for "${item.product.name}": '
            '$available in stock, ${item.quantity} requested.',
          );
        }
      }

      // Atomic local transaction
      await db.transaction(() async {
        // 1. Insert sale header
        await db.into(db.sales).insert(SalesCompanion(
          id:         Value(saleId),
          merchantId: Value(merchantId),
          userId:     Value(userId),
          deviceId:   Value(deviceId),
          subtotal:   Value(subtotal),
          discount:   Value(discount),
          total:      Value(total),
          status:     const Value('completed'),
          createdAt:  Value(now),
          updatedAt:  Value(now),
          isDirty:    const Value(true),
          syncStatus: const Value('pending'),
        ));

        // 2. Insert sale items + decrement stock
        for (final item in cart) {
          await db.into(db.saleItems).insert(SaleItemsCompanion(
            id:             Value(const Uuid().v4()),
            merchantId:     Value(merchantId),
            saleId:         Value(saleId),
            productId:      Value(item.product.id),
            productName:    Value(item.product.name),
            productBarcode: Value(item.product.barcode),
            quantity:       Value(item.quantity),
            unitPrice:      Value(item.unitPrice),
            total:          Value(item.lineTotal),
            createdAt:      Value(now),
            updatedAt:      Value(now),
          ));

          // Decrement stock level
          final sl = await (db.select(db.stockLevels)
            ..where((s) =>
                s.productId.equals(item.product.id) &
                s.location.equals('main') &
                s.deletedAt.isNull()))
              .getSingleOrNull();

          if (sl != null) {
            final newQty = (sl.quantity - item.quantity).clamp(0, 999999);
            await (db.update(db.stockLevels)..where((s) => s.id.equals(sl.id)))
                .write(StockLevelsCompanion(
                  quantity:   Value(newQty),
                  updatedAt:  Value(now),
                  isDirty:    const Value(true),
                  syncStatus: const Value('pending'),
                ));
          }
        }
      });

      // Clear cart
      ref.read(cartProvider.notifier).clear();
      _discountCtrl.text = '0.000';
      _barcodeCtrl.clear();

      // Background sync (fire-and-forget)
      ref.read(syncEngineProvider).sync().ignore();

      setState(() => _success = 'Sale completed ✓  Total: ${TndCurrency.format(total)}');

    } catch (e) {
      setState(() => _error = e.toString().replaceAll('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _completing = false);
    }
  }
}

// ── Header ─────────────────────────────────────────────────────────────────

class _SaleHeader extends StatelessWidget {
  final int       itemCount;
  final VoidCallback? onClear;
  const _SaleHeader({required this.itemCount, this.onClear});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(32, 24, 32, 16),
      decoration: const BoxDecoration(
        color: AppTheme.surface,
        border: Border(bottom: BorderSide(color: AppTheme.border)),
      ),
      child: Row(
        children: [
          const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Point of Sale', style: TextStyle(
                color: AppTheme.textPrimary, fontSize: 24, fontWeight: FontWeight.w700,
              )),
              Text('Scan a barcode or search a product to add to cart',
                style: TextStyle(color: AppTheme.textSecondary, fontSize: 13)),
            ],
          ),
          const Spacer(),
          if (itemCount > 0)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(
                color: AppTheme.primary.withOpacity(0.15),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text('$itemCount item${itemCount != 1 ? 's' : ''} in cart',
                style: const TextStyle(color: AppTheme.primary, fontWeight: FontWeight.w600)),
            ),
          if (onClear != null) ...[
            const SizedBox(width: 12),
            OutlinedButton.icon(
              icon: const Icon(Icons.delete_sweep_rounded, size: 18),
              label: const Text('Clear Cart'),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppTheme.error,
                side: const BorderSide(color: AppTheme.error),
              ),
              onPressed: onClear,
            ),
          ],
        ],
      ),
    );
  }
}

// ── Barcode / Search Bar ────────────────────────────────────────────────────

class _BarcodeSearchBar extends StatelessWidget {
  final TextEditingController  controller;
  final FocusNode              focusNode;
  final List<Product>          results;
  final ValueChanged<String>   onChanged;
  final ValueChanged<String>   onSubmit;
  final ValueChanged<Product>  onResultTap;

  const _BarcodeSearchBar({
    required this.controller,
    required this.focusNode,
    required this.results,
    required this.onChanged,
    required this.onSubmit,
    required this.onResultTap,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
          child: TextField(
            controller:  controller,
            focusNode:   focusNode,
            autofocus:   true,
            decoration:  const InputDecoration(
              hintText:   'Scan barcode or search by name…',
              prefixIcon: Icon(Icons.qr_code_scanner_rounded),
              suffixIcon: Icon(Icons.search_rounded),
            ),
            onChanged:  onChanged,
            onSubmitted: onSubmit,
          ),
        ),
        // Search results dropdown
        if (results.isNotEmpty)
          Container(
            margin: const EdgeInsets.fromLTRB(24, 4, 24, 0),
            decoration: BoxDecoration(
              color: AppTheme.surfaceAlt,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppTheme.border),
            ),
            child: Column(
              children: results.map((p) => InkWell(
                onTap: () => onResultTap(p),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  child: Row(
                    children: [
                      const Icon(Icons.inventory_2_rounded, size: 16, color: AppTheme.textSecondary),
                      const SizedBox(width: 10),
                      Expanded(child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(p.name, style: const TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w500, fontSize: 13)),
                          if (p.barcode != null)
                            Text(p.barcode!, style: const TextStyle(color: AppTheme.textSecondary, fontSize: 11)),
                        ],
                      )),
                      Text(TndCurrency.format(p.unitPrice),
                        style: const TextStyle(color: AppTheme.primary, fontWeight: FontWeight.w600, fontSize: 13)),
                    ],
                  ),
                ),
              )).toList(),
            ),
          ),
      ],
    );
  }
}

// ── Cart ─────────────────────────────────────────────────────────────────────

class _EmptyCart extends StatelessWidget {
  const _EmptyCart();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.shopping_cart_outlined, size: 72, color: AppTheme.surfaceAlt),
          SizedBox(height: 20),
          Text('Cart is empty', style: TextStyle(color: AppTheme.textSecondary, fontSize: 18, fontWeight: FontWeight.w500)),
          SizedBox(height: 8),
          Text('Scan a barcode or search a product above', style: TextStyle(color: AppTheme.textDisabled, fontSize: 13)),
        ],
      ),
    );
  }
}

class _CartItemList extends StatelessWidget {
  final List<CartItem>        cart;
  final void Function(String, int) onQuantityChange;
  final void Function(String) onRemove;

  const _CartItemList({
    required this.cart,
    required this.onQuantityChange,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
      itemCount: cart.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (_, i) {
        final item = cart[i];
        return _CartItemRow(
          item:             item,
          onQuantityChange: (qty) => onQuantityChange(item.product.id, qty),
          onRemove:         ()    => onRemove(item.product.id),
        );
      },
    );
  }
}

class _CartItemRow extends StatelessWidget {
  final CartItem item;
  final ValueChanged<int> onQuantityChange;
  final VoidCallback      onRemove;

  const _CartItemRow({
    required this.item,
    required this.onQuantityChange,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.border),
      ),
      child: Row(
        children: [
          // Product info
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(item.product.name,
                  style: const TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w600, fontSize: 14),
                  overflow: TextOverflow.ellipsis,
                ),
                if (item.product.barcode != null)
                  Text(item.product.barcode!, style: const TextStyle(color: AppTheme.textSecondary, fontSize: 11)),
                Text('${TndCurrency.format(item.unitPrice)} each',
                  style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12)),
              ],
            ),
          ),

          // Quantity controls
          Row(
            children: [
              _QtyBtn(
                icon: Icons.remove_rounded,
                onTap: () => onQuantityChange(item.quantity - 1),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Text('${item.quantity}',
                  style: const TextStyle(color: AppTheme.textPrimary, fontSize: 16, fontWeight: FontWeight.w700)),
              ),
              _QtyBtn(
                icon: Icons.add_rounded,
                onTap: () => onQuantityChange(item.quantity + 1),
              ),
            ],
          ),

          const SizedBox(width: 20),

          // Line total
          SizedBox(
            width: 100,
            child: Text(TndCurrency.format(item.lineTotal),
              textAlign: TextAlign.right,
              style: const TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w700, fontSize: 15),
            ),
          ),

          const SizedBox(width: 12),

          // Remove
          IconButton(
            icon: const Icon(Icons.close_rounded, size: 18),
            color: AppTheme.textDisabled,
            onPressed: onRemove,
            tooltip: 'Remove',
          ),
        ],
      ),
    );
  }
}

class _QtyBtn extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  const _QtyBtn({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppTheme.surfaceAlt,
      borderRadius: BorderRadius.circular(6),
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: Icon(icon, size: 18, color: AppTheme.textPrimary),
        ),
      ),
    );
  }
}

// ── Payment Panel ─────────────────────────────────────────────────────────

class _PaymentPanel extends StatelessWidget {
  final List<CartItem>       cart;
  final double               subtotal;
  final double               discount;
  final double               total;
  final TextEditingController discountCtrl;
  final bool                 completing;
  final ValueChanged<String>? onDiscountChanged;
  final VoidCallback?        onComplete;
  final VoidCallback?        onClear;

  const _PaymentPanel({
    required this.cart,
    required this.subtotal,
    required this.discount,
    required this.total,
    required this.discountCtrl,
    required this.completing,
    this.onDiscountChanged,
    this.onComplete,
    this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 308,
      decoration: const BoxDecoration(
        color: AppTheme.surface,
        border: Border(left: BorderSide(color: AppTheme.border)),
      ),
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Order Summary', style: TextStyle(
            color: AppTheme.textSecondary, fontSize: 12, fontWeight: FontWeight.w600, letterSpacing: 0.5,
          )),
          const SizedBox(height: 20),

          // — Item rows —
          ...cart.map((item) => Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                Container(
                  width: 22, height: 22,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: AppTheme.surfaceAlt, borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text('${item.quantity}', style: const TextStyle(color: AppTheme.textSecondary, fontSize: 11, fontWeight: FontWeight.w600)),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(item.product.name,
                    style: const TextStyle(color: AppTheme.textSecondary, fontSize: 13),
                    overflow: TextOverflow.ellipsis),
                ),
                Text(TndCurrency.format(item.lineTotal),
                  style: const TextStyle(color: AppTheme.textPrimary, fontSize: 13, fontWeight: FontWeight.w500)),
              ],
            ),
          )),

          const SizedBox(height: 16),
          const Divider(color: AppTheme.border),
          const SizedBox(height: 12),

          // — Subtotal —
          _SummaryRow(label: 'Subtotal', value: TndCurrency.format(subtotal)),
          const SizedBox(height: 8),

          // — Discount —
          Row(
            children: [
              const Text('Discount', style: TextStyle(color: AppTheme.textSecondary, fontSize: 13)),
              const Spacer(),
              SizedBox(
                width: 110,
                height: 36,
                child: TextField(
                  controller: discountCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  textAlign: TextAlign.right,
                  style: const TextStyle(color: AppTheme.textPrimary, fontSize: 13, fontWeight: FontWeight.w500),
                  decoration: InputDecoration(
                    suffixText: 'DT',
                    suffixStyle: const TextStyle(color: AppTheme.textSecondary, fontSize: 12),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(6),
                      borderSide: const BorderSide(color: AppTheme.border),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(6),
                      borderSide: const BorderSide(color: AppTheme.primary, width: 2),
                    ),
                    fillColor: AppTheme.surfaceAlt,
                    filled: true,
                  ),
                  onChanged: onDiscountChanged,
                ),
              ),
            ],
          ),

          const SizedBox(height: 16),
          const Divider(color: AppTheme.border, thickness: 1.5),
          const SizedBox(height: 12),

          // — Total —
          Row(
            children: [
              const Text('TOTAL', style: TextStyle(color: AppTheme.textPrimary, fontSize: 15, fontWeight: FontWeight.w700)),
              const Spacer(),
              Text(TndCurrency.format(total),
                style: const TextStyle(color: AppTheme.primary, fontSize: 20, fontWeight: FontWeight.w800)),
            ],
          ),

          const Spacer(),

          // — Complete Sale button —
          SizedBox(
            height: 52,
            child: ElevatedButton.icon(
              icon: completing
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.check_circle_rounded),
              label: Text(completing ? 'Processing…' : 'Complete Sale'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.success,
                foregroundColor: Colors.white,
                textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
              onPressed: (onComplete == null || completing) ? null : onComplete,
            ),
          ),
        ],
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  final String label;
  final String value;
  const _SummaryRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(label, style: const TextStyle(color: AppTheme.textSecondary, fontSize: 13)),
        const Spacer(),
        Text(value, style: const TextStyle(color: AppTheme.textPrimary, fontSize: 13, fontWeight: FontWeight.w500)),
      ],
    );
  }
}

// ── Banner ────────────────────────────────────────────────────────────────

class _Banner extends StatelessWidget {
  final String       message;
  final bool         isError;
  final VoidCallback onDismiss;
  const _Banner({required this.message, required this.isError, required this.onDismiss});

  @override
  Widget build(BuildContext context) {
    final color = isError ? AppTheme.error : AppTheme.success;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: color.withOpacity(0.1),
          border: Border.all(color: color.withOpacity(0.3)),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          children: [
            Icon(isError ? Icons.error_outline_rounded : Icons.check_circle_outline_rounded,
              color: color, size: 16),
            const SizedBox(width: 8),
            Expanded(child: Text(message, style: TextStyle(color: color, fontSize: 13))),
            GestureDetector(onTap: onDismiss, child: Icon(Icons.close_rounded, color: color, size: 16)),
          ],
        ),
      ),
    );
  }
}

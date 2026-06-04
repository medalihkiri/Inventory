/// Shopping cart state — used by the POS (Sales) page.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../database/app_database.dart';

/// Immutable cart item snapshot (captures price at time of addition).
class CartItem {
  final Product product;
  final int     quantity;
  final double  unitPrice; // TND — snapshot of price when added

  const CartItem({
    required this.product,
    required this.quantity,
    required this.unitPrice,
  });

  double get lineTotal => quantity * unitPrice;

  CartItem withQuantity(int qty) =>
      CartItem(product: product, quantity: qty, unitPrice: unitPrice);
}

class CartNotifier extends StateNotifier<List<CartItem>> {
  CartNotifier() : super([]);

  /// Add product — increments quantity if already in cart.
  void addProduct(Product product) {
    final idx = state.indexWhere((i) => i.product.id == product.id);
    if (idx >= 0) {
      final list = [...state];
      list[idx]  = list[idx].withQuantity(list[idx].quantity + 1);
      state      = list;
    } else {
      state = [
        ...state,
        CartItem(product: product, quantity: 1, unitPrice: product.unitPrice),
      ];
    }
  }

  void setQuantity(String productId, int qty) {
    if (qty <= 0) { remove(productId); return; }
    state = state
        .map((i) => i.product.id == productId ? i.withQuantity(qty) : i)
        .toList();
  }

  void remove(String productId) =>
      state = state.where((i) => i.product.id != productId).toList();

  void clear() => state = [];

  double get subtotal => state.fold(0.0, (s, i) => s + i.lineTotal);
  int    get itemCount => state.fold(0, (s, i) => s + i.quantity);
}

final cartProvider = StateNotifierProvider<CartNotifier, List<CartItem>>(
  (ref) => CartNotifier(),
);

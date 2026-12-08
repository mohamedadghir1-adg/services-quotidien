import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'shopping_models.dart';

class CartLine {
  final Product product;
  final int quantity;
  const CartLine(this.product, this.quantity);
}

class CartState {
  final Merchant? merchant; // un panier = un seul commerçant
  final Map<String, CartLine> lines;
  const CartState({this.merchant, this.lines = const {}});
  int get count => lines.values.fold(0, (a, l) => a + l.quantity);
  int get totalCents => lines.values.fold(0, (a, l) => a + l.quantity * l.product.priceCents);
}

class CartNotifier extends Notifier<CartState> {
  @override
  CartState build() => const CartState();

  /// Retourne false si le panier contient un autre commerçant (l'écran demande alors confirmation).
  bool add(Merchant m, Product p) {
    if (state.merchant != null && state.merchant!.id != m.id && state.count > 0) return false;
    final lines = {...state.lines};
    lines[p.id] = CartLine(p, (lines[p.id]?.quantity ?? 0) + 1);
    state = CartState(merchant: m, lines: lines);
    return true;
  }

  void setQuantity(String productId, int q) {
    final lines = {...state.lines};
    if (q <= 0) {
      lines.remove(productId);
    } else if (lines[productId] != null) {
      lines[productId] = CartLine(lines[productId]!.product, q.clamp(1, 99));
    }
    state = CartState(merchant: lines.isEmpty ? null : state.merchant, lines: lines);
  }

  void clear() => state = const CartState();

  void replaceWith(Merchant m, List<CartLine> newLines) =>
      state = CartState(merchant: m, lines: {for (final l in newLines) l.product.id: l});
}

final cartProvider = NotifierProvider<CartNotifier, CartState>(CartNotifier.new);

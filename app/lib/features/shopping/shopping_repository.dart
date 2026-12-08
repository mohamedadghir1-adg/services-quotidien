import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/acting_for.dart';
import 'shopping_models.dart';

class ShoppingRepository {
  final SupabaseClient _db;
  final String? _owner; // titulaire géré (null = moi)
  ShoppingRepository(this._db, this._owner);

  Future<List<Merchant>> merchants() async {
    final rows = await _db.from('merchants').select().eq('is_active', true).order('name');
    return rows.map<Merchant>(Merchant.fromMap).toList();
  }

  Future<List<Product>> products(String merchantId, {String query = ''}) async {
    var q = _db.from('products').select().eq('merchant_id', merchantId).eq('is_available', true);
    final t = query.trim().replaceAll(RegExp(r'[%,()]'), '');
    if (t.isNotEmpty) q = q.ilike('name', '%$t%');
    final rows = await q.order('name');
    return rows.map<Product>(Product.fromMap).toList();
  }

  Future<List<Product>> productsByIds(List<String> ids) async {
    if (ids.isEmpty) return [];
    final rows = await _db.from('products').select().inFilter('id', ids).eq('is_available', true);
    return rows.map<Product>(Product.fromMap).toList();
  }

  /// Le serveur recalcule les prix et vérifie les droits.
  Future<String> placeOrder({
    required String merchantId,
    required List<({String productId, int quantity})> items,
    required String address,
    required DateTime slotStart,
    required DateTime slotEnd,
    String? ownerId,
  }) async {
    final res = await _db.rpc('place_order', params: {
      'p_merchant': merchantId,
      'p_items': [for (final i in items) {'product_id': i.productId, 'quantity': i.quantity}],
      'p_address': address,
      'p_slot_start': slotStart.toUtc().toIso8601String(),
      'p_slot_end': slotEnd.toUtc().toIso8601String(),
      'p_owner': ownerId ?? _owner,
    });
    return res as String;
  }

  Future<void> cancelOrder(String id) => _db.rpc('cancel_order', params: {'p_order': id});

  Future<List<OrderView>> orders() async {
    final rows = await _db
        .from('orders')
        .select('*, merchants(name), order_items(product_id, quantity, unit_price_cents, products(name))')
        .eq('owner_id', _owner ?? _db.auth.currentUser!.id)
        .neq('status', 'draft')
        .order('created_at', ascending: false)
        .limit(100);
    return rows.map<OrderView>(OrderView.fromMap).toList();
  }
}

final shoppingRepositoryProvider =
    Provider((ref) => ShoppingRepository(Supabase.instance.client, ref.watch(actingOwnerProvider)?.id));
final merchantsProvider = FutureProvider.autoDispose<List<Merchant>>(
    (ref) => ref.watch(shoppingRepositoryProvider).merchants());
final ordersProvider = FutureProvider.autoDispose<List<OrderView>>(
    (ref) => ref.watch(shoppingRepositoryProvider).orders());

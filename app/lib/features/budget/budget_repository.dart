import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/acting_for.dart';
import 'budget_models.dart';

class BudgetRepository {
  final SupabaseClient _db;
  final String? _owner; // titulaire géré (null = moi)
  BudgetRepository(this._db, this._owner);
  String get _effectiveOwner => _owner ?? _db.auth.currentUser!.id;

  Future<BudgetData> load() async {
    // Uniquement les commandes passées dans l'application, hors brouillons et annulations.
    final rows = await _db
        .from('orders')
        .select('created_at, total_cents, merchants(name), order_items(quantity, unit_price_cents, products(category))')
        .eq('owner_id', _effectiveOwner)
        .not('status', 'in', '(draft,cancelled)')
        .order('created_at', ascending: false)
        .limit(300);
    final budgets = await _db.from('budgets').select('period, amount_cents, alert_threshold').eq('owner_id', _effectiveOwner);
    return BudgetData(
      rows.map<SpendOrder>(SpendOrder.fromMap).toList(),
      {
        for (final b in budgets)
          BudgetPeriod.values.firstWhere((p) => p.db == b['period']):
              BudgetSetting(b['amount_cents'] as int, (b['alert_threshold'] as num).toDouble()),
      },
    );
  }

  Future<void> save(BudgetPeriod p, int cents) => _db.from('budgets').upsert({
        'owner_id': _db.auth.currentUser!.id,
        'period': p.db,
        'amount_cents': cents,
      }, onConflict: 'owner_id,period');

  Future<void> remove(BudgetPeriod p) => _db
      .from('budgets').delete()
      .eq('owner_id', _db.auth.currentUser!.id).eq('period', p.db);
}

final budgetRepositoryProvider = Provider((ref) => BudgetRepository(Supabase.instance.client, ref.watch(actingOwnerProvider)?.id));
final budgetDataProvider = FutureProvider.autoDispose<BudgetData>(
    (ref) => ref.watch(budgetRepositoryProvider).load());

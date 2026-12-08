import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/acting_for.dart';
import 'ins_models.dart';

class InsRepository {
  final SupabaseClient _db;
  final String? _owner;
  InsRepository(this._db, this._owner);
  String get _o => _owner ?? _db.auth.currentUser!.id;

  Future<List<Insurer>> insurers() async {
    final rows = await _db.from('insurers').select('id, name').eq('is_active', true).order('name');
    return [for (final r in rows) Insurer(r['id'], r['name'])];
  }

  Future<List<UserInsurance>> mine() async {
    final rows = await _db
        .from('user_insurance')
        .select('id, contract_ref, insurers(name), insurance_benefits(*)')
        .eq('owner_id', _o);
    final benefitIds = [
      for (final r in rows) for (final b in (r['insurance_benefits'] as List)) b['id'] as String
    ];
    final usageRows = benefitIds.isEmpty
        ? <Map<String, dynamic>>[]
        : await _db.from('benefit_usages').select().inFilter('benefit_id', benefitIds)
            .order('used_on', ascending: false);
    return [
      for (final r in rows)
        UserInsurance(r['id'], (r['insurers']?['name'] ?? 'Mutuelle') as String, r['contract_ref'], [
          for (final b in (r['insurance_benefits'] as List))
            Benefit(Map<String, dynamic>.from(b), [
              for (final u in usageRows.where((u) => u['benefit_id'] == b['id'])) Usage(u)
            ]),
        ]),
    ];
  }

  Future<void> addInsurance(String insurerId, String? contractRef) =>
      _db.from('user_insurance').insert({'owner_id': _o, 'insurer_id': insurerId, 'contract_ref': contractRef});

  Future<void> addBenefit({
    required String insuranceId, required String category,
    int? sessionsLimit, int? amountLimitCents,
    required DateTime start, required DateTime end,
  }) => _db.from('insurance_benefits').insert({
        'user_insurance_id': insuranceId, 'category': category,
        'yearly_sessions_limit': sessionsLimit, 'yearly_amount_limit_cents': amountLimitCents,
        'period_start': start.toIso8601String().substring(0, 10),
        'period_end': end.toIso8601String().substring(0, 10),
      });

  Future<void> addUsage({required String benefitId, required DateTime usedOn,
      int? reimbursedCents, required String status}) =>
      _db.from('benefit_usages').insert({
        'benefit_id': benefitId, 'used_on': usedOn.toIso8601String().substring(0, 10),
        'reimbursed_cents': reimbursedCents, 'status': status, 'source': 'manual',
        'created_by': _db.auth.currentUser!.id,
      });

  Future<void> setUsageStatus(String id, String status) =>
      _db.from('benefit_usages').update({'status': status}).eq('id', id);
  Future<void> deleteUsage(String id) => _db.from('benefit_usages').delete().eq('id', id);
  Future<void> deleteBenefit(String id) => _db.from('insurance_benefits').delete().eq('id', id);
}

final insRepositoryProvider = Provider(
    (ref) => InsRepository(Supabase.instance.client, ref.watch(actingOwnerProvider)?.id));
final insurersProvider = FutureProvider.autoDispose<List<Insurer>>(
    (ref) => ref.watch(insRepositoryProvider).insurers());
final myInsuranceProvider = FutureProvider.autoDispose<List<UserInsurance>>(
    (ref) => ref.watch(insRepositoryProvider).mine());

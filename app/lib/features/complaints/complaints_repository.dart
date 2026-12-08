import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const complaintStatusLabels = {
  'open': 'Reçue',
  'in_progress': 'En cours d\'examen',
  'resolved': 'Traitée',
  'rejected': 'Refusée',
};

class ComplaintsRepository {
  final SupabaseClient _db;
  ComplaintsRepository(this._db);

  Future<List<Map<String, dynamic>>> mine() async {
    final rows = await _db
        .from('complaints')
        .select('id, subject, body, status, response, created_at, orders(created_at, merchants(name))')
        .eq('owner_id', _db.auth.currentUser!.id)
        .order('created_at', ascending: false)
        .limit(50);
    return [for (final r in rows) Map<String, dynamic>.from(r)];
  }

  Future<void> submit({required String subject, String? body, String? orderId}) =>
      _db.rpc('submit_complaint', params: {'p_subject': subject, 'p_body': body, 'p_order': orderId});
}

final complaintsRepositoryProvider = Provider((ref) => ComplaintsRepository(Supabase.instance.client));
final myComplaintsProvider = FutureProvider.autoDispose<List<Map<String, dynamic>>>(
    (ref) => ref.watch(complaintsRepositoryProvider).mine());

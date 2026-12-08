import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

typedef Json = Map<String, dynamic>;
List<Json> _list(dynamic r) => [for (final m in (r as List)) Json.from(m as Map)];

class BackofficeRepository {
  final SupabaseClient _db;
  BackofficeRepository(this._db);

  // Conseillers
  Future<List<Json>> queue() async => _list(await _db.rpc('support_queue'));
  Future<List<Json>> advisorGrants() async => _list(await _db.rpc('advisor_grants'));
  Future<void> take(String id) => _db.rpc('support_take', params: {'p_request': id});
  Future<void> updateRequest(String id, String status, String summary) =>
      _db.rpc('support_update', params: {'p_request': id, 'p_status': status, 'p_summary': summary});
  Future<List<Json>> history(String id) async =>
      _list(await _db.rpc('support_history', params: {'p_request': id}));

  // Titulaire
  Future<void> grant(String request, List<String> scopes, int hours) => _db.rpc(
      'grant_support_access', params: {'p_request': request, 'p_scopes': scopes, 'p_hours': hours});
  Future<void> revokeGrant(String id) => _db.rpc('revoke_support_access', params: {'p_grant': id});
  Future<void> closeMine(String id) => _db.rpc('close_my_support_request', params: {'p_request': id});

  // Administrateurs
  Future<Json> overview() async => Json.from(await _db.rpc('admin_overview') as Map);
  Future<List<Json>> orders(String? status) async =>
      _list(await _db.rpc('admin_orders', params: {'p_status': status}));
  Future<void> setOrderStatus(String id, String status) =>
      _db.rpc('admin_set_order_status', params: {'p_order': id, 'p_status': status});
  Future<List<Json>> bookings(String? status) async =>
      _list(await _db.rpc('admin_bookings', params: {'p_status': status}));
  Future<void> setBookingStatus(String id, String status) =>
      _db.rpc('admin_set_booking_status', params: {'p_booking': id, 'p_status': status});
  Future<List<Json>> complaints(String? status) async =>
      _list(await _db.rpc('admin_complaints', params: {'p_status': status}));
  Future<void> answerComplaint(String id, String status, String response) => _db.rpc(
      'admin_answer_complaint', params: {'p_id': id, 'p_status': status, 'p_response': response});
  Future<List<Json>> users(String q) async => _list(await _db.rpc('admin_users', params: {'p_query': q}));
  Future<void> setRole(String user, String role) =>
      _db.rpc('admin_set_role', params: {'p_user': user, 'p_role': role});
}

final backofficeRepositoryProvider = Provider((ref) => BackofficeRepository(Supabase.instance.client));
final queueProvider = FutureProvider.autoDispose<List<Json>>(
    (ref) => ref.watch(backofficeRepositoryProvider).queue());
final advisorGrantsProvider = FutureProvider.autoDispose<List<Json>>(
    (ref) => ref.watch(backofficeRepositoryProvider).advisorGrants());
final adminOverviewProvider = FutureProvider.autoDispose<Json>(
    (ref) => ref.watch(backofficeRepositoryProvider).overview());
final adminOrdersProvider = FutureProvider.autoDispose.family<List<Json>, String?>(
    (ref, status) => ref.watch(backofficeRepositoryProvider).orders(status));

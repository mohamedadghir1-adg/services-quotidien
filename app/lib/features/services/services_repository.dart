import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/acting_for.dart';
import 'services_models.dart';

class ServicesRepository {
  final SupabaseClient _db;
  final String? _owner;
  ServicesRepository(this._db, this._owner);

  Future<List<ServicePro>> providers(String category) async {
    final rows = await _db.from('providers').select()
        .eq('is_active', true).eq('category', category).order('name');
    return rows.map<ServicePro>(ServicePro.new).toList();
  }

  Future<void> book({required String providerId, required DateTime when, String? notes}) =>
      _db.rpc('book_service', params: {
        'p_provider': providerId,
        'p_when': when.toUtc().toIso8601String(),
        'p_notes': notes,
        'p_owner': _owner,
      });

  Future<void> cancel(String id) => _db.rpc('cancel_service_booking', params: {'p_booking': id});

  Future<List<Booking>> bookings() async {
    final rows = await _db
        .from('service_bookings')
        .select('id, scheduled_at, status, notes, providers(name, category)')
        .eq('owner_id', _owner ?? _db.auth.currentUser!.id)
        .order('scheduled_at', ascending: false)
        .limit(50);
    return rows.map<Booking>(Booking.new).toList();
  }
}

final servicesRepositoryProvider = Provider(
    (ref) => ServicesRepository(Supabase.instance.client, ref.watch(actingOwnerProvider)?.id));
final myBookingsProvider = FutureProvider.autoDispose<List<Booking>>(
    (ref) => ref.watch(servicesRepositoryProvider).bookings());

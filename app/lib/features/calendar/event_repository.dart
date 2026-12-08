import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/acting_for.dart';
import 'event_model.dart';

class EventRepository {
  final SupabaseClient _db;
  final String? _owner; // titulaire géré (null = moi)
  EventRepository(this._db, this._owner);
  String get _effectiveOwner => _owner ?? _db.auth.currentUser!.id;

  /// Rendez-vous à venir. La RLS limite déjà aux données autorisées.
  Future<List<CalendarEvent>> upcoming({int limit = 50}) async {
    final rows = await _db
        .from('events')
        .select()
        .eq('owner_id', _effectiveOwner)
        .gte('starts_at', DateTime.now().toUtc().toIso8601String())
        .order('starts_at')
        .limit(limit);
    return rows.map<CalendarEvent>(CalendarEvent.fromMap).toList();
  }

  Future<void> add({
    required EventKind kind,
    required String title,
    required DateTime startsAt,
    String? location,
    String? notes,
    required List<int> reminderOffsets,
    String? ownerId, // titulaire ; par défaut l'utilisateur connecté
  }) async {
    final uid = _db.auth.currentUser!.id;
    final row = await _db.from('events').insert({
      'owner_id': ownerId ?? _effectiveOwner,
      'created_by': uid,
      'kind': kind.db,
      'title': title,
      'starts_at': startsAt.toUtc().toIso8601String(),
      'location': location,
      'notes': notes,
    }).select('id').single();

    if (reminderOffsets.isNotEmpty) {
      await _db.from('reminders').insert([
        for (final m in reminderOffsets)
          {'event_id': row['id'], 'offset_minutes': m},
      ]);
    }
  }

  Future<void> delete(String id) => _db.from('events').delete().eq('id', id);
}

final eventRepositoryProvider =
    Provider((ref) => EventRepository(Supabase.instance.client, ref.watch(actingOwnerProvider)?.id));

final upcomingEventsProvider = FutureProvider.autoDispose<List<CalendarEvent>>(
    (ref) => ref.watch(eventRepositoryProvider).upcoming());

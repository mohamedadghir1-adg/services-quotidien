import 'package:flutter/material.dart' show TimeOfDay;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/acting_for.dart';
import 'med_models.dart';

class MedRepository {
  final SupabaseClient _db;
  final String? _owner;
  MedRepository(this._db, this._owner);
  String get _o => _owner ?? _db.auth.currentUser!.id;

  Future<List<Medication>> medications() async {
    final rows = await _db
        .from('medications').select('*, medication_schedules(*)')
        .eq('owner_id', _o).order('name');
    return rows.map<Medication>(Medication.fromMap).toList();
  }

  Future<List<Dose>> todayDoses(List<Medication> meds) async {
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, now.day);
    final end = DateTime(now.year, now.month, now.day + 1);
    final ids = [for (final m in meds) for (final s in m.schedules) s.id];
    if (ids.isEmpty) return [];
    final rows = await _db
        .from('medication_intakes').select('schedule_id, planned_at, taken_at')
        .inFilter('schedule_id', ids)
        .gte('planned_at', start.toUtc().toIso8601String())
        .lt('planned_at', end.toUtc().toIso8601String());
    final doses = <Dose>[];
    for (final m in meds) {
      for (final s in m.schedules.where((s) => s.days.contains(now.weekday))) {
        final planned = DateTime(start.year, start.month, start.day, s.hour, s.minute);
        DateTime? taken;
        for (final r in rows) {
          if (r['schedule_id'] == s.id &&
              DateTime.parse(r['planned_at']).isAtSameMomentAs(planned) &&
              r['taken_at'] != null) {
            taken = DateTime.parse(r['taken_at']).toLocal();
          }
        }
        doses.add(Dose(m, s, planned, taken));
      }
    }
    doses.sort((a, b) => a.plannedAt.compareTo(b.plannedAt));
    return doses;
  }

  Future<void> markTaken(Dose d) => _db.from('medication_intakes').upsert({
        'schedule_id': d.sched.id,
        'planned_at': d.plannedAt.toUtc().toIso8601String(),
        'taken_at': DateTime.now().toUtc().toIso8601String(),
      }, onConflict: 'schedule_id,planned_at');

  Future<void> unmark(Dose d) => _db.from('medication_intakes').delete()
      .eq('schedule_id', d.sched.id)
      .eq('planned_at', d.plannedAt.toUtc().toIso8601String());

  Future<void> add({required String name, String? dosage, String? notes, required List<TimeOfDay> times}) async {
    final row = await _db.from('medications').insert({
      'owner_id': _o, 'name': name, 'dosage': dosage, 'notes': notes,
    }).select('id').single();
    if (times.isNotEmpty) {
      String two(int n) => n.toString().padLeft(2, '0');
      await _db.from('medication_schedules').insert([
        for (final t in times)
          {'medication_id': row['id'], 'time_of_day': '${two(t.hour)}:${two(t.minute)}:00',
           'days_of_week': [1, 2, 3, 4, 5, 6, 7]},
      ]);
    }
  }

  Future<void> delete(String id) => _db.from('medications').delete().eq('id', id);

  Future<List<IntakeRecord>> history() async {
    final rows = await _db
        .from('medication_intakes')
        .select('planned_at, taken_at, medication_schedules!inner(medications!inner(name, owner_id))')
        .eq('medication_schedules.medications.owner_id', _o)
        .not('taken_at', 'is', null)
        .order('planned_at', ascending: false)
        .limit(60);
    return rows.map<IntakeRecord>(IntakeRecord.new).toList();
  }
}

final medRepositoryProvider = Provider(
    (ref) => MedRepository(Supabase.instance.client, ref.watch(actingOwnerProvider)?.id));
final medicationsProvider = FutureProvider.autoDispose<List<Medication>>(
    (ref) => ref.watch(medRepositoryProvider).medications());
final todayDosesProvider = FutureProvider.autoDispose<List<Dose>>((ref) async {
  final meds = await ref.watch(medicationsProvider.future);
  return ref.watch(medRepositoryProvider).todayDoses(meds);
});
final intakeHistoryProvider = FutureProvider.autoDispose<List<IntakeRecord>>(
    (ref) => ref.watch(medRepositoryProvider).history());

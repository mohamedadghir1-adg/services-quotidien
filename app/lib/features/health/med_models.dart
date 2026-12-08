class Schedule {
  final String id;
  final int hour, minute;
  final List<int> days; // 1 = lundi ... 7 = dimanche
  Schedule.fromMap(Map<String, dynamic> m)
      : id = m['id'],
        hour = int.parse((m['time_of_day'] as String).substring(0, 2)),
        minute = int.parse((m['time_of_day'] as String).substring(3, 5)),
        days = [for (final d in (m['days_of_week'] as List)) d as int];
}

class Medication {
  final String id, name;
  final String? dosage, notes;
  final List<Schedule> schedules;
  Medication.fromMap(Map<String, dynamic> m)
      : id = m['id'], name = m['name'], dosage = m['dosage'], notes = m['notes'],
        schedules = [
          for (final s in (m['medication_schedules'] as List))
            Schedule.fromMap(Map<String, dynamic>.from(s))
        ];
}

class Dose {
  final Medication med;
  final Schedule sched;
  final DateTime plannedAt;
  final DateTime? takenAt;
  const Dose(this.med, this.sched, this.plannedAt, this.takenAt);
}

class IntakeRecord {
  final String medName;
  final DateTime plannedAt, takenAt;
  IntakeRecord(Map<String, dynamic> m)
      : medName = (m['medication_schedules']?['medications']?['name'] ?? 'Médicament') as String,
        plannedAt = DateTime.parse(m['planned_at']).toLocal(),
        takenAt = DateTime.parse(m['taken_at']).toLocal();
}

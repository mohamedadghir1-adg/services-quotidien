enum EventKind {
  medical('Médical', 'medical'),
  admin('Administratif', 'admin'),
  personal('Personnel', 'personal'),
  family('Familial', 'family'),
  delivery('Livraison', 'delivery'),
  homeService('Intervention à domicile', 'home_service');

  final String label;
  final String db;
  const EventKind(this.label, this.db);
  static EventKind fromDb(String v) =>
      EventKind.values.firstWhere((k) => k.db == v, orElse: () => EventKind.personal);
}

class CalendarEvent {
  final String id;
  final String ownerId;
  final EventKind kind;
  final String title;
  final DateTime startsAt;
  final String? location;
  final String? notes;

  const CalendarEvent({
    required this.id, required this.ownerId, required this.kind,
    required this.title, required this.startsAt, this.location, this.notes,
  });

  factory CalendarEvent.fromMap(Map<String, dynamic> m) => CalendarEvent(
        id: m['id'] as String,
        ownerId: m['owner_id'] as String,
        kind: EventKind.fromDb(m['kind'] as String),
        title: m['title'] as String,
        startsAt: DateTime.parse(m['starts_at'] as String).toLocal(),
        location: m['location'] as String?,
        notes: m['notes'] as String?,
      );
}

/// Rappels proposés (minutes avant le rendez-vous).
const reminderChoices = <int, String>{
  10080: 'Une semaine avant',
  1440: 'La veille',
  120: 'Deux heures avant',
  60: 'Une heure avant',
};

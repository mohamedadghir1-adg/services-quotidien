const permissionLabels = <String, String>{
  'view_calendar': 'Voir le calendrier',
  'edit_calendar': 'Ajouter des rendez-vous',
  'manage_shopping': 'Gérer les courses',
  'place_orders': 'Passer des commandes',
  'view_budget': 'Consulter le budget',
  'manage_health': 'Aider à gérer la santé',
};

Map<String, bool> _perms(dynamic raw) => {
      for (final e in (raw as Map).entries) e.key as String: e.value == true,
    };

class FamilyMember {
  final String id, email, status;
  final String? name;
  final Map<String, bool> perms;
  FamilyMember(Map<String, dynamic> m)
      : id = m['id'], email = m['email'] ?? '', status = m['status'],
        name = m['name'], perms = _perms(m['permissions']);
  bool get accepted => status == 'accepted';
}

class IncomingLink {
  final String id, ownerId, status;
  final String ownerName;
  final Map<String, bool> perms;
  IncomingLink(Map<String, dynamic> m)
      : id = m['id'], ownerId = m['owner_id'], status = m['status'],
        ownerName = (m['owner_name'] ?? 'Un proche') as String,
        perms = _perms(m['permissions']);
  bool get accepted => status == 'accepted';
}

class ActivityRow {
  final DateTime at;
  final String table, action;
  final String actor;
  ActivityRow(Map<String, dynamic> m)
      : at = DateTime.parse(m['at']).toLocal(),
        table = m['table_name'], action = m['action'],
        actor = (m['actor_name'] ?? 'Un proche') as String;

  static const _tables = {
    'events': 'un rendez-vous', 'orders': 'une commande', 'medications': 'un médicament',
    'health_claims': 'un remboursement', 'benefit_usages': 'une prestation de mutuelle',
    'user_insurance': 'une mutuelle', 'service_bookings': 'un service à domicile',
    'support_grants': 'un accès conseiller', 'family_links': 'les autorisations',
  };

  String get text {
    final verb = switch (action) { 'INSERT' => 'a ajouté', 'UPDATE' => 'a modifié', _ => 'a supprimé' };
    String two(int n) => n.toString().padLeft(2, '0');
    return '$actor $verb ${_tables[table] ?? table} · ${at.day}/${at.month} à ${two(at.hour)}h${two(at.minute)}';
  }
}

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Rôle du compte connecté (owner, advisor, admin, super_admin).
/// Sert uniquement à afficher/masquer des écrans : la sécurité réelle est côté base de données.
final myRoleProvider = FutureProvider.autoDispose<String>((ref) async {
  final db = Supabase.instance.client;
  final uid = db.auth.currentUser?.id;
  if (uid == null) return 'owner';
  final r = await db.from('profiles').select('role').eq('id', uid).single();
  return r['role'] as String;
});

bool isStaffRole(String r) => r == 'advisor' || r == 'admin' || r == 'super_admin';
bool isAdminRole(String r) => r == 'admin' || r == 'super_admin';

const roleLabels = {
  'owner': 'Utilisateur',
  'advisor': 'Conseiller',
  'admin': 'Administrateur',
  'super_admin': 'Super administrateur',
};

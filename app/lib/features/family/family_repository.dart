import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'family_models.dart';

class FamilyOverview {
  final List<FamilyMember> mine;
  final List<IncomingLink> incoming;
  const FamilyOverview(this.mine, this.incoming);
}

class FamilyRepository {
  final SupabaseClient _db;
  FamilyRepository(this._db);

  Future<FamilyOverview> overview() async {
    final r = Map<String, dynamic>.from(await _db.rpc('family_overview') as Map);
    return FamilyOverview(
      [for (final m in r['mine'] as List) FamilyMember(Map<String, dynamic>.from(m))],
      [for (final m in r['incoming'] as List) IncomingLink(Map<String, dynamic>.from(m))],
    );
  }

  Future<List<ActivityRow>> activity() async {
    final r = await _db.rpc('family_activity') as List;
    return [for (final m in r) ActivityRow(Map<String, dynamic>.from(m))];
  }

  Future<void> invite(String email) => _db.rpc('invite_family_member', params: {'p_email': email});
  Future<void> respond(String link, bool accept) =>
      _db.rpc('respond_family_invite', params: {'p_link': link, 'p_accept': accept});
  Future<void> setPermissions(String link, Map<String, bool> perms) =>
      _db.rpc('set_family_permissions', params: {'p_link': link, 'p_perms': perms});
  Future<void> remove(String link) => _db.rpc('remove_family_link', params: {'p_link': link});
}

final familyRepositoryProvider = Provider((ref) => FamilyRepository(Supabase.instance.client));
final familyOverviewProvider = FutureProvider.autoDispose<FamilyOverview>(
    (ref) => ref.watch(familyRepositoryProvider).overview());
final familyActivityProvider = FutureProvider.autoDispose<List<ActivityRow>>(
    (ref) => ref.watch(familyRepositoryProvider).activity());

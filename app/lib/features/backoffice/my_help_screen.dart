import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/ui.dart';
import '../health/health_utils.dart';
import 'backoffice_repository.dart';
import 'support_labels.dart';

class _MyHelp {
  final List<Json> requests, grants;
  const _MyHelp(this.requests, this.grants);
}

final _myHelpProvider = FutureProvider.autoDispose<_MyHelp>((ref) async {
  final db = Supabase.instance.client;
  final uid = db.auth.currentUser!.id;
  final r = await db.from('support_requests').select('id, type, message, status, created_at')
      .eq('owner_id', uid).order('created_at', ascending: false).limit(30);
  final g = await db.from('support_grants').select('id, request_id, scopes, expires_at')
      .eq('owner_id', uid).isFilter('revoked_at', null)
      .gt('expires_at', DateTime.now().toUtc().toIso8601String());
  return _MyHelp([for (final m in r) Json.from(m)], [for (final m in g) Json.from(m)]);
});

/// Côté personne aidée : suivre ses demandes et contrôler ce que le conseiller peut voir.
class MyHelpScreen extends ConsumerWidget {
  const MyHelpScreen({super.key});

  Future<void> _grant(BuildContext c, WidgetRef ref, Json req) async {
    final scopes = <String>{'calendar'};
    int hours = 4;
    final ok = await showDialog<bool>(
      context: c,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('Autoriser mon conseiller'),
          content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('Il pourra voir et modifier uniquement ce que vous cochez, pendant la durée choisie.',
                style: TextStyle(fontSize: 17)),
            for (final e in scopeLabels.entries)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(e.value, style: const TextStyle(fontSize: 19)),
                value: scopes.contains(e.key),
                onChanged: (v) => setS(() => v == true ? scopes.add(e.key) : scopes.remove(e.key)),
              ),
            DropdownButtonFormField<int>(
              value: hours,
              style: TextStyle(fontSize: 19, color: Theme.of(ctx).colorScheme.onSurface),
              items: const [
                DropdownMenuItem(value: 1, child: Text('Pendant 1 heure')),
                DropdownMenuItem(value: 4, child: Text('Pendant 4 heures')),
                DropdownMenuItem(value: 24, child: Text('Pendant 24 heures')),
              ],
              onChanged: (v) => setS(() => hours = v ?? hours),
            ),
          ])),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler', style: TextStyle(fontSize: 19))),
            TextButton(onPressed: scopes.isEmpty ? null : () => Navigator.pop(ctx, true),
                child: const Text('Autoriser', style: TextStyle(fontSize: 19))),
          ],
        ),
      ),
    );
    if (ok != true || !c.mounted) return;
    try {
      await ref.read(backofficeRepositoryProvider).grant(req['id'], scopes.toList(), hours);
      ref.invalidate(_myHelpProvider);
      if (c.mounted) toast(c, 'Accès accordé. Vous pouvez le retirer à tout moment.');
    } catch (_) {
      if (c.mounted) toast(c, 'Impossible : un conseiller doit d\'abord prendre votre demande en charge.');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(_myHelpProvider);
    final repo = ref.read(backofficeRepositoryProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Mes demandes d\'aide')),
      body: data.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => const Center(child: Text('Indisponible.', style: TextStyle(fontSize: 20))),
        data: (d) => d.requests.isEmpty
            ? const Center(child: Text('Aucune demande pour le moment.', style: TextStyle(fontSize: 21)))
            : ListView(padding: const EdgeInsets.all(16), children: [
                for (final r in d.requests)
                  Builder(builder: (context) {
                    final grants = d.grants.where((g) => g['request_id'] == r['id']).toList();
                    final active = r['status'] == 'assigned' || r['status'] == 'in_progress';
                    return Card(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(supportTypeLabels[r['type']] ?? r['type'],
                              style: const TextStyle(fontSize: 21, fontWeight: FontWeight.bold)),
                          Text('${supportStatusLabels[r['status']] ?? r['status']} · '
                              '${dateFr(DateTime.parse(r['created_at']).toLocal())}',
                              style: const TextStyle(fontSize: 18)),
                          for (final g in grants)
                            Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: Row(children: [
                                Expanded(child: Text(
                                    'Accès accordé : ${[for (final s in (g['scopes'] as List)) (scopeLabels[s] ?? s)].join(', ')}'
                                    ' jusqu\'à ${timeFr(DateTime.parse(g['expires_at']).toLocal())}',
                                    style: const TextStyle(fontSize: 17))),
                                TextButton(
                                  onPressed: () async {
                                    try {
                                      await repo.revokeGrant(g['id']);
                                      ref.invalidate(_myHelpProvider);
                                    } catch (_) {
                                      if (context.mounted) toast(context, 'Action impossible.');
                                    }
                                  },
                                  child: const Text('Retirer', style: TextStyle(fontSize: 18)),
                                ),
                              ]),
                            ),
                          const SizedBox(height: 8),
                          Wrap(spacing: 8, runSpacing: 8, children: [
                            if (active && grants.isEmpty)
                              FilledButton(
                                style: FilledButton.styleFrom(minimumSize: const Size(220, 52)),
                                onPressed: () => _grant(context, ref, r),
                                child: const Text('Autoriser mon conseiller', style: TextStyle(fontSize: 18))),
                            if (r['status'] != 'closed' && r['status'] != 'resolved')
                              OutlinedButton(
                                onPressed: () async {
                                  if (!await confirmDialog(context, 'Fermer cette demande ?')) return;
                                  try {
                                    await repo.closeMine(r['id']);
                                    ref.invalidate(_myHelpProvider);
                                  } catch (_) {
                                    if (context.mounted) toast(context, 'Action impossible.');
                                  }
                                },
                                child: const Text('Fermer la demande', style: TextStyle(fontSize: 18))),
                          ]),
                        ]),
                      ),
                    );
                  }),
              ]),
      ),
    );
  }
}

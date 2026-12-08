import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/acting_for.dart';
import '../../core/role.dart';
import '../../core/ui.dart';
import '../health/health_utils.dart';
import '../shopping/cart.dart';
import 'backoffice_repository.dart';
import 'support_labels.dart';

class SupportQueueScreen extends ConsumerWidget {
  const SupportQueueScreen({super.key});

  Future<void> _act(BuildContext c, WidgetRef ref, Future<void> Function() f) async {
    try {
      await f();
      ref.invalidate(queueProvider);
      ref.invalidate(advisorGrantsProvider);
    } catch (_) {
      if (c.mounted) toast(c, 'Action impossible (demande déjà prise ou accès refusé).');
    }
  }

  Future<void> _update(BuildContext c, WidgetRef ref, Json it) async {
    String status = 'in_progress';
    final summary = TextEditingController();
    const options = {
      'in_progress': 'En cours',
      'resolved': 'Résolue (retire l\'accès aux données)',
      'closed': 'Clôturée (retire l\'accès aux données)',
      'open': 'Remettre en attente (libère la demande)',
    };
    final ok = await showDialog<bool>(
      context: c,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('Mettre à jour'),
          content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
            DropdownButtonFormField<String>(
              value: status, isExpanded: true,
              style: TextStyle(fontSize: 18, color: Theme.of(ctx).colorScheme.onSurface),
              items: [for (final e in options.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
              onChanged: (v) => setS(() => status = v ?? status),
            ),
            const SizedBox(height: 12),
            TextField(controller: summary, maxLines: 3, style: const TextStyle(fontSize: 18),
                decoration: const InputDecoration(labelText: 'Compte rendu de l\'intervention')),
          ])),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Annuler', style: TextStyle(fontSize: 19))),
            TextButton(onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Enregistrer', style: TextStyle(fontSize: 19))),
          ],
        ),
      ),
    );
    if (ok == true && c.mounted) {
      await _act(c, ref, () => ref.read(backofficeRepositoryProvider)
          .updateRequest(it['id'], status, summary.text));
    }
  }

  Future<void> _history(BuildContext c, WidgetRef ref, Json it) async {
    List<Json> rows = [];
    try { rows = await ref.read(backofficeRepositoryProvider).history(it['id']); } catch (_) {}
    if (!c.mounted) return;
    showDialog(
      context: c,
      builder: (ctx) => AlertDialog(
        title: const Text('Historique'),
        content: SizedBox(width: double.maxFinite, child: rows.isEmpty
            ? const Text('Aucune intervention.', style: TextStyle(fontSize: 18))
            : ListView(shrinkWrap: true, children: [
                for (final r in rows)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(r['summary'] ?? '', style: const TextStyle(fontSize: 18)),
                    subtitle: Text('${r['advisor'] ?? 'Conseiller'} · ${dateFr(DateTime.parse(r['at']).toLocal())} '
                        '${timeFr(DateTime.parse(r['at']).toLocal())}'),
                  ),
              ])),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx),
            child: const Text('Fermer', style: TextStyle(fontSize: 19)))],
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final queue = ref.watch(queueProvider);
    final grants = ref.watch(advisorGrantsProvider);
    final admin = isAdminRole(ref.watch(myRoleProvider).valueOrNull ?? 'advisor');
    final repo = ref.read(backofficeRepositoryProvider);
    const h = TextStyle(fontSize: 24, fontWeight: FontWeight.bold);
    return Scaffold(
      appBar: AppBar(title: const Text('Demandes d\'aide')),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(advisorGrantsProvider);
          ref.invalidate(queueProvider);
          await ref.read(queueProvider.future);
        },
        child: ListView(padding: const EdgeInsets.all(16), children: [
          grants.maybeWhen(
            data: (gs) => gs.isEmpty ? const SizedBox.shrink() : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Accès accordés par les personnes', style: h),
                for (final g in gs)
                  Card(
                    color: Colors.blue.shade50,
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(g['owner_name'] ?? 'Personne aidée',
                            style: const TextStyle(fontSize: 21, fontWeight: FontWeight.bold, color: Colors.black87)),
                        Text('Accès : ${[for (final s in (g['scopes'] as List)) (scopeLabels[s] ?? s)].join(', ')}\n'
                            'Jusqu\'à ${timeFr(DateTime.parse(g['expires_at']).toLocal())} '
                            '(${dateFr(DateTime.parse(g['expires_at']).toLocal())})',
                            style: const TextStyle(fontSize: 17, color: Colors.black87)),
                        const SizedBox(height: 8),
                        FilledButton(
                          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
                          onPressed: () {
                            ref.read(cartProvider.notifier).clear();
                            ref.read(actingOwnerProvider.notifier).state =
                                ActingFor(g['owner_id'], g['owner_name'] ?? 'Personne aidée');
                            context.go('/');
                          },
                          child: const Text('Intervenir sur son compte', style: TextStyle(fontSize: 19)),
                        ),
                      ]),
                    ),
                  ),
                const SizedBox(height: 20),
              ],
            ),
            orElse: () => const SizedBox.shrink(),
          ),
          const Text('Demandes à traiter', style: h),
          const SizedBox(height: 8),
          queue.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (_, __) => const Text('Accès refusé ou liste indisponible.', style: TextStyle(fontSize: 18)),
            data: (items) => items.isEmpty
                ? const Text('Aucune demande en cours.', style: TextStyle(fontSize: 19))
                : Column(children: [
                    for (final it in items)
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(it['owner_name'] ?? 'Utilisateur',
                                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                            Text(supportTypeLabels[it['type']] ?? it['type'], style: const TextStyle(fontSize: 19)),
                            if ((it['message'] ?? '').toString().isNotEmpty)
                              Text('« ${it['message']} »', style: const TextStyle(fontSize: 17)),
                            Text('${supportStatusLabels[it['status']] ?? it['status']} · '
                                '${dateFr(DateTime.parse(it['created_at']).toLocal())} '
                                '${timeFr(DateTime.parse(it['created_at']).toLocal())}',
                                style: const TextStyle(fontSize: 16)),
                            if (it['assigned_to_me'] != true && it['assigned_name'] != null)
                              Text('Pris en charge par ${it['assigned_name']}', style: const TextStyle(fontSize: 16)),
                            const SizedBox(height: 8),
                            Wrap(spacing: 8, runSpacing: 8, children: [
                              if (it['status'] == 'open')
                                FilledButton(
                                  style: FilledButton.styleFrom(minimumSize: const Size(200, 52)),
                                  onPressed: () => _act(context, ref, () => repo.take(it['id'])),
                                  child: const Text('Prendre en charge', style: TextStyle(fontSize: 18))),
                              if (it['phone'] != null && it['phone'].toString().isNotEmpty)
                                OutlinedButton.icon(
                                  icon: const Icon(Icons.call),
                                  label: Text(it['phone'], style: const TextStyle(fontSize: 18)),
                                  onPressed: () => launchUrl(Uri.parse(
                                      'tel:${it['phone'].toString().replaceAll(RegExp(r'[^0-9+]'), '')}')),
                                ),
                              if (it['assigned_to_me'] == true || admin)
                                OutlinedButton(
                                  onPressed: () => _update(context, ref, it),
                                  child: const Text('Mettre à jour', style: TextStyle(fontSize: 18))),
                              OutlinedButton(
                                onPressed: () => _history(context, ref, it),
                                child: const Text('Historique', style: TextStyle(fontSize: 18))),
                            ]),
                          ]),
                        ),
                      ),
                  ]),
          ),
        ]),
      ),
    );
  }
}

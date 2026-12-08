import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/ui.dart';
import '../complaints/complaints_repository.dart' show complaintStatusLabels;
import '../health/health_utils.dart';
import 'backoffice_repository.dart';

class AdminComplaintsScreen extends ConsumerStatefulWidget {
  const AdminComplaintsScreen({super.key});
  @override
  ConsumerState<AdminComplaintsScreen> createState() => _AdminComplaintsScreenState();
}

class _AdminComplaintsScreenState extends ConsumerState<AdminComplaintsScreen> {
  String? _filter = 'open';
  late Future<List<Json>> _f = _load();
  Future<List<Json>> _load() => ref.read(backofficeRepositoryProvider).complaints(_filter);

  String _err(Object e) => e.toString().contains('response_required')
      ? 'Une réponse est obligatoire pour clôturer.'
      : 'Action impossible (réclamation déjà traitée ?).';

  Future<void> _answer(Json c) async {
    String status = 'resolved';
    final resp = TextEditingController(text: c['response']?.toString() ?? '');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('Répondre'),
          content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
            DropdownButtonFormField<String>(
              value: status, isExpanded: true,
              style: TextStyle(fontSize: 18, color: Theme.of(ctx).colorScheme.onSurface),
              items: const [
                DropdownMenuItem(value: 'in_progress', child: Text('En cours d\'examen')),
                DropdownMenuItem(value: 'resolved', child: Text('Traitée')),
                DropdownMenuItem(value: 'rejected', child: Text('Refusée')),
              ],
              onChanged: (v) => setS(() => status = v ?? status),
            ),
            const SizedBox(height: 12),
            TextField(controller: resp, maxLines: 4, style: const TextStyle(fontSize: 18),
                decoration: const InputDecoration(labelText: 'Réponse visible par la personne')),
          ])),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler', style: TextStyle(fontSize: 19))),
            TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Envoyer', style: TextStyle(fontSize: 19))),
          ],
        ),
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(backofficeRepositoryProvider).answerComplaint(c['id'], status, resp.text);
      ref.invalidate(adminOverviewProvider);
      setState(() => _f = _load());
    } catch (e) {
      if (mounted) toast(context, _err(e));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Réclamations')),
        body: Column(children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: DropdownButtonFormField<String?>(
              value: _filter, isExpanded: true,
              decoration: const InputDecoration(labelText: 'Afficher'),
              style: TextStyle(fontSize: 20, color: Theme.of(context).colorScheme.onSurface),
              items: [
                const DropdownMenuItem(value: null, child: Text('Toutes')),
                for (final e in complaintStatusLabels.entries) DropdownMenuItem(value: e.key, child: Text(e.value)),
              ],
              onChanged: (v) => setState(() { _filter = v; _f = _load(); }),
            ),
          ),
          Expanded(
            child: FutureBuilder<List<Json>>(
              future: _f,
              builder: (context, snap) {
                if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
                if (snap.hasError) return const Center(child: Text('Accès refusé ou indisponible.', style: TextStyle(fontSize: 19)));
                final list = snap.data!;
                if (list.isEmpty) return const Center(child: Text('Aucune réclamation.', style: TextStyle(fontSize: 20)));
                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                  itemCount: list.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (_, i) {
                    final c = list[i];
                    final open = c['status'] == 'open' || c['status'] == 'in_progress';
                    return Card(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(c['subject'], style: const TextStyle(fontSize: 21, fontWeight: FontWeight.bold)),
                          Text('${c['owner_name']} · ${dateFr(DateTime.parse(c['created_at']).toLocal())} · '
                              '${complaintStatusLabels[c['status']] ?? c['status']}'
                              '${c['merchant'] == null ? '' : ' · commande ${c['merchant']}'}',
                              style: const TextStyle(fontSize: 17)),
                          if (c['body'] != null) Text('« ${c['body']} »', style: const TextStyle(fontSize: 17)),
                          if (c['response'] != null) Text('Réponse : ${c['response']}', style: const TextStyle(fontSize: 17)),
                          if (open)
                            Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: FilledButton(
                                style: FilledButton.styleFrom(minimumSize: const Size(160, 52)),
                                onPressed: () => _answer(c),
                                child: const Text('Répondre', style: TextStyle(fontSize: 18))),
                            ),
                        ]),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ]),
      );
}

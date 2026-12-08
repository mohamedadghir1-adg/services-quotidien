import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/ui.dart';
import '../health/health_utils.dart';
import '../services/services_models.dart';
import '../shopping/shopping_models.dart' show euro;
import 'backoffice_repository.dart';

SupabaseClient get _db => Supabase.instance.client;

class AdminServicesScreen extends StatelessWidget {
  const AdminServicesScreen({super.key});
  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: 2,
        child: Scaffold(
          appBar: AppBar(
            title: const Text('Services à domicile'),
            bottom: const TabBar(tabs: [
              Tab(child: Text('Réservations', style: TextStyle(fontSize: 18))),
              Tab(child: Text('Prestataires', style: TextStyle(fontSize: 18))),
            ]),
          ),
          body: const TabBarView(children: [_BookingsTab(), _ProvidersTab()]),
        ),
      );
}

class _BookingsTab extends ConsumerStatefulWidget {
  const _BookingsTab();
  @override
  ConsumerState<_BookingsTab> createState() => _BookingsTabState();
}

class _BookingsTabState extends ConsumerState<_BookingsTab> {
  String? _filter = 'requested';
  late Future<List<Json>> _f = _load();
  Future<List<Json>> _load() => ref.read(backofficeRepositoryProvider).bookings(_filter);

  @override
  Widget build(BuildContext context) => Column(children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: DropdownButtonFormField<String?>(
            value: _filter, isExpanded: true,
            decoration: const InputDecoration(labelText: 'Afficher'),
            style: TextStyle(fontSize: 20, color: Theme.of(context).colorScheme.onSurface),
            items: [
              const DropdownMenuItem(value: null, child: Text('Toutes')),
              for (final e in bookingStatusLabels.entries) DropdownMenuItem(value: e.key, child: Text(e.value)),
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
              if (list.isEmpty) return const Center(child: Text('Aucune réservation.', style: TextStyle(fontSize: 20)));
              return ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                itemCount: list.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (_, i) {
                  final b = list[i];
                  final when = DateTime.parse(b['scheduled_at']).toLocal();
                  final open = b['status'] == 'requested' || b['status'] == 'confirmed';
                  return Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [
                          Expanded(child: Text('${b['provider']}', style: const TextStyle(fontSize: 21, fontWeight: FontWeight.bold))),
                          if (open)
                            PopupMenuButton<String>(
                              icon: const Icon(Icons.more_vert, size: 30),
                              onSelected: (s) async {
                                try {
                                  await ref.read(backofficeRepositoryProvider).setBookingStatus(b['id'], s);
                                  setState(() => _f = _load());
                                } catch (_) {
                                  if (context.mounted) toast(context, 'Changement impossible.');
                                }
                              },
                              itemBuilder: (_) => const [
                                PopupMenuItem(value: 'confirmed', child: Text('Confirmer')),
                                PopupMenuItem(value: 'done', child: Text('Marquer terminée')),
                                PopupMenuItem(value: 'cancelled', child: Text('Annuler')),
                              ],
                            ),
                        ]),
                        Text('${dateFr(when)} à ${timeFr(when)} · ${bookingStatusLabels[b['status']] ?? b['status']}',
                            style: const TextStyle(fontSize: 18)),
                        Text('Pour : ${b['owner_name']}', style: const TextStyle(fontSize: 18)),
                        if ((b['address'] ?? '').toString().isNotEmpty)
                          Text('Adresse : ${b['address']}', style: const TextStyle(fontSize: 17)),
                        if ((b['phone'] ?? '').toString().isNotEmpty)
                          Text('Téléphone : ${b['phone']}', style: const TextStyle(fontSize: 17)),
                        if ((b['notes'] ?? '').toString().isNotEmpty)
                          Text('« ${b['notes']} »', style: const TextStyle(fontSize: 17)),
                      ]),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ]);
}

class _ProvidersTab extends StatefulWidget {
  const _ProvidersTab();
  @override
  State<_ProvidersTab> createState() => _ProvidersTabState();
}

class _ProvidersTabState extends State<_ProvidersTab> {
  late Future<List<Map<String, dynamic>>> _f = _load();
  Future<List<Map<String, dynamic>>> _load() => _db.from('providers').select().order('category').order('name');
  void _reload() => setState(() => _f = _load());

  Future<void> _edit([Map<String, dynamic>? p]) async {
    final name = TextEditingController(text: p?['name']);
    final descr = TextEditingController(text: p?['description']);
    final rate = TextEditingController(
        text: p?['hourly_rate_cents'] == null ? '' : ((p!['hourly_rate_cents'] as int) / 100).toStringAsFixed(2));
    final rating = TextEditingController(text: p?['rating']?.toString() ?? '');
    String cat = p?['category'] ?? serviceCategories.first.key;
    bool demo = p?['is_demo'] ?? false;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: Text(p == null ? 'Nouveau prestataire' : 'Modifier le prestataire'),
          content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: name, style: const TextStyle(fontSize: 19), decoration: const InputDecoration(labelText: 'Nom')),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              value: cat, isExpanded: true,
              style: TextStyle(fontSize: 18, color: Theme.of(ctx).colorScheme.onSurface),
              items: [for (final c in serviceCategories) DropdownMenuItem(value: c.key, child: Text(c.label))],
              onChanged: (v) => setS(() => cat = v ?? cat),
            ),
            const SizedBox(height: 10),
            TextField(controller: descr, style: const TextStyle(fontSize: 19), decoration: const InputDecoration(labelText: 'Description')),
            const SizedBox(height: 10),
            TextField(controller: rate, style: const TextStyle(fontSize: 19),
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Tarif horaire', suffixText: '€')),
            const SizedBox(height: 10),
            TextField(controller: rating, style: const TextStyle(fontSize: 19),
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Note sur 5 (facultatif)')),
            SwitchListTile(contentPadding: EdgeInsets.zero,
                title: const Text('Prestataire de démonstration', style: TextStyle(fontSize: 18)),
                value: demo, onChanged: (v) => setS(() => demo = v)),
          ])),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler', style: TextStyle(fontSize: 19))),
            TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Enregistrer', style: TextStyle(fontSize: 19))),
          ],
        ),
      ),
    );
    if (ok != true) return;
    final cents = parseEuros(rate.text);
    final r = rating.text.trim().isEmpty ? null : double.tryParse(rating.text.replaceAll(',', '.'));
    if (name.text.trim().isEmpty || (rate.text.trim().isNotEmpty && cents == null) ||
        (rating.text.trim().isNotEmpty && (r == null || r < 0 || r > 5))) {
      if (mounted) toast(context, 'Vérifiez le nom, le tarif et la note (0 à 5).');
      return;
    }
    final row = {
      'name': name.text.trim(), 'category': cat,
      'description': descr.text.trim().isEmpty ? null : descr.text.trim(),
      'hourly_rate_cents': cents, 'rating': r, 'is_demo': demo,
    };
    try {
      if (p == null) {
        await _db.from('providers').insert(row);
      } else {
        await _db.from('providers').update(row).eq('id', p['id']);
      }
      _reload();
    } catch (_) {
      if (mounted) toast(context, 'Enregistrement impossible.');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: FutureBuilder<List<Map<String, dynamic>>>(
          future: _f,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
            if (snap.hasError) return const Center(child: Text('Accès refusé ou indisponible.', style: TextStyle(fontSize: 19)));
            final list = snap.data!;
            return ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 110),
              itemCount: list.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (_, i) {
                final p = list[i];
                return Card(
                  child: ListTile(
                    contentPadding: const EdgeInsets.all(12),
                    title: Text(p['name'], style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                    subtitle: Text('${categoryOf(p['category']).label}'
                        '${p['hourly_rate_cents'] == null ? '' : ' · ${euro(p['hourly_rate_cents'] as int)}/h'}'
                        '${p['is_demo'] == true ? ' · démo' : ''}', style: const TextStyle(fontSize: 16)),
                    onTap: () => _edit(p),
                    trailing: Switch(
                      value: p['is_active'] == true,
                      onChanged: (v) async {
                        try {
                          await _db.from('providers').update({'is_active': v}).eq('id', p['id']);
                          _reload();
                        } catch (_) {
                          if (context.mounted) toast(context, 'Modification impossible.');
                        }
                      },
                    ),
                  ),
                );
              },
            );
          },
        ),
        floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
        floatingActionButton: SizedBox(
          height: 64,
          child: FloatingActionButton.extended(
            icon: const Icon(Icons.add, size: 30),
            label: const Text('Ajouter un prestataire', style: TextStyle(fontSize: 20)),
            onPressed: () => _edit(),
          ),
        ),
      );
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/ui.dart';
import '../health/health_utils.dart';
import '../shopping/shopping_models.dart' show euro;
import 'backoffice_repository.dart';
import 'support_labels.dart';

class AdminOrdersScreen extends ConsumerStatefulWidget {
  const AdminOrdersScreen({super.key});
  @override
  ConsumerState<AdminOrdersScreen> createState() => _AdminOrdersScreenState();
}

class _AdminOrdersScreenState extends ConsumerState<AdminOrdersScreen> {
  String? _filter = 'placed';

  @override
  Widget build(BuildContext context) {
    final orders = ref.watch(adminOrdersProvider(_filter));
    return Scaffold(
      appBar: AppBar(title: const Text('Commandes')),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: DropdownButtonFormField<String?>(
            value: _filter, isExpanded: true,
            decoration: const InputDecoration(labelText: 'Afficher'),
            style: TextStyle(fontSize: 20, color: Theme.of(context).colorScheme.onSurface),
            items: [
              const DropdownMenuItem(value: null, child: Text('Toutes')),
              for (final e in orderStatusLabels.entries) DropdownMenuItem(value: e.key, child: Text(e.value)),
            ],
            onChanged: (v) => setState(() => _filter = v),
          ),
        ),
        Expanded(
          child: orders.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (_, __) => const Center(child: Text('Accès refusé ou liste indisponible.', style: TextStyle(fontSize: 19))),
            data: (list) => list.isEmpty
                ? const Center(child: Text('Aucune commande.', style: TextStyle(fontSize: 20)))
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                    itemCount: list.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (_, i) {
                      final o = list[i];
                      final slot = o['slot_start'] == null ? null : DateTime.parse(o['slot_start']).toLocal();
                      return Card(
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Row(children: [
                              Expanded(child: Text('${o['merchant']} · ${euro(o['total_cents'] as int)}',
                                  style: const TextStyle(fontSize: 21, fontWeight: FontWeight.bold))),
                              PopupMenuButton<String>(
                                tooltip: 'Changer le statut', icon: const Icon(Icons.more_vert, size: 30),
                                onSelected: (s) async {
                                  try {
                                    await ref.read(backofficeRepositoryProvider).setOrderStatus(o['id'], s);
                                    ref.invalidate(adminOrdersProvider);
                                  } catch (_) {
                                    if (context.mounted) toast(context, 'Changement impossible.');
                                  }
                                },
                                itemBuilder: (_) => [
                                  for (final e in orderStatusLabels.entries)
                                    PopupMenuItem(value: e.key, child: Text(e.value)),
                                ],
                              ),
                            ]),
                            Text('Pour : ${o['owner_name']}', style: const TextStyle(fontSize: 18)),
                            Text('Statut : ${orderStatusLabels[o['status']] ?? o['status']}',
                                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
                            if (o['delivery_address'] != null)
                              Text('Adresse : ${o['delivery_address']}', style: const TextStyle(fontSize: 17)),
                            if (slot != null)
                              Text('Créneau : ${dateFr(slot)} à ${timeFr(slot)}', style: const TextStyle(fontSize: 17)),
                          ]),
                        ),
                      );
                    },
                  ),
          ),
        ),
      ]),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/ui.dart';
import '../calendar/event_repository.dart';
import '../health/health_utils.dart';
import 'services_models.dart';
import 'services_repository.dart';

class MyBookingsScreen extends ConsumerWidget {
  const MyBookingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(myBookingsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Mes réservations')),
      body: data.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => const Center(child: Text('Réservations indisponibles.', style: TextStyle(fontSize: 20))),
        data: (list) => list.isEmpty
            ? const Center(child: Text('Aucune réservation pour le moment.', style: TextStyle(fontSize: 21)))
            : RefreshIndicator(
                onRefresh: () async => ref.refresh(myBookingsProvider.future),
                child: ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: list.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (_, i) {
                    final b = list[i];
                    final cat = categoryOf(b.category);
                    return Card(
                      color: b.status == 'confirmed' ? Colors.green.shade50 : null,
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Row(children: [
                            Icon(cat.icon, size: 34, color: cat.color),
                            const SizedBox(width: 10),
                            Expanded(child: Text(b.providerName,
                                style: const TextStyle(fontSize: 21, fontWeight: FontWeight.bold, color: Colors.black87))),
                          ]),
                          Text('${dateFr(b.scheduledAt)} à ${timeFr(b.scheduledAt)}',
                              style: const TextStyle(fontSize: 19, color: Colors.black87)),
                          Text(bookingStatusLabels[b.status] ?? b.status,
                              style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w600, color: Colors.black87)),
                          if (b.notes != null)
                            Text('« ${b.notes} »', style: const TextStyle(fontSize: 16, color: Colors.black87)),
                          if (b.cancellable)
                            Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: OutlinedButton(
                                onPressed: () async {
                                  if (!await confirmDialog(context, 'Annuler cette réservation ?')) return;
                                  try {
                                    await ref.read(servicesRepositoryProvider).cancel(b.id);
                                    ref.invalidate(myBookingsProvider);
                                    ref.invalidate(upcomingEventsProvider);
                                  } catch (_) {
                                    if (context.mounted) toast(context, 'Annulation impossible.');
                                  }
                                },
                                child: const Text('Annuler', style: TextStyle(fontSize: 18)),
                              ),
                            ),
                        ]),
                      ),
                    );
                  },
                ),
              ),
      ),
    );
  }
}

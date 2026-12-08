import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'event_model.dart';
import 'event_repository.dart';
import 'add_event_screen.dart';

String formatDateTime(DateTime d) {
  const jours = ['lundi','mardi','mercredi','jeudi','vendredi','samedi','dimanche'];
  const mois = ['janvier','février','mars','avril','mai','juin','juillet',
                'août','septembre','octobre','novembre','décembre'];
  String two(int n) => n.toString().padLeft(2, '0');
  return '${jours[d.weekday - 1]} ${d.day} ${mois[d.month - 1]} à ${two(d.hour)}h${two(d.minute)}';
}

IconData iconFor(EventKind k) => switch (k) {
      EventKind.medical => Icons.medical_services,
      EventKind.admin => Icons.description,
      EventKind.personal => Icons.person,
      EventKind.family => Icons.family_restroom,
      EventKind.delivery => Icons.local_shipping,
      EventKind.homeService => Icons.home_repair_service,
    };

class CalendarScreen extends ConsumerWidget {
  const CalendarScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final events = ref.watch(upcomingEventsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Mon calendrier')),
      body: events.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => const Center(
            child: Text('Impossible de charger vos rendez-vous.',
                style: TextStyle(fontSize: 20))),
        data: (list) => list.isEmpty
            ? const Center(
                child: Padding(
                padding: EdgeInsets.all(24),
                child: Text('Aucun rendez-vous à venir.',
                    style: TextStyle(fontSize: 22)),
              ))
            : RefreshIndicator(
                onRefresh: () async => ref.refresh(upcomingEventsProvider.future),
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 120),
                  itemCount: list.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 12),
                  itemBuilder: (_, i) => _EventCard(list[i]),
                ),
              ),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      floatingActionButton: SizedBox(
        height: 64,
        child: FloatingActionButton.extended(
          icon: const Icon(Icons.add, size: 32),
          label: const Text('Ajouter un rendez-vous', style: TextStyle(fontSize: 20)),
          onPressed: () async {
            final added = await Navigator.of(context).push<bool>(
                MaterialPageRoute(builder: (_) => const AddEventScreen()));
            if (added == true) ref.invalidate(upcomingEventsProvider);
          },
        ),
      ),
    );
  }
}

class _EventCard extends ConsumerWidget {
  final CalendarEvent e;
  const _EventCard(this.e);

  @override
  Widget build(BuildContext context, WidgetRef ref) => Card(
        child: ListTile(
          contentPadding: const EdgeInsets.all(16),
          leading: Icon(iconFor(e.kind), size: 40),
          title: Text(e.title,
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
          subtitle: Text(
            '${formatDateTime(e.startsAt)}'
            '${e.location == null || e.location!.isEmpty ? '' : '\n${e.location}'}',
            style: const TextStyle(fontSize: 18),
          ),
          trailing: IconButton(
            tooltip: 'Supprimer',
            icon: const Icon(Icons.delete_outline, size: 30),
            onPressed: () async {
              final ok = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('Supprimer ce rendez-vous ?'),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('Non', style: TextStyle(fontSize: 20))),
                    TextButton(onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('Oui, supprimer', style: TextStyle(fontSize: 20))),
                  ],
                ),
              );
              if (ok == true) {
                await ref.read(eventRepositoryProvider).delete(e.id);
                ref.invalidate(upcomingEventsProvider);
              }
            },
          ),
        ),
      );
}

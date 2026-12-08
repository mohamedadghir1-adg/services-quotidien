import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'health_utils.dart';
import 'med_models.dart';
import 'med_repository.dart';

class MedicationsScreen extends ConsumerWidget {
  const MedicationsScreen({super.key});

  void _toast(BuildContext c, String m) => ScaffoldMessenger.of(c)
      .showSnackBar(SnackBar(content: Text(m, style: const TextStyle(fontSize: 18))));

  void _refresh(WidgetRef ref) {
    ref.invalidate(medicationsProvider);
    ref.invalidate(intakeHistoryProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final meds = ref.watch(medicationsProvider);
    final doses = ref.watch(todayDosesProvider);
    const h = TextStyle(fontSize: 24, fontWeight: FontWeight.bold);
    return Scaffold(
      appBar: AppBar(title: const Text('Mes médicaments'), actions: [
        IconButton(
          tooltip: 'Historique', iconSize: 32, icon: const Icon(Icons.history),
          onPressed: () => Navigator.push(context,
              MaterialPageRoute(builder: (_) => const _HistoryScreen())),
        ),
      ]),
      body: meds.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => const Center(child: Text('Médicaments indisponibles.', style: TextStyle(fontSize: 20))),
        data: (list) => ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 120), children: [
          const Text('Aujourd\'hui', style: h),
          const SizedBox(height: 8),
          doses.when(
            loading: () => const Padding(padding: EdgeInsets.all(8), child: CircularProgressIndicator()),
            error: (_, __) => const Text('Prises indisponibles.', style: TextStyle(fontSize: 18)),
            data: (ds) => ds.isEmpty
                ? const Text('Aucune prise prévue aujourd\'hui.', style: TextStyle(fontSize: 18))
                : Column(children: [for (final d in ds) _DoseCard(d)]),
          ),
          const SizedBox(height: 24),
          const Text('Mes médicaments', style: h),
          const SizedBox(height: 4),
          const Text('Ces informations sont saisies par vous. L\'application ne modifie jamais '
              'une ordonnance : suivez toujours les indications de votre médecin.',
              style: TextStyle(fontSize: 16)),
          const SizedBox(height: 8),
          if (list.isEmpty)
            const Text('Aucun médicament enregistré.', style: TextStyle(fontSize: 18)),
          for (final m in list)
            Card(
              child: ListTile(
                contentPadding: const EdgeInsets.all(14),
                title: Text(m.name, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                subtitle: Text([
                  if (m.dosage != null && m.dosage!.isNotEmpty) m.dosage!,
                  if (m.schedules.isNotEmpty)
                    'Prises : ${(m.schedules.toList()..sort((a, b) => (a.hour * 60 + a.minute) - (b.hour * 60 + b.minute))).map((s) => '${s.hour}h${s.minute.toString().padLeft(2, '0')}').join(', ')}',
                ].join('\n'), style: const TextStyle(fontSize: 18)),
                trailing: IconButton(
                  tooltip: 'Supprimer', iconSize: 30, icon: const Icon(Icons.delete_outline),
                  onPressed: () async {
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        title: Text('Supprimer ${m.name} ?'),
                        actions: [
                          TextButton(onPressed: () => Navigator.pop(ctx, false),
                              child: const Text('Non', style: TextStyle(fontSize: 19))),
                          TextButton(onPressed: () => Navigator.pop(ctx, true),
                              child: const Text('Oui', style: TextStyle(fontSize: 19))),
                        ],
                      ),
                    );
                    if (ok == true) {
                      try {
                        await ref.read(medRepositoryProvider).delete(m.id);
                        _refresh(ref);
                      } catch (_) {
                        if (context.mounted) _toast(context, 'Suppression impossible.');
                      }
                    }
                  },
                ),
              ),
            ),
        ]),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      floatingActionButton: SizedBox(
        height: 64,
        child: FloatingActionButton.extended(
          icon: const Icon(Icons.add, size: 32),
          label: const Text('Ajouter un médicament', style: TextStyle(fontSize: 20)),
          onPressed: () async {
            final added = await Navigator.push<bool>(
                context, MaterialPageRoute(builder: (_) => const _AddMedicationScreen()));
            if (added == true) _refresh(ref);
          },
        ),
      ),
    );
  }
}

class _DoseCard extends ConsumerWidget {
  final Dose d;
  const _DoseCard(this.d);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final taken = d.takenAt != null;
    final late = !taken && d.plannedAt.isBefore(DateTime.now());
    return Card(
      color: taken ? Colors.green.shade100 : late ? Colors.orange.shade100 : null,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(timeFr(d.plannedAt), style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold)),
            Text('${d.med.name}${d.med.dosage == null || d.med.dosage!.isEmpty ? '' : ' · ${d.med.dosage}'}',
                style: const TextStyle(fontSize: 20)),
            if (taken) Text('Pris à ${timeFr(d.takenAt!)}', style: const TextStyle(fontSize: 18)),
          ])),
          FilledButton(
            style: FilledButton.styleFrom(
                minimumSize: const Size(140, 60),
                backgroundColor: taken ? Colors.grey.shade700 : null),
            onPressed: () async {
              final repo = ref.read(medRepositoryProvider);
              try {
                await (taken ? repo.unmark(d) : repo.markTaken(d));
                ref.invalidate(todayDosesProvider);
                ref.invalidate(intakeHistoryProvider);
              } catch (_) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                      content: Text('Enregistrement impossible.', style: TextStyle(fontSize: 18))));
                }
              }
            },
            child: Text(taken ? 'Annuler' : 'J\'ai pris', style: const TextStyle(fontSize: 20)),
          ),
        ]),
      ),
    );
  }
}

class _AddMedicationScreen extends ConsumerStatefulWidget {
  const _AddMedicationScreen();
  @override
  ConsumerState<_AddMedicationScreen> createState() => _AddMedicationScreenState();
}

class _AddMedicationScreenState extends ConsumerState<_AddMedicationScreen> {
  final _name = TextEditingController();
  final _dosage = TextEditingController();
  final _notes = TextEditingController();
  final List<TimeOfDay> _times = [const TimeOfDay(hour: 8, minute: 0)];
  bool _busy = false;
  String? _error;

  Future<void> _addTime() async {
    final t = await showTimePicker(context: context, initialTime: const TimeOfDay(hour: 12, minute: 0));
    if (t != null && !_times.contains(t)) setState(() => _times.add(t));
  }

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) { setState(() => _error = 'Merci d\'indiquer le nom du médicament.'); return; }
    setState(() { _busy = true; _error = null; });
    try {
      await ref.read(medRepositoryProvider).add(
            name: _name.text.trim(),
            dosage: _dosage.text.trim().isEmpty ? null : _dosage.text.trim(),
            notes: _notes.text.trim().isEmpty ? null : _notes.text.trim(),
            times: _times);
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      setState(() { _busy = false; _error = 'Enregistrement impossible. Réessayez.'; });
    }
  }

  @override
  Widget build(BuildContext context) {
    const big = TextStyle(fontSize: 20);
    final sorted = [..._times]..sort((a, b) => (a.hour * 60 + a.minute) - (b.hour * 60 + b.minute));
    return Scaffold(
      appBar: AppBar(title: const Text('Nouveau médicament')),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        TextField(controller: _name, style: big, decoration: const InputDecoration(labelText: 'Nom du médicament')),
        const SizedBox(height: 16),
        TextField(controller: _dosage, style: big,
            decoration: const InputDecoration(labelText: 'Dose (ex. 1 comprimé) : facultatif')),
        const SizedBox(height: 16),
        TextField(controller: _notes, style: big, maxLines: 2,
            decoration: const InputDecoration(labelText: 'Notes (facultatif)')),
        const SizedBox(height: 20),
        const Text('Heures de prise (tous les jours)',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        Wrap(spacing: 10, runSpacing: 10, children: [
          for (final t in sorted)
            InputChip(
              label: Text(t.format(context), style: const TextStyle(fontSize: 20)),
              onDeleted: () => setState(() => _times.remove(t)),
            ),
        ]),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(56)),
          icon: const Icon(Icons.add_alarm),
          label: const Text('Ajouter une heure', style: big),
          onPressed: _addTime,
        ),
        const SizedBox(height: 12),
        const Text('Les rappels sonores arriveront avec les notifications (étape suivante).',
            style: TextStyle(fontSize: 16)),
        if (_error != null)
          Padding(padding: const EdgeInsets.only(top: 12),
              child: Text(_error!, style: const TextStyle(color: Colors.red, fontSize: 18))),
        const SizedBox(height: 16),
        FilledButton(onPressed: _busy ? null : _save, child: const Text('Enregistrer')),
      ]),
    );
  }
}

class _HistoryScreen extends ConsumerWidget {
  const _HistoryScreen();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final h = ref.watch(intakeHistoryProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Historique des prises')),
      body: h.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => const Center(child: Text('Historique indisponible.', style: TextStyle(fontSize: 20))),
        data: (list) => list.isEmpty
            ? const Center(child: Text('Aucune prise enregistrée.', style: TextStyle(fontSize: 20)))
            : ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: list.length,
                separatorBuilder: (_, __) => const Divider(),
                itemBuilder: (_, i) {
                  final r = list[i];
                  return ListTile(
                    leading: const Icon(Icons.check_circle, color: Colors.green, size: 32),
                    title: Text(r.medName, style: const TextStyle(fontSize: 20)),
                    subtitle: Text('Prévu le ${dateFr(r.plannedAt)} à ${timeFr(r.plannedAt)} · '
                        'pris à ${timeFr(r.takenAt)}', style: const TextStyle(fontSize: 16)),
                  );
                },
              ),
      ),
    );
  }
}

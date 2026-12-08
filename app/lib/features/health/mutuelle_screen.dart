import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../shopping/shopping_models.dart' show euro;
import 'health_utils.dart';
import 'ins_models.dart';
import 'ins_repository.dart';

class MutuelleScreen extends ConsumerWidget {
  const MutuelleScreen({super.key});

  void _toast(BuildContext c, String m) => ScaffoldMessenger.of(c)
      .showSnackBar(SnackBar(content: Text(m, style: const TextStyle(fontSize: 18))));

  Future<void> _run(BuildContext context, WidgetRef ref, Future<void> Function() fn) async {
    try {
      await fn();
      ref.invalidate(myInsuranceProvider);
    } catch (_) {
      if (context.mounted) _toast(context, 'Action impossible. Réessayez.');
    }
  }

  Future<void> _addInsurance(BuildContext context, WidgetRef ref) async {
    final insurers = await ref.read(insurersProvider.future);
    if (!context.mounted || insurers.isEmpty) return;
    String id = insurers.first.id;
    final ref2 = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('Ma mutuelle'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            DropdownButtonFormField<String>(
              value: id, isExpanded: true,
              style: TextStyle(fontSize: 20, color: Theme.of(ctx).colorScheme.onSurface),
              items: [for (final i in insurers) DropdownMenuItem(value: i.id, child: Text(i.name))],
              onChanged: (v) => setS(() => id = v ?? id),
            ),
            const SizedBox(height: 12),
            TextField(controller: ref2, style: const TextStyle(fontSize: 20),
                decoration: const InputDecoration(labelText: 'N° de contrat (facultatif)')),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Annuler', style: TextStyle(fontSize: 19))),
            TextButton(onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Enregistrer', style: TextStyle(fontSize: 19))),
          ],
        ),
      ),
    );
    if (ok == true && context.mounted) {
      await _run(context, ref, () => ref.read(insRepositoryProvider)
          .addInsurance(id, ref2.text.trim().isEmpty ? null : ref2.text.trim()));
    }
  }

  Future<void> _addUsage(BuildContext context, WidgetRef ref, Benefit b) async {
    DateTime date = DateTime.now();
    final amount = TextEditingController();
    bool confirmed = false;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: Text('Une séance : ${b.label}'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            OutlinedButton.icon(
              icon: const Icon(Icons.calendar_today),
              label: Text('Date : ${dateFr(date)}', style: const TextStyle(fontSize: 19)),
              onPressed: () async {
                final d = await showDatePicker(context: ctx, initialDate: date,
                    firstDate: DateTime(2020), lastDate: DateTime.now());
                if (d != null) setS(() => date = d);
              },
            ),
            const SizedBox(height: 12),
            TextField(controller: amount, style: const TextStyle(fontSize: 20),
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Montant remboursé (facultatif)', suffixText: '€')),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Ma mutuelle l\'a confirmé', style: TextStyle(fontSize: 18)),
              value: confirmed, onChanged: (v) => setS(() => confirmed = v ?? false),
            ),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Annuler', style: TextStyle(fontSize: 19))),
            TextButton(onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Enregistrer', style: TextStyle(fontSize: 19))),
          ],
        ),
      ),
    );
    if (ok != true || !context.mounted) return;
    if (amount.text.trim().isNotEmpty && parseEuros(amount.text) == null) {
      _toast(context, 'Montant invalide.');
      return;
    }
    await _run(context, ref, () => ref.read(insRepositoryProvider).addUsage(
        benefitId: b.id, usedOn: date, reimbursedCents: parseEuros(amount.text),
        status: confirmed ? 'confirmed' : 'declared'));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(myInsuranceProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Ma mutuelle')),
      body: data.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => const Center(child: Text('Mutuelle indisponible.', style: TextStyle(fontSize: 20))),
        data: (list) => ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 40), children: [
          const Card(child: Padding(
            padding: EdgeInsets.all(14),
            child: Text('Ces informations sont saisies par vous. Un remboursement n\'est acquis '
                'que lorsque votre mutuelle l\'a confirmé.', style: TextStyle(fontSize: 18)),
          )),
          const SizedBox(height: 12),
          if (list.isEmpty)
            const Padding(padding: EdgeInsets.all(8),
                child: Text('Aucune mutuelle enregistrée.', style: TextStyle(fontSize: 20))),
          for (final ins in list) ...[
            Text(ins.insurerName, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold)),
            if (ins.contractRef != null) Text('Contrat : ${ins.contractRef}', style: const TextStyle(fontSize: 17)),
            const SizedBox(height: 8),
            if (ins.benefits.isEmpty)
              const Text('Aucune garantie renseignée.', style: TextStyle(fontSize: 18)),
            for (final b in ins.benefits) _BenefitCard(b,
                onAddUsage: () => _addUsage(context, ref, b)),
            FilledButton.icon(
              icon: const Icon(Icons.add), label: const Text('Ajouter une garantie'),
              onPressed: () async {
                final added = await Navigator.push<bool>(context,
                    MaterialPageRoute(builder: (_) => _AddBenefitScreen(insuranceId: ins.id)));
                if (added == true) ref.invalidate(myInsuranceProvider);
              },
            ),
            const SizedBox(height: 24),
          ],
          if (list.isEmpty)
            FilledButton.icon(
              icon: const Icon(Icons.shield), label: const Text('Renseigner ma mutuelle'),
              onPressed: () => _addInsurance(context, ref)),
        ]),
      ),
    );
  }
}

class _BenefitCard extends ConsumerWidget {
  final Benefit b;
  final VoidCallback onAddUsage;
  const _BenefitCard(this.b, {required this.onAddUsage});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final alerts = b.alerts(DateTime.now());
    final repo = ref.read(insRepositoryProvider);
    Future<void> run(Future<void> Function() f) async {
      try { await f(); ref.invalidate(myInsuranceProvider); } catch (_) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content: Text('Action impossible. Réessayez.', style: TextStyle(fontSize: 18))));
        }
      }
    }
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(b.label, style: const TextStyle(fontSize: 23, fontWeight: FontWeight.bold))),
            IconButton(
              tooltip: 'Supprimer cette garantie', icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: Text('Supprimer « ${b.label} » ?'),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(ctx, false),
                          child: const Text('Non', style: TextStyle(fontSize: 19))),
                      TextButton(onPressed: () => Navigator.pop(ctx, true),
                          child: const Text('Oui', style: TextStyle(fontSize: 19))),
                    ],
                  ),
                );
                if (ok == true) await run(() => repo.deleteBenefit(b.id));
              },
            ),
          ]),
          if (b.sessionsLimit != null) ...[
            Text('Droit annuel : ${b.sessionsLimit} séance${b.sessionsLimit! > 1 ? 's' : ''}', style: const TextStyle(fontSize: 19)),
            Text('Séances utilisées : ${b.sessionsUsed}', style: const TextStyle(fontSize: 19)),
            Text('Séances restantes : ${b.sessionsLeft}',
                style: const TextStyle(fontSize: 21, fontWeight: FontWeight.bold)),
          ],
          if (b.amountLimitCents != null)
            Text('Plafond : ${euro(b.amountLimitCents!)} (utilisé, estimation : ${euro(b.estimatedUsedCents)})',
                style: const TextStyle(fontSize: 19)),
          if (b.lastUsed != null)
            Text('Dernière consultation : ${dateFr(b.lastUsed!)}', style: const TextStyle(fontSize: 19)),
          Text('Montant remboursé confirmé : ${euro(b.confirmedCents)}', style: const TextStyle(fontSize: 19)),
          Text('Période : ${dateFr(b.periodStart)} au ${dateFr(b.periodEnd)}', style: const TextStyle(fontSize: 16)),
          for (final a in alerts)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(Icons.warning_amber, color: Colors.orange.shade800, size: 28),
                const SizedBox(width: 8),
                Expanded(child: Text(a, style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.orange.shade900))),
              ]),
            ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            icon: const Icon(Icons.add), onPressed: onAddUsage,
            label: const Text('Ajouter une séance', style: TextStyle(fontSize: 18)),
          ),
          if (b.usages.isNotEmpty)
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: const Text('Historique', style: TextStyle(fontSize: 19)),
              children: [
                for (final u in b.usages)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('${dateFr(u.usedOn)}${u.reimbursedCents == null ? '' : ' · ${euro(u.reimbursedCents!)}'}',
                        style: const TextStyle(fontSize: 18)),
                    subtitle: Text(u.statusLabel, style: const TextStyle(fontSize: 16)),
                    trailing: PopupMenuButton<String>(
                      onSelected: (v) => run(() => v == 'delete' ? repo.deleteUsage(u.id) : repo.setUsageStatus(u.id, v)),
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 'confirmed', child: Text('Confirmé par la mutuelle')),
                        PopupMenuItem(value: 'pending', child: Text('En attente')),
                        PopupMenuItem(value: 'rejected', child: Text('Refusé')),
                        PopupMenuItem(value: 'delete', child: Text('Supprimer')),
                      ],
                    ),
                  ),
              ],
            ),
        ]),
      ),
    );
  }
}

class _AddBenefitScreen extends ConsumerStatefulWidget {
  final String insuranceId;
  const _AddBenefitScreen({required this.insuranceId});
  @override
  ConsumerState<_AddBenefitScreen> createState() => _AddBenefitScreenState();
}

class _AddBenefitScreenState extends ConsumerState<_AddBenefitScreen> {
  String _category = benefitCategories.keys.first;
  final _sessions = TextEditingController();
  final _amount = TextEditingController();
  DateTime _start = DateTime(DateTime.now().year, 1, 1);
  DateTime _end = DateTime(DateTime.now().year, 12, 31);
  bool _busy = false;
  String? _error;

  Future<void> _pick(bool start) async {
    final d = await showDatePicker(
        context: context, initialDate: start ? _start : _end,
        firstDate: DateTime(2020), lastDate: DateTime(2035));
    if (d != null) setState(() => start ? _start = d : _end = d);
  }

  Future<void> _save() async {
    final sessions = _sessions.text.trim().isEmpty ? null : int.tryParse(_sessions.text.trim());
    if (_sessions.text.trim().isNotEmpty && (sessions == null || sessions < 0 || sessions > 999)) {
      setState(() => _error = 'Nombre de séances invalide.'); return;
    }
    if (_amount.text.trim().isNotEmpty && parseEuros(_amount.text) == null) {
      setState(() => _error = 'Montant invalide.'); return;
    }
    if (sessions == null && _amount.text.trim().isEmpty) {
      setState(() => _error = 'Indiquez un nombre de séances et/ou un plafond en euros.'); return;
    }
    if (_end.isBefore(_start)) { setState(() => _error = 'La date de fin précède le début.'); return; }
    setState(() { _busy = true; _error = null; });
    try {
      await ref.read(insRepositoryProvider).addBenefit(
          insuranceId: widget.insuranceId, category: _category,
          sessionsLimit: sessions, amountLimitCents: parseEuros(_amount.text),
          start: _start, end: _end);
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      setState(() { _busy = false; _error = 'Enregistrement impossible. Réessayez.'; });
    }
  }

  @override
  Widget build(BuildContext context) {
    const big = TextStyle(fontSize: 20);
    return Scaffold(
      appBar: AppBar(title: const Text('Nouvelle garantie')),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        DropdownButtonFormField<String>(
          value: _category, isExpanded: true,
          decoration: const InputDecoration(labelText: 'Type de garantie'),
          style: big.copyWith(color: Theme.of(context).colorScheme.onSurface),
          items: [for (final e in benefitCategories.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
          onChanged: (v) => setState(() => _category = v ?? _category),
        ),
        const SizedBox(height: 16),
        TextField(controller: _sessions, style: big, keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Nombre de séances par an (facultatif)')),
        const SizedBox(height: 16),
        TextField(controller: _amount, style: big,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'Plafond en euros (facultatif)', suffixText: '€')),
        const SizedBox(height: 16),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(58)),
          icon: const Icon(Icons.event), label: Text('Début : ${dateFr(_start)}', style: big),
          onPressed: () => _pick(true)),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(58)),
          icon: const Icon(Icons.event), label: Text('Fin : ${dateFr(_end)}', style: big),
          onPressed: () => _pick(false)),
        if (_error != null)
          Padding(padding: const EdgeInsets.only(top: 12),
              child: Text(_error!, style: const TextStyle(color: Colors.red, fontSize: 18))),
        const SizedBox(height: 16),
        FilledButton(onPressed: _busy ? null : _save, child: const Text('Enregistrer')),
      ]),
    );
  }
}

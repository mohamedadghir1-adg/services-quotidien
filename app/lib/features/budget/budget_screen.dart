import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../shopping/shopping_models.dart' show euro;
import '../../core/acting_for.dart';
import 'budget_models.dart';
import 'budget_repository.dart';

class BudgetScreen extends ConsumerStatefulWidget {
  const BudgetScreen({super.key});
  @override
  ConsumerState<BudgetScreen> createState() => _BudgetScreenState();
}

class _BudgetScreenState extends ConsumerState<BudgetScreen> {
  BudgetPeriod _period = BudgetPeriod.monthly;

  Future<void> _edit(BudgetData d) async {
    final current = d.budgets[_period]?.amountCents;
    final ctrl = TextEditingController(text: current == null ? '' : (current / 100).toStringAsFixed(0));
    final res = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(_period == BudgetPeriod.weekly ? 'Mon budget par semaine' : 'Mon budget par mois'),
        content: TextField(
          controller: ctrl, autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          style: const TextStyle(fontSize: 24),
          decoration: const InputDecoration(suffixText: '€', labelText: 'Montant'),
        ),
        actions: [
          if (current != null)
            TextButton(onPressed: () => Navigator.pop(ctx, 'DELETE'),
                child: const Text('Supprimer', style: TextStyle(fontSize: 19))),
          TextButton(onPressed: () => Navigator.pop(ctx),
              child: const Text('Annuler', style: TextStyle(fontSize: 19))),
          TextButton(onPressed: () => Navigator.pop(ctx, ctrl.text),
              child: const Text('Enregistrer', style: TextStyle(fontSize: 19))),
        ],
      ),
    );
    if (res == null) return;
    final repo = ref.read(budgetRepositoryProvider);
    try {
      if (res == 'DELETE') {
        await repo.remove(_period);
      } else {
        final v = double.tryParse(res.replaceAll(',', '.').trim());
        if (v == null || v <= 0 || v > 100000) {
          _toast('Montant invalide.');
          return;
        }
        await repo.save(_period, (v * 100).round());
      }
      ref.invalidate(budgetDataProvider);
    } catch (_) {
      _toast('Enregistrement impossible. Réessayez.');
    }
  }

  void _toast(String m) => ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(m, style: const TextStyle(fontSize: 18))));

  @override
  Widget build(BuildContext context) {
    final data = ref.watch(budgetDataProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Mon budget')),
      body: data.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => const Center(child: Text('Budget indisponible.', style: TextStyle(fontSize: 20))),
        data: (d) => ListView(padding: const EdgeInsets.all(16), children: [
          SegmentedButton<BudgetPeriod>(
            style: SegmentedButton.styleFrom(minimumSize: const Size.fromHeight(56)),
            segments: [for (final p in BudgetPeriod.values)
              ButtonSegment(value: p, label: Text(p.label, style: const TextStyle(fontSize: 19)))],
            selected: {_period},
            onSelectionChanged: (s) => setState(() => _period = s.first),
          ),
          const SizedBox(height: 16),
          _SummaryCard(d: d, p: _period),
          const SizedBox(height: 12),
          if (ref.watch(actingOwnerProvider) == null) FilledButton.icon(
            icon: const Icon(Icons.edit),
            label: Text(d.budgets[_period] == null ? 'Définir mon budget' : 'Modifier mon budget'),
            onPressed: () => _edit(d),
          ),
          const SizedBox(height: 8),
          const Text('Seules les commandes passées dans l\'application sont comptées.',
              style: TextStyle(fontSize: 16)),
          const SizedBox(height: 20),
          _Breakdown(title: 'Par commerce', values: d.byMerchant(_period)),
          const SizedBox(height: 16),
          _Breakdown(title: 'Par catégorie', values: d.byCategory(_period)),
          const SizedBox(height: 20),
          const Text('Historique des achats',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
          if (d.orders.isEmpty)
            const Padding(padding: EdgeInsets.all(8),
                child: Text('Aucun achat pour le moment.', style: TextStyle(fontSize: 18))),
          for (final o in d.orders.take(30))
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(o.merchant, style: const TextStyle(fontSize: 20)),
              subtitle: Text('${o.createdAt.day}/${o.createdAt.month}/${o.createdAt.year}',
                  style: const TextStyle(fontSize: 16)),
              trailing: Text(euro(o.totalCents),
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            ),
        ]),
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  final BudgetData d;
  final BudgetPeriod p;
  const _SummaryCard({required this.d, required this.p});

  @override
  Widget build(BuildContext context) {
    final spent = d.spent(p);
    final b = d.budgets[p];
    final level = d.level(p);
    final color = switch (level) {
      AlertLevel.ok => Colors.green.shade700,
      AlertLevel.near => Colors.orange.shade800,
      AlertLevel.exceeded => Colors.red.shade700,
    };
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Dépensé ${p.label.toLowerCase()}', style: const TextStyle(fontSize: 20)),
          Text(euro(spent), style: const TextStyle(fontSize: 36, fontWeight: FontWeight.bold)),
          if (b == null)
            const Padding(padding: EdgeInsets.only(top: 8),
                child: Text('Aucun budget défini pour cette période.', style: TextStyle(fontSize: 18)))
          else ...[
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: LinearProgressIndicator(
                value: (spent / b.amountCents).clamp(0.0, 1.0), minHeight: 22,
                color: color, backgroundColor: Colors.grey.shade300),
            ),
            const SizedBox(height: 8),
            Text('Budget : ${euro(b.amountCents)}', style: const TextStyle(fontSize: 20)),
            Text(
              spent > b.amountCents
                  ? 'Dépassé de ${euro(spent - b.amountCents)}'
                  : 'Disponible : ${euro(b.amountCents - spent)}',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: color)),
            if (level != AlertLevel.ok)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Row(children: [
                  Icon(Icons.warning_amber, color: color, size: 32),
                  const SizedBox(width: 8),
                  Expanded(child: Text(
                    level == AlertLevel.exceeded ? 'Votre budget est dépassé.' : 'Vous approchez de votre budget.',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: color))),
                ]),
              ),
          ],
        ]),
      ),
    );
  }
}

class _Breakdown extends StatelessWidget {
  final String title;
  final Map<String, int> values;
  const _Breakdown({required this.title, required this.values});

  @override
  Widget build(BuildContext context) {
    final entries = values.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final total = entries.fold<int>(0, (a, e) => a + e.value);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(title, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
      const SizedBox(height: 6),
      if (entries.isEmpty) const Text('Aucune dépense sur cette période.', style: TextStyle(fontSize: 18)),
      for (final e in entries)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(children: [
            Row(children: [
              Expanded(child: Text(e.key, style: const TextStyle(fontSize: 19))),
              Text(euro(e.value), style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
            ]),
            const SizedBox(height: 4),
            LinearProgressIndicator(value: total == 0 ? 0 : e.value / total, minHeight: 8),
          ]),
        ),
    ]);
  }
}

import 'package:flutter/material.dart';
import '../shopping/shopping_models.dart' show euro;
import 'book_screen.dart';
import 'services_models.dart';

class CompareScreen extends StatelessWidget {
  final List<ServicePro> providers;
  const CompareScreen({super.key, required this.providers});

  Widget _cell(String t, {bool bold = false, Color? color}) => Padding(
        padding: const EdgeInsets.all(8),
        child: Text(t, style: TextStyle(fontSize: 18, fontWeight: bold ? FontWeight.bold : null, color: color)),
      );

  @override
  Widget build(BuildContext context) {
    final cheapest = providers.where((p) => p.hourlyRateCents != null)
        .map((p) => p.hourlyRateCents!).fold<int?>(null, (a, b) => a == null || b < a ? b : a);
    final best = providers.where((p) => p.rating != null)
        .map((p) => p.rating!).fold<double?>(null, (a, b) => a == null || b > a ? b : a);
    final green = Colors.green.shade800;
    return Scaffold(
      appBar: AppBar(title: const Text('Comparaison')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(12),
        scrollDirection: Axis.horizontal,
        child: SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minWidth: MediaQuery.of(context).size.width - 24),
            child: Table(
              border: TableBorder.all(color: Colors.grey.shade400),
              defaultColumnWidth: const FixedColumnWidth(190),
              children: [
                TableRow(children: [for (final p in providers) _cell(p.name, bold: true)]),
                TableRow(children: [
                  for (final p in providers)
                    _cell(p.hourlyRateCents == null ? 'Prix non indiqué' : '${euro(p.hourlyRateCents!)} / heure',
                        bold: p.hourlyRateCents != null && p.hourlyRateCents == cheapest,
                        color: p.hourlyRateCents != null && p.hourlyRateCents == cheapest ? green : null),
                ]),
                TableRow(children: [
                  for (final p in providers)
                    _cell(p.rating == null ? 'Pas de note' : '★ ${p.rating!.toStringAsFixed(1)}',
                        bold: p.rating != null && p.rating == best,
                        color: p.rating != null && p.rating == best ? green : null),
                ]),
                TableRow(children: [for (final p in providers) _cell(p.description ?? '')]),
                TableRow(children: [
                  for (final p in providers)
                    Padding(
                      padding: const EdgeInsets.all(8),
                      child: FilledButton(
                        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                        onPressed: () => Navigator.push(context,
                            MaterialPageRoute(builder: (_) => BookScreen(provider: p))),
                        child: const Text('Réserver', style: TextStyle(fontSize: 18)),
                      ),
                    ),
                ]),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

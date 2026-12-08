import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'providers_screen.dart';
import 'services_models.dart';

class ServicesScreen extends StatelessWidget {
  const ServicesScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Services à domicile')),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          FilledButton.icon(
            icon: const Icon(Icons.event_note),
            label: const Text('Mes réservations'),
            onPressed: () => context.push('/domicile/reservations'),
          ),
          const SizedBox(height: 16),
          LayoutBuilder(builder: (context, c) {
            final cols = c.maxWidth > 900 ? 4 : c.maxWidth > 600 ? 3 : 2;
            return GridView.count(
              crossAxisCount: cols, shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 12, crossAxisSpacing: 12, childAspectRatio: 1.05,
              children: [
                for (final cat in serviceCategories)
                  Semantics(
                    button: true, label: cat.label,
                    child: Material(
                      color: cat.color, borderRadius: BorderRadius.circular(20),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(20),
                        onTap: () => Navigator.push(context,
                            MaterialPageRoute(builder: (_) => ProvidersScreen(category: cat))),
                        child: Padding(
                          padding: const EdgeInsets.all(10),
                          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                            Icon(cat.icon, size: 52, color: Colors.white),
                            const SizedBox(height: 8),
                            Text(cat.label, textAlign: TextAlign.center,
                                style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.bold)),
                          ]),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          }),
        ]),
      );
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'shopping_repository.dart';
import 'products_screen.dart';
import 'cart.dart';
import 'cart_screen.dart';

IconData merchantIcon(String cat) => switch (cat) {
      'boulangerie' => Icons.bakery_dining,
      'primeur' => Icons.eco,
      'pharmacie' => Icons.local_pharmacy,
      'boucherie' => Icons.kebab_dining,
      _ => Icons.storefront,
    };

class MerchantsScreen extends ConsumerWidget {
  const MerchantsScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final merchants = ref.watch(merchantsProvider);
    final cart = ref.watch(cartProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Mes courses'), actions: [
        if (cart.count > 0)
          TextButton.icon(
            icon: const Icon(Icons.shopping_cart, size: 30),
            label: Text('${cart.count}', style: const TextStyle(fontSize: 22)),
            onPressed: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => const CartScreen())),
          ),
      ]),
      body: merchants.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => const Center(child: Text('Commerces indisponibles.', style: TextStyle(fontSize: 20))),
        data: (list) => ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: list.length,
          separatorBuilder: (_, __) => const SizedBox(height: 12),
          itemBuilder: (_, i) {
            final m = list[i];
            return Card(
              child: ListTile(
                contentPadding: const EdgeInsets.all(16),
                leading: Icon(merchantIcon(m.category), size: 48),
                title: Text(m.name, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
                subtitle: Text(m.isDemo ? 'Démonstration : aucune commande réelle' : m.category,
                    style: const TextStyle(fontSize: 17)),
                trailing: const Icon(Icons.chevron_right, size: 32),
                onTap: () => Navigator.push(context,
                    MaterialPageRoute(builder: (_) => ProductsScreen(merchant: m))),
              ),
            );
          },
        ),
      ),
    );
  }
}

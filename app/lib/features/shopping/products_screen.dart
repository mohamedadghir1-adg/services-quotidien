import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'shopping_models.dart';
import 'shopping_repository.dart';
import 'cart.dart';
import 'cart_screen.dart';

class ProductsScreen extends ConsumerStatefulWidget {
  final Merchant merchant;
  const ProductsScreen({super.key, required this.merchant});
  @override
  ConsumerState<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends ConsumerState<ProductsScreen> {
  String _query = '';
  late Future<List<Product>> _future = _load();
  Future<List<Product>> _load() =>
      ref.read(shoppingRepositoryProvider).products(widget.merchant.id, query: _query);

  Future<void> _add(Product p) async {
    final notifier = ref.read(cartProvider.notifier);
    if (!notifier.add(widget.merchant, p)) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Nouveau panier ?'),
          content: const Text('Votre panier contient des articles d\'un autre commerçant. '
              'Voulez-vous le vider et commencer celui-ci ?', style: TextStyle(fontSize: 18)),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Non', style: TextStyle(fontSize: 20))),
            TextButton(onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Oui', style: TextStyle(fontSize: 20))),
          ],
        ),
      );
      if (ok == true) {
        notifier.clear();
        notifier.add(widget.merchant, p);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final cart = ref.watch(cartProvider);
    return Scaffold(
      appBar: AppBar(title: Text(widget.merchant.name)),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: TextField(
            style: const TextStyle(fontSize: 20),
            decoration: const InputDecoration(
                hintText: 'Rechercher un produit', prefixIcon: Icon(Icons.search, size: 30)),
            onChanged: (v) { _query = v; setState(() => _future = _load()); },
          ),
        ),
        Expanded(
          child: FutureBuilder<List<Product>>(
            future: _future,
            builder: (context, snap) {
              if (snap.connectionState != ConnectionState.done) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snap.hasError) {
                return const Center(child: Text('Produits indisponibles.', style: TextStyle(fontSize: 20)));
              }
              final list = snap.data!;
              if (list.isEmpty) {
                return const Center(child: Text('Aucun produit trouvé.', style: TextStyle(fontSize: 20)));
              }
              return ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 110),
                itemCount: list.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (_, i) {
                  final p = list[i];
                  final qty = cart.lines[p.id]?.quantity ?? 0;
                  return Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Row(children: [
                        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(p.name, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                          if (p.description != null)
                            Text(p.description!, style: const TextStyle(fontSize: 17)),
                          Text(euro(p.priceCents),
                              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
                        ])),
                        FilledButton(
                          style: FilledButton.styleFrom(minimumSize: const Size(110, 56)),
                          onPressed: () => _add(p),
                          child: Text(qty > 0 ? 'Ajouter ($qty)' : 'Ajouter',
                              style: const TextStyle(fontSize: 18)),
                        ),
                      ]),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ]),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      floatingActionButton: cart.count == 0
          ? null
          : SizedBox(
              height: 64,
              child: FloatingActionButton.extended(
                icon: const Icon(Icons.shopping_cart, size: 30),
                label: Text('Voir mon panier (${cart.count}) · ${euro(cart.totalCents)}',
                    style: const TextStyle(fontSize: 20)),
                onPressed: () => Navigator.push(
                    context, MaterialPageRoute(builder: (_) => const CartScreen())),
              ),
            ),
    );
  }
}

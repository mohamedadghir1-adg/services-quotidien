import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'shopping_models.dart';
import 'shopping_repository.dart';
import 'cart.dart';
import 'cart_screen.dart';
import '../../core/ui.dart';
import '../complaints/new_complaint_screen.dart';

class OrdersScreen extends ConsumerWidget {
  const OrdersScreen({super.key});

  Future<void> _reorder(BuildContext context, WidgetRef ref, OrderView o) async {
    final repo = ref.read(shoppingRepositoryProvider);
    final products = await repo.productsByIds([for (final i in o.items) i.productId]);
    final merchants = await repo.merchants();
    final merchant = merchants.where((m) => m.id == o.merchantId).firstOrNull;
    if (merchant == null || products.isEmpty) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Ces produits ne sont plus disponibles.', style: TextStyle(fontSize: 18))));
      }
      return;
    }
    final qty = {for (final i in o.items) i.productId: i.quantity};
    ref.read(cartProvider.notifier).replaceWith(
        merchant, [for (final p in products) CartLine(p, qty[p.id] ?? 1)]);
    if (context.mounted) {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const CartScreen()));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final orders = ref.watch(ordersProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Mes livraisons')),
      body: orders.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => const Center(child: Text('Commandes indisponibles.', style: TextStyle(fontSize: 20))),
        data: (list) => list.isEmpty
            ? const Center(child: Text('Aucune commande pour le moment.', style: TextStyle(fontSize: 22)))
            : RefreshIndicator(
                onRefresh: () async => ref.refresh(ordersProvider.future),
                child: ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: list.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 12),
                  itemBuilder: (_, i) {
                    final o = list[i];
                    return Card(
                      color: o.inProgress ? Theme.of(context).colorScheme.primaryContainer : null,
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(o.merchantName,
                              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                          Text('${o.createdAt.day}/${o.createdAt.month}/${o.createdAt.year} · ${euro(o.totalCents)}',
                              style: const TextStyle(fontSize: 18)),
                          const SizedBox(height: 6),
                          Text(o.statusLabel,
                              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
                          const SizedBox(height: 6),
                          for (final it in o.items)
                            Text('${it.quantity} × ${it.name}', style: const TextStyle(fontSize: 17)),
                          const SizedBox(height: 10),
                          Wrap(spacing: 8, runSpacing: 8, children: [
                            OutlinedButton.icon(
                              icon: const Icon(Icons.replay),
                              label: const Text('Recommander', style: TextStyle(fontSize: 19)),
                              onPressed: () => _reorder(context, ref, o),
                            ),
                            if (o.status == 'placed')
                              OutlinedButton.icon(
                                icon: const Icon(Icons.cancel_outlined),
                                label: const Text('Annuler', style: TextStyle(fontSize: 19)),
                                onPressed: () async {
                                  if (!await confirmDialog(context, 'Annuler cette commande ?')) return;
                                  try {
                                    await ref.read(shoppingRepositoryProvider).cancelOrder(o.id);
                                    ref.invalidate(ordersProvider);
                                  } catch (_) {
                                    if (context.mounted) toast(context, 'Annulation impossible : la commande est déjà prise en charge.');
                                  }
                                },
                              ),
                            TextButton(
                              onPressed: () => Navigator.push(context, MaterialPageRoute(
                                  builder: (_) => NewComplaintScreen(orderId: o.id))),
                              child: const Text('Signaler un problème', style: TextStyle(fontSize: 18)),
                            ),
                          ]),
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

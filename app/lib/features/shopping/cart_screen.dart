import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/acting_for.dart';
import 'shopping_models.dart';
import 'shopping_repository.dart';
import 'cart.dart';

/// Créneaux proposés : 3 prochains jours, 3 plages par jour.
List<({DateTime start, DateTime end, String label})> deliverySlots() {
  const days = ['lun.', 'mar.', 'mer.', 'jeu.', 'ven.', 'sam.', 'dim.'];
  const ranges = [(9, 12), (14, 17), (17, 20)];
  final now = DateTime.now();
  final out = <({DateTime start, DateTime end, String label})>[];
  for (var d = 0; d < 4 && out.length < 9; d++) {
    final day = DateTime(now.year, now.month, now.day).add(Duration(days: d));
    for (final (a, b) in ranges) {
      final s = day.add(Duration(hours: a));
      if (s.isBefore(now.add(const Duration(hours: 2)))) continue;
      out.add((
        start: s, end: day.add(Duration(hours: b)),
        label: '${days[day.weekday - 1]} ${day.day}/${day.month} · ${a}h–${b}h'
      ));
    }
  }
  return out.take(9).toList();
}

class CartScreen extends ConsumerStatefulWidget {
  const CartScreen({super.key});
  @override
  ConsumerState<CartScreen> createState() => _CartScreenState();
}

class _CartScreenState extends ConsumerState<CartScreen> {
  final _address = TextEditingController();
  late final _slots = deliverySlots();
  int _slot = 0;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _prefillAddress();
  }

  Future<void> _prefillAddress() async {
    final uid = Supabase.instance.client.auth.currentUser?.id;
    if (uid == null || ref.read(actingOwnerProvider) != null) return;
    try {
      final p = await Supabase.instance.client
          .from('profiles').select('address_line, postal_code, city').eq('id', uid).single();
      final parts = [p['address_line'], p['postal_code'], p['city']]
          .where((e) => e != null && '$e'.isNotEmpty);
      if (mounted && _address.text.isEmpty) _address.text = parts.join(', ');
    } catch (_) {}
  }

  String _errorMessage(Object e) {
    final s = e.toString();
    if (s.contains('platform_payment_not_available')) return 'Ce commerçant n\'accepte pas encore le paiement en ligne.';
    if (s.contains('product_unavailable')) return 'Un produit n\'est plus disponible. Vérifiez votre panier.';
    if (s.contains('address_required')) return 'Merci d\'indiquer l\'adresse de livraison.';
    if (s.contains('invalid_slot')) return 'Ce créneau n\'est plus disponible.';
    if (s.contains('forbidden')) return 'Vous n\'avez pas l\'autorisation de commander.';
    return 'La commande n\'a pas pu être envoyée. Réessayez ou demandez de l\'aide.';
  }

  Future<void> _order() async {
    final cart = ref.read(cartProvider);
    if (_slots.isEmpty) { setState(() => _error = 'Aucun créneau disponible.'); return; }
    setState(() { _busy = true; _error = null; });
    try {
      final slot = _slots[_slot];
      await ref.read(shoppingRepositoryProvider).placeOrder(
            merchantId: cart.merchant!.id,
            items: [for (final l in cart.lines.values) (productId: l.product.id, quantity: l.quantity)],
            address: _address.text.trim(),
            slotStart: slot.start, slotEnd: slot.end,
          );
      ref.read(cartProvider.notifier).clear();
      ref.invalidate(ordersProvider);
      if (!mounted) return;
      Navigator.of(context).popUntil((r) => r.isFirst);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Commande envoyée. Retrouvez-la dans « Mes livraisons ».',
              style: TextStyle(fontSize: 18))));
    } catch (e) {
      if (mounted) setState(() { _busy = false; _error = _errorMessage(e); });
    }
  }

  @override
  Widget build(BuildContext context) {
    final cart = ref.watch(cartProvider);
    final n = ref.read(cartProvider.notifier);
    if (cart.count == 0) {
      return Scaffold(
        appBar: AppBar(title: const Text('Mon panier')),
        body: const Center(child: Text('Votre panier est vide.', style: TextStyle(fontSize: 22))),
      );
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Mon panier')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text(cart.merchant!.name, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        for (final l in cart.lines.values)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(children: [
                Expanded(child: Text('${l.product.name}\n${euro(l.product.priceCents)}',
                    style: const TextStyle(fontSize: 20))),
                IconButton(iconSize: 40, tooltip: 'Moins',
                    icon: const Icon(Icons.remove_circle_outline),
                    onPressed: () => n.setQuantity(l.product.id, l.quantity - 1)),
                Text('${l.quantity}', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
                IconButton(iconSize: 40, tooltip: 'Plus',
                    icon: const Icon(Icons.add_circle_outline),
                    onPressed: () => n.setQuantity(l.product.id, l.quantity + 1)),
              ]),
            ),
          ),
        const SizedBox(height: 8),
        Text('Total : ${euro(cart.totalCents)}',
            style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold)),
        const SizedBox(height: 4),
        const Text('Paiement directement auprès du commerçant à la livraison.',
            style: TextStyle(fontSize: 17)),
        const SizedBox(height: 20),
        TextField(controller: _address, style: const TextStyle(fontSize: 20), maxLines: 2,
            decoration: const InputDecoration(labelText: 'Adresse de livraison')),
        const SizedBox(height: 16),
        DropdownButtonFormField<int>(
          value: _slot,
          decoration: const InputDecoration(labelText: 'Créneau de livraison'),
          style: TextStyle(fontSize: 20, color: Theme.of(context).colorScheme.onSurface),
          items: [for (var i = 0; i < _slots.length; i++)
            DropdownMenuItem(value: i, child: Text(_slots[i].label))],
          onChanged: (v) => setState(() => _slot = v ?? 0),
        ),
        if (cart.merchant!.isDemo)
          const Padding(
            padding: EdgeInsets.only(top: 16),
            child: Text('Commerçant de démonstration : la commande est enregistrée '
                'mais aucun commerçant réel ne la reçoit.', style: TextStyle(fontSize: 17)),
          ),
        if (_error != null)
          Padding(padding: const EdgeInsets.only(top: 12),
              child: Text(_error!, style: const TextStyle(color: Colors.red, fontSize: 18))),
        const SizedBox(height: 20),
        FilledButton(onPressed: _busy ? null : _order, child: const Text('Valider ma commande')),
        TextButton(onPressed: n.clear,
            child: const Text('Vider le panier', style: TextStyle(fontSize: 18))),
      ]),
    );
  }
}

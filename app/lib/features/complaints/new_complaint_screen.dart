import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../health/health_utils.dart';
import '../shopping/shopping_models.dart' show euro;
import '../shopping/shopping_repository.dart';
import 'complaints_repository.dart';

class NewComplaintScreen extends ConsumerStatefulWidget {
  final String? orderId;
  const NewComplaintScreen({super.key, this.orderId});
  @override
  ConsumerState<NewComplaintScreen> createState() => _NewComplaintScreenState();
}

class _NewComplaintScreenState extends ConsumerState<NewComplaintScreen> {
  final _subject = TextEditingController();
  final _body = TextEditingController();
  String? _orderId;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _orderId = widget.orderId;
  }

  String _msg(Object e) {
    final s = e.toString();
    if (s.contains('invalid_subject')) return 'Le titre doit contenir entre 3 et 120 caractères.';
    if (s.contains('too_many_open')) return 'Vous avez déjà 5 réclamations en cours. Merci d\'attendre notre réponse.';
    if (s.contains('order_not_found')) return 'Cette commande est introuvable.';
    return 'La réclamation n\'a pas pu être envoyée. Réessayez ou demandez de l\'aide.';
  }

  Future<void> _send() async {
    if (_subject.text.trim().length < 3) {
      setState(() => _error = 'Merci d\'indiquer le sujet de votre réclamation.');
      return;
    }
    setState(() { _busy = true; _error = null; });
    try {
      await ref.read(complaintsRepositoryProvider).submit(
          subject: _subject.text.trim(),
          body: _body.text.trim().isEmpty ? null : _body.text.trim(),
          orderId: _orderId);
      if (!mounted) return;
      Navigator.pop(context, true);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Réclamation envoyée. Nous vous répondrons dans l\'application.',
              style: TextStyle(fontSize: 18))));
    } catch (e) {
      if (mounted) setState(() { _busy = false; _error = _msg(e); });
    }
  }

  @override
  Widget build(BuildContext context) {
    const big = TextStyle(fontSize: 20);
    final orders = ref.watch(ordersProvider).valueOrNull ?? const [];
    return Scaffold(
      appBar: AppBar(title: const Text('Nouvelle réclamation')),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        TextField(controller: _subject, style: big, maxLength: 120,
            decoration: const InputDecoration(labelText: 'Sujet (ex. Livraison en retard)')),
        const SizedBox(height: 8),
        TextField(controller: _body, style: big, maxLines: 5, maxLength: 2000,
            decoration: const InputDecoration(labelText: 'Expliquez-nous (facultatif)')),
        const SizedBox(height: 12),
        if (orders.isNotEmpty)
          DropdownButtonFormField<String?>(
            value: orders.any((o) => o.id == _orderId) ? _orderId : null,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Commande concernée (facultatif)'),
            style: big.copyWith(color: Theme.of(context).colorScheme.onSurface),
            items: [
              const DropdownMenuItem(value: null, child: Text('Aucune')),
              for (final o in orders.take(20))
                DropdownMenuItem(value: o.id,
                    child: Text('${o.merchantName} · ${dateFr(o.createdAt)} · ${euro(o.totalCents)}',
                        overflow: TextOverflow.ellipsis)),
            ],
            onChanged: (v) => setState(() => _orderId = v),
          ),
        if (_error != null)
          Padding(padding: const EdgeInsets.only(top: 12),
              child: Text(_error!, style: const TextStyle(color: Colors.red, fontSize: 18))),
        const SizedBox(height: 20),
        FilledButton(onPressed: _busy ? null : _send, child: const Text('Envoyer ma réclamation')),
      ]),
    );
  }
}

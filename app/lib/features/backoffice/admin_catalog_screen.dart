import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/ui.dart';
import '../health/health_utils.dart' show parseEuros;
import '../shopping/shopping_models.dart' show euro;

SupabaseClient get _db => Supabase.instance.client;

/// Catalogue administrable à la main (aucune connexion aux enseignes).
class AdminCatalogScreen extends StatefulWidget {
  const AdminCatalogScreen({super.key});
  @override
  State<AdminCatalogScreen> createState() => _AdminCatalogScreenState();
}

class _AdminCatalogScreenState extends State<AdminCatalogScreen> {
  late Future<List<Map<String, dynamic>>> _f = _load();
  Future<List<Map<String, dynamic>>> _load() => _db.from('merchants').select().order('name');
  void _reload() => setState(() => _f = _load());

  Future<void> _add() async {
    final name = TextEditingController();
    final cat = TextEditingController();
    bool demo = false;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('Nouveau commerce'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: name, style: const TextStyle(fontSize: 19), decoration: const InputDecoration(labelText: 'Nom')),
            const SizedBox(height: 10),
            TextField(controller: cat, style: const TextStyle(fontSize: 19),
                decoration: const InputDecoration(labelText: 'Catégorie (boulangerie, pharmacie…)')),
            SwitchListTile(contentPadding: EdgeInsets.zero,
                title: const Text('Commerce de démonstration', style: TextStyle(fontSize: 18)),
                value: demo, onChanged: (v) => setS(() => demo = v)),
            const Text('Paiement : directement auprès du commerçant.', style: TextStyle(fontSize: 15)),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler', style: TextStyle(fontSize: 19))),
            TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Créer', style: TextStyle(fontSize: 19))),
          ],
        ),
      ),
    );
    if (ok != true || name.text.trim().isEmpty || cat.text.trim().isEmpty) return;
    try {
      await _db.from('merchants').insert({
        'name': name.text.trim(), 'category': cat.text.trim().toLowerCase(),
        'payment_mode': 'merchant_direct', 'is_demo': demo,
      });
      _reload();
    } catch (_) {
      if (mounted) toast(context, 'Création impossible.');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Commerces et catalogues')),
        body: FutureBuilder<List<Map<String, dynamic>>>(
          future: _f,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
            if (snap.hasError) return const Center(child: Text('Accès refusé ou indisponible.', style: TextStyle(fontSize: 19)));
            final list = snap.data!;
            return ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 110),
              itemCount: list.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (_, i) {
                final m = list[i];
                return Card(
                  child: ListTile(
                    contentPadding: const EdgeInsets.all(14),
                    title: Text(m['name'], style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                    subtitle: Text('${m['category']}${m['is_demo'] == true ? ' · démonstration' : ''}',
                        style: const TextStyle(fontSize: 17)),
                    trailing: Switch(
                      value: m['is_active'] == true,
                      onChanged: (v) async {
                        try {
                          await _db.from('merchants').update({'is_active': v}).eq('id', m['id']);
                          _reload();
                        } catch (_) {
                          if (context.mounted) toast(context, 'Modification impossible.');
                        }
                      },
                    ),
                    onTap: () => Navigator.push(context, MaterialPageRoute(
                        builder: (_) => _ProductsAdmin(merchantId: m['id'], merchantName: m['name']))),
                  ),
                );
              },
            );
          },
        ),
        floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
        floatingActionButton: SizedBox(
          height: 64,
          child: FloatingActionButton.extended(
            icon: const Icon(Icons.add, size: 30),
            label: const Text('Ajouter un commerce', style: TextStyle(fontSize: 20)),
            onPressed: _add,
          ),
        ),
      );
}

class _ProductsAdmin extends StatefulWidget {
  final String merchantId, merchantName;
  const _ProductsAdmin({required this.merchantId, required this.merchantName});
  @override
  State<_ProductsAdmin> createState() => _ProductsAdminState();
}

class _ProductsAdminState extends State<_ProductsAdmin> {
  late Future<List<Map<String, dynamic>>> _f = _load();
  Future<List<Map<String, dynamic>>> _load() =>
      _db.from('products').select().eq('merchant_id', widget.merchantId).order('name');
  void _reload() => setState(() => _f = _load());

  Future<void> _edit([Map<String, dynamic>? p]) async {
    final name = TextEditingController(text: p?['name']);
    final descr = TextEditingController(text: p?['description']);
    final cat = TextEditingController(text: p?['category']);
    final price = TextEditingController(text: p == null ? '' : ((p['price_cents'] as int) / 100).toStringAsFixed(2));
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(p == null ? 'Nouveau produit' : 'Modifier le produit'),
        content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: name, style: const TextStyle(fontSize: 19), decoration: const InputDecoration(labelText: 'Nom')),
          const SizedBox(height: 10),
          TextField(controller: descr, style: const TextStyle(fontSize: 19), decoration: const InputDecoration(labelText: 'Description')),
          const SizedBox(height: 10),
          TextField(controller: cat, style: const TextStyle(fontSize: 19), decoration: const InputDecoration(labelText: 'Catégorie')),
          const SizedBox(height: 10),
          TextField(controller: price, style: const TextStyle(fontSize: 19),
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Prix', suffixText: '€')),
        ])),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler', style: TextStyle(fontSize: 19))),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Enregistrer', style: TextStyle(fontSize: 19))),
        ],
      ),
    );
    if (ok != true) return;
    final cents = parseEuros(price.text);
    if (name.text.trim().isEmpty || cents == null) {
      if (mounted) toast(context, 'Nom et prix valides obligatoires.');
      return;
    }
    final row = {
      'merchant_id': widget.merchantId, 'name': name.text.trim(),
      'description': descr.text.trim().isEmpty ? null : descr.text.trim(),
      'category': cat.text.trim().isEmpty ? null : cat.text.trim(), 'price_cents': cents,
    };
    try {
      if (p == null) {
        await _db.from('products').insert(row);
      } else {
        await _db.from('products').update(row).eq('id', p['id']);
      }
      _reload();
    } catch (_) {
      if (mounted) toast(context, 'Enregistrement impossible.');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(widget.merchantName)),
        body: FutureBuilder<List<Map<String, dynamic>>>(
          future: _f,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
            if (snap.hasError) return const Center(child: Text('Indisponible.', style: TextStyle(fontSize: 19)));
            final list = snap.data!;
            if (list.isEmpty) return const Center(child: Text('Aucun produit.', style: TextStyle(fontSize: 20)));
            return ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 110),
              itemCount: list.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (_, i) {
                final p = list[i];
                return Card(
                  child: ListTile(
                    contentPadding: const EdgeInsets.all(12),
                    title: Text(p['name'], style: const TextStyle(fontSize: 21, fontWeight: FontWeight.bold)),
                    subtitle: Text(euro(p['price_cents'] as int), style: const TextStyle(fontSize: 18)),
                    onTap: () => _edit(p),
                    trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                      Switch(
                        value: p['is_available'] == true,
                        onChanged: (v) async {
                          try {
                            await _db.from('products').update({'is_available': v}).eq('id', p['id']);
                            _reload();
                          } catch (_) {
                            if (context.mounted) toast(context, 'Modification impossible.');
                          }
                        },
                      ),
                      IconButton(
                        tooltip: 'Supprimer', icon: const Icon(Icons.delete_outline),
                        onPressed: () async {
                          if (!await confirmDialog(context, 'Supprimer ce produit ?')) return;
                          try {
                            await _db.from('products').delete().eq('id', p['id']);
                            _reload();
                          } catch (_) {
                            if (context.mounted) toast(context, 'Suppression impossible (déjà commandé ?). Désactivez-le plutôt.');
                          }
                        },
                      ),
                    ]),
                  ),
                );
              },
            );
          },
        ),
        floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
        floatingActionButton: SizedBox(
          height: 64,
          child: FloatingActionButton.extended(
            icon: const Icon(Icons.add, size: 30),
            label: const Text('Ajouter un produit', style: TextStyle(fontSize: 20)),
            onPressed: () => _edit(),
          ),
        ),
      );
}

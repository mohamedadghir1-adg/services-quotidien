import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../shopping/shopping_models.dart' show euro;
import 'book_screen.dart';
import 'compare_screen.dart';
import 'services_models.dart';
import 'services_repository.dart';

class ProvidersScreen extends ConsumerStatefulWidget {
  final ServiceCategory category;
  const ProvidersScreen({super.key, required this.category});
  @override
  ConsumerState<ProvidersScreen> createState() => _ProvidersScreenState();
}

class _ProvidersScreenState extends ConsumerState<ProvidersScreen> {
  late final Future<List<ServicePro>> _f;
  String _q = '';
  String _sort = 'rating';
  final Set<String> _selected = {};

  @override
  void initState() {
    super.initState();
    _f = ref.read(servicesRepositoryProvider).providers(widget.category.key);
  }

  List<ServicePro> _prepare(List<ServicePro> all) {
    final l = all.where((p) => p.name.toLowerCase().contains(_q.toLowerCase())).toList();
    switch (_sort) {
      case 'price':
        l.sort((a, b) => (a.hourlyRateCents ?? 1 << 30).compareTo(b.hourlyRateCents ?? 1 << 30));
      case 'name':
        l.sort((a, b) => a.name.compareTo(b.name));
      default:
        l.sort((a, b) => (b.rating ?? 0).compareTo(a.rating ?? 0));
    }
    return l;
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(widget.category.label)),
        body: FutureBuilder<List<ServicePro>>(
          future: _f,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
            if (snap.hasError) return const Center(child: Text('Prestataires indisponibles.', style: TextStyle(fontSize: 20)));
            final all = snap.data!;
            final list = _prepare(all);
            return Column(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: Row(children: [
                  Expanded(child: TextField(
                    style: const TextStyle(fontSize: 19),
                    decoration: const InputDecoration(hintText: 'Rechercher', prefixIcon: Icon(Icons.search)),
                    onChanged: (v) => setState(() => _q = v),
                  )),
                  const SizedBox(width: 10),
                  DropdownButton<String>(
                    value: _sort,
                    style: TextStyle(fontSize: 18, color: Theme.of(context).colorScheme.onSurface),
                    items: const [
                      DropdownMenuItem(value: 'rating', child: Text('Mieux notés')),
                      DropdownMenuItem(value: 'price', child: Text('Moins chers')),
                      DropdownMenuItem(value: 'name', child: Text('Nom')),
                    ],
                    onChanged: (v) => setState(() => _sort = v ?? _sort),
                  ),
                ]),
              ),
              Expanded(
                child: list.isEmpty
                    ? const Center(child: Text('Aucun prestataire trouvé.', style: TextStyle(fontSize: 20)))
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 110),
                        itemCount: list.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 10),
                        itemBuilder: (_, i) {
                          final p = list[i];
                          return Card(
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text(p.name, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                                Text('${p.rating == null ? 'Pas de note' : '★ ${p.rating!.toStringAsFixed(1)}'}'
                                    '${p.hourlyRateCents == null ? '' : ' · ${euro(p.hourlyRateCents!)} / heure'}',
                                    style: const TextStyle(fontSize: 19)),
                                if (p.description != null)
                                  Text(p.description!, style: const TextStyle(fontSize: 17)),
                                if (p.isDemo)
                                  const Text('Prestataire de démonstration', style: TextStyle(fontSize: 15, fontStyle: FontStyle.italic)),
                                const SizedBox(height: 8),
                                Row(children: [
                                  Expanded(child: FilledButton(
                                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
                                    onPressed: () => Navigator.push(context,
                                        MaterialPageRoute(builder: (_) => BookScreen(provider: p))),
                                    child: const Text('Réserver', style: TextStyle(fontSize: 19)),
                                  )),
                                  const SizedBox(width: 10),
                                  FilterChip(
                                    label: const Text('Comparer', style: TextStyle(fontSize: 17)),
                                    selected: _selected.contains(p.id),
                                    onSelected: (v) => setState(() {
                                      if (v && _selected.length < 3) {
                                        _selected.add(p.id);
                                      } else if (!v) {
                                        _selected.remove(p.id);
                                      } else {
                                        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                                            content: Text('3 prestataires maximum à comparer.', style: TextStyle(fontSize: 18))));
                                      }
                                    }),
                                  ),
                                ]),
                              ]),
                            ),
                          );
                        },
                      ),
              ),
            ]);
          },
        ),
        floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
        floatingActionButton: _selected.length < 2
            ? null
            : SizedBox(
                height: 64,
                child: FloatingActionButton.extended(
                  icon: const Icon(Icons.compare_arrows, size: 30),
                  label: Text('Comparer (${_selected.length})', style: const TextStyle(fontSize: 20)),
                  onPressed: () async {
                    final all = await _f;
                    if (!context.mounted) return;
                    Navigator.push(context, MaterialPageRoute(
                        builder: (_) => CompareScreen(providers: all.where((p) => _selected.contains(p.id)).toList())));
                  },
                ),
              ),
      );
}

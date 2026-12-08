import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../health/health_utils.dart';
import 'complaints_repository.dart';
import 'new_complaint_screen.dart';

class MyComplaintsScreen extends ConsumerWidget {
  const MyComplaintsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(myComplaintsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Mes réclamations')),
      body: data.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => const Center(child: Text('Réclamations indisponibles.', style: TextStyle(fontSize: 20))),
        data: (list) => list.isEmpty
            ? const Center(child: Padding(padding: EdgeInsets.all(24),
                child: Text('Aucune réclamation.\nSi vous rencontrez un problème, nous sommes là pour vous aider.',
                    textAlign: TextAlign.center, style: TextStyle(fontSize: 21))))
            : RefreshIndicator(
                onRefresh: () async => ref.refresh(myComplaintsProvider.future),
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 110),
                  itemCount: list.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (_, i) {
                    final c = list[i];
                    final when = DateTime.parse(c['created_at']).toLocal();
                    final merchant = c['orders']?['merchants']?['name'];
                    final answered = c['status'] == 'resolved' || c['status'] == 'rejected';
                    return Card(
                      color: answered ? Colors.green.shade50 : null,
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(c['subject'], style: const TextStyle(fontSize: 21, fontWeight: FontWeight.bold, color: Colors.black87)),
                          Text('${dateFr(when)} · ${complaintStatusLabels[c['status']] ?? c['status']}'
                              '${merchant == null ? '' : ' · commande $merchant'}',
                              style: const TextStyle(fontSize: 17, color: Colors.black87)),
                          if (c['body'] != null)
                            Padding(padding: const EdgeInsets.only(top: 6),
                                child: Text(c['body'], style: const TextStyle(fontSize: 17, color: Colors.black87))),
                          if (c['response'] != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 10),
                              child: Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                    color: Colors.white, borderRadius: BorderRadius.circular(10),
                                    border: Border.all(color: Colors.green.shade300)),
                                child: Text('Réponse : ${c['response']}',
                                    style: const TextStyle(fontSize: 18, color: Colors.black87)),
                              ),
                            ),
                        ]),
                      ),
                    );
                  },
                ),
              ),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      floatingActionButton: SizedBox(
        height: 64,
        child: FloatingActionButton.extended(
          icon: const Icon(Icons.edit_note, size: 32),
          label: const Text('Faire une réclamation', style: TextStyle(fontSize: 20)),
          onPressed: () async {
            final sent = await Navigator.push<bool>(
                context, MaterialPageRoute(builder: (_) => const NewComplaintScreen()));
            if (sent == true) ref.invalidate(myComplaintsProvider);
          },
        ),
      ),
    );
  }
}

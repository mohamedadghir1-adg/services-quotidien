import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/role.dart';
import 'backoffice_repository.dart';
import 'support_labels.dart';

class BackofficeHome extends ConsumerWidget {
  const BackofficeHome({super.key});

  Widget _btn(BuildContext c, IconData i, String t, String route, Color col) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: SizedBox(
          height: 80,
          child: FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: col),
            icon: Icon(i, size: 34), label: Text(t, style: const TextStyle(fontSize: 22)),
            onPressed: () => c.push(route),
          ),
        ),
      );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final role = ref.watch(myRoleProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Espace professionnel')),
      body: role.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => const Center(child: Text('Indisponible.', style: TextStyle(fontSize: 20))),
        data: (r) {
          if (!isStaffRole(r)) {
            return const Center(child: Padding(padding: EdgeInsets.all(24),
                child: Text('Cet espace est réservé aux conseillers et administrateurs.',
                    style: TextStyle(fontSize: 22))));
          }
          final admin = isAdminRole(r);
          return ListView(padding: const EdgeInsets.all(16), children: [
            Text('Connecté en tant que : ${roleLabels[r]}', style: const TextStyle(fontSize: 18)),
            const SizedBox(height: 12),
            if (admin) const _Stats(),
            _btn(context, Icons.support_agent, 'Demandes d\'aide', '/admin/aide', const Color(0xFFC62828)),
            if (admin) ...[
              _btn(context, Icons.local_shipping, 'Commandes', '/admin/commandes', const Color(0xFFEF6C00)),
              _btn(context, Icons.storefront, 'Commerces et catalogues', '/admin/catalogue', const Color(0xFF2E7D32)),
              _btn(context, Icons.home_repair_service, 'Services à domicile', '/admin/services', const Color(0xFF4E342E)),
              _btn(context, Icons.report_problem, 'Réclamations', '/admin/reclamations', const Color(0xFFAD1457)),
              _btn(context, Icons.people, 'Utilisateurs et rôles', '/admin/utilisateurs', const Color(0xFF1565C0)),
            ],
          ]);
        },
      ),
    );
  }
}

class _Stats extends ConsumerWidget {
  const _Stats();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final o = ref.watch(adminOverviewProvider);
    return o.when(
      loading: () => const SizedBox.shrink(),
      error: (_, __) => const SizedBox.shrink(),
      data: (d) {
        final byStatus = Map<String, dynamic>.from(d['orders_by_status'] as Map);
        return Card(
          margin: const EdgeInsets.only(bottom: 16),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Statistiques', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
              const SizedBox(height: 6),
              Text('Utilisateurs : ${d['users']} · Équipe : ${d['staff']}', style: const TextStyle(fontSize: 19)),
              Text('Demandes d\'aide ouvertes : ${d['open_requests']}', style: const TextStyle(fontSize: 19)),
              Text('Réclamations ouvertes : ${d['open_complaints']}', style: const TextStyle(fontSize: 19)),
              const SizedBox(height: 6),
              if (byStatus.isEmpty) const Text('Aucune commande.', style: TextStyle(fontSize: 19)),
              for (final e in byStatus.entries)
                Text('Commandes ${orderStatusLabels[e.key]?.toLowerCase() ?? e.key} : ${e.value}',
                    style: const TextStyle(fontSize: 19)),
            ]),
          ),
        );
      },
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/role.dart';
import '../../core/ui.dart';
import 'backoffice_repository.dart';

class AdminUsersScreen extends ConsumerStatefulWidget {
  const AdminUsersScreen({super.key});
  @override
  ConsumerState<AdminUsersScreen> createState() => _AdminUsersScreenState();
}

class _AdminUsersScreenState extends ConsumerState<AdminUsersScreen> {
  String _q = '';
  late Future<List<Json>> _f = _load();
  Future<List<Json>> _load() => ref.read(backofficeRepositoryProvider).users(_q);

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(myRoleProvider).valueOrNull ?? 'admin';
    final assignable = me == 'super_admin' ? ['owner', 'advisor', 'admin', 'super_admin'] : ['owner', 'advisor'];
    return Scaffold(
      appBar: AppBar(title: const Text('Utilisateurs et rôles')),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: TextField(
            style: const TextStyle(fontSize: 20),
            decoration: const InputDecoration(hintText: 'Rechercher par nom', prefixIcon: Icon(Icons.search)),
            onChanged: (v) { _q = v; setState(() => _f = _load()); },
          ),
        ),
        Expanded(
          child: FutureBuilder<List<Json>>(
            future: _f,
            builder: (context, snap) {
              if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
              if (snap.hasError) return const Center(child: Text('Accès refusé ou indisponible.', style: TextStyle(fontSize: 19)));
              final list = snap.data!;
              return ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                itemCount: list.length,
                separatorBuilder: (_, __) => const Divider(),
                itemBuilder: (_, i) {
                  final u = list[i];
                  final role = u['role'] as String;
                  final canEdit = assignable.contains(role);
                  return ListTile(
                    title: Text((u['name'] ?? 'Sans nom').toString(), style: const TextStyle(fontSize: 20)),
                    subtitle: Text(roleLabels[role] ?? role, style: const TextStyle(fontSize: 17)),
                    trailing: canEdit
                        ? DropdownButton<String>(
                            value: role,
                            items: [for (final r in assignable)
                              DropdownMenuItem(value: r, child: Text(roleLabels[r] ?? r))],
                            onChanged: (v) async {
                              if (v == null || v == role) return;
                              if (!await confirmDialog(context, 'Passer ${u['name']} en « ${roleLabels[v]} » ?')) return;
                              try {
                                await ref.read(backofficeRepositoryProvider).setRole(u['id'], v);
                                setState(() => _f = _load());
                              } catch (_) {
                                if (context.mounted) toast(context, 'Changement refusé.');
                              }
                            },
                          )
                        : null,
                  );
                },
              );
            },
          ),
        ),
      ]),
    );
  }
}

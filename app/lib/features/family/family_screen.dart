import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/acting_for.dart';
import '../shopping/cart.dart';
import 'family_models.dart';
import 'family_repository.dart';

class FamilyScreen extends ConsumerWidget {
  const FamilyScreen({super.key});

  String _err(Object e) {
    final s = e.toString();
    if (s.contains('invalid_email')) return 'Adresse e-mail invalide.';
    if (s.contains('self_invite')) return 'Vous ne pouvez pas vous inviter vous-même.';
    if (s.contains('already_invited')) return 'Cette personne est déjà invitée.';
    return 'Action impossible. Réessayez ou demandez de l\'aide.';
  }

  void _toast(BuildContext c, String m) => ScaffoldMessenger.of(c)
      .showSnackBar(SnackBar(content: Text(m, style: const TextStyle(fontSize: 18))));

  Future<void> _run(BuildContext context, WidgetRef ref, Future<void> Function() fn,
      {String? ok}) async {
    try {
      await fn();
      ref.invalidate(familyOverviewProvider);
      ref.invalidate(familyActivityProvider);
      if (ok != null && context.mounted) _toast(context, ok);
    } catch (e) {
      if (context.mounted) _toast(context, _err(e));
    }
  }

  Future<void> _invite(BuildContext context, WidgetRef ref) async {
    final ctrl = TextEditingController();
    final email = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Inviter un proche'),
        content: TextField(
          controller: ctrl, autofocus: true, keyboardType: TextInputType.emailAddress,
          style: const TextStyle(fontSize: 20),
          decoration: const InputDecoration(labelText: 'Son adresse e-mail'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx),
              child: const Text('Annuler', style: TextStyle(fontSize: 19))),
          TextButton(onPressed: () => Navigator.pop(ctx, ctrl.text),
              child: const Text('Inviter', style: TextStyle(fontSize: 19))),
        ],
      ),
    );
    if (email == null || email.trim().isEmpty || !context.mounted) return;
    await _run(context, ref, () => ref.read(familyRepositoryProvider).invite(email),
        ok: 'Invitation enregistrée. Votre proche la verra en se connectant avec cette adresse.');
  }

  Future<void> _editPermissions(BuildContext context, WidgetRef ref, FamilyMember m) async {
    final perms = {for (final k in permissionLabels.keys) k: m.perms[k] ?? false};
    final saved = await showModalBottomSheet<bool>(
      context: context, isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => SafeArea(
          child: ListView(padding: const EdgeInsets.all(20), shrinkWrap: true, children: [
            Text('Ce que ${m.name ?? m.email} peut faire',
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
            for (final e in permissionLabels.entries)
              SwitchListTile(
                title: Text(e.value, style: const TextStyle(fontSize: 20)),
                value: perms[e.key]!,
                onChanged: (v) => setS(() => perms[e.key] = v),
              ),
            const SizedBox(height: 8),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Enregistrer')),
          ]),
        ),
      ),
    );
    if (saved == true && context.mounted) {
      await _run(context, ref, () => ref.read(familyRepositoryProvider).setPermissions(m.id, perms),
          ok: 'Autorisations enregistrées.');
    }
  }

  Future<bool> _confirm(BuildContext context, String title) async =>
      await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(title),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Non', style: TextStyle(fontSize: 19))),
            TextButton(onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Oui', style: TextStyle(fontSize: 19))),
          ],
        ),
      ) ?? false;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final overview = ref.watch(familyOverviewProvider);
    final activity = ref.watch(familyActivityProvider);
    const h = TextStyle(fontSize: 24, fontWeight: FontWeight.bold);
    return Scaffold(
      appBar: AppBar(title: const Text('Ma famille')),
      body: overview.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => const Center(child: Text('Espace famille indisponible.', style: TextStyle(fontSize: 20))),
        data: (o) => ListView(padding: const EdgeInsets.all(16), children: [
          const Text('Mes proches', style: h),
          const SizedBox(height: 8),
          if (o.mine.isEmpty)
            const Text('Vous n\'avez invité personne pour le moment.', style: TextStyle(fontSize: 18)),
          for (final m in o.mine)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(m.name ?? m.email, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                  Text(m.accepted ? 'Lien actif' : 'Invitation en attente : ${m.email}',
                      style: const TextStyle(fontSize: 17)),
                  const SizedBox(height: 8),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    OutlinedButton.icon(
                      icon: const Icon(Icons.tune),
                      label: const Text('Autorisations', style: TextStyle(fontSize: 18)),
                      onPressed: () => _editPermissions(context, ref, m),
                    ),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.person_remove),
                      label: Text(m.accepted ? 'Retirer' : 'Annuler', style: const TextStyle(fontSize: 18)),
                      onPressed: () async {
                        if (await _confirm(context, m.accepted ? 'Retirer ce proche ?' : 'Annuler l\'invitation ?')
                            && context.mounted) {
                          await _run(context, ref, () => ref.read(familyRepositoryProvider).remove(m.id));
                        }
                      },
                    ),
                  ]),
                ]),
              ),
            ),
          const SizedBox(height: 8),
          FilledButton.icon(
            icon: const Icon(Icons.person_add), label: const Text('Inviter un proche'),
            onPressed: () => _invite(context, ref)),
          const SizedBox(height: 28),
          const Text('Je suis proche de', style: h),
          const SizedBox(height: 8),
          if (o.incoming.isEmpty)
            const Text('Personne ne vous a invité pour le moment.', style: TextStyle(fontSize: 18)),
          for (final l in o.incoming)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(l.ownerName, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                  if (!l.accepted) ...[
                    const Text('Vous invite à l\'aider dans son quotidien.', style: TextStyle(fontSize: 18)),
                    const SizedBox(height: 8),
                    Row(children: [
                      Expanded(child: FilledButton(
                        onPressed: () => _run(context, ref,
                            () => ref.read(familyRepositoryProvider).respond(l.id, true), ok: 'Invitation acceptée.'),
                        child: const Text('Accepter'))),
                      const SizedBox(width: 12),
                      Expanded(child: OutlinedButton(
                        style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(64)),
                        onPressed: () => _run(context, ref,
                            () => ref.read(familyRepositoryProvider).respond(l.id, false)),
                        child: const Text('Refuser', style: TextStyle(fontSize: 20)))),
                    ]),
                  ] else ...[
                    for (final e in permissionLabels.entries)
                      if (l.perms[e.key] == true)
                        Text('✓ ${e.value}', style: const TextStyle(fontSize: 18)),
                    if (!l.perms.values.any((v) => v))
                      const Text('Aucune autorisation accordée pour le moment.', style: TextStyle(fontSize: 18)),
                    const SizedBox(height: 8),
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      FilledButton(
                        style: FilledButton.styleFrom(minimumSize: const Size(200, 56)),
                        onPressed: () {
                          ref.read(cartProvider.notifier).clear();
                          ref.read(actingOwnerProvider.notifier).state = ActingFor(l.ownerId, l.ownerName);
                          context.go('/');
                        },
                        child: Text('Gérer le compte de ${l.ownerName}', style: const TextStyle(fontSize: 18)),
                      ),
                      OutlinedButton(
                        onPressed: () async {
                          if (await _confirm(context, 'Quitter ce lien ?') && context.mounted) {
                            if (ref.read(actingOwnerProvider)?.id == l.ownerId) {
                              ref.read(actingOwnerProvider.notifier).state = null;
                            }
                            await _run(context, ref, () => ref.read(familyRepositoryProvider).remove(l.id));
                          }
                        },
                        child: const Text('Quitter', style: TextStyle(fontSize: 18)),
                      ),
                    ]),
                  ],
                ]),
              ),
            ),
          const SizedBox(height: 28),
          const Text('Activité de mes proches', style: h),
          const SizedBox(height: 8),
          activity.when(
            loading: () => const Padding(padding: EdgeInsets.all(8), child: CircularProgressIndicator()),
            error: (_, __) => const Text('Activité indisponible.', style: TextStyle(fontSize: 18)),
            data: (rows) => rows.isEmpty
                ? const Text('Aucune intervention de vos proches.', style: TextStyle(fontSize: 18))
                : Column(children: [
                    for (final r in rows.take(20))
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.history),
                        title: Text(r.text, style: const TextStyle(fontSize: 17)),
                      ),
                  ]),
          ),
          const SizedBox(height: 40),
        ]),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/acting_for.dart';

final healthConsentProvider = FutureProvider.autoDispose<bool>((ref) async {
  final owner = ref.watch(actingOwnerProvider)?.id;
  final r = await Supabase.instance.client.rpc('health_consent', params: {'p_owner': owner});
  return r == true;
});

/// Affiche son contenu seulement si le titulaire a consenti au traitement de ses données de santé.
class ConsentGate extends ConsumerWidget {
  final Widget child;
  const ConsentGate({super.key, required this.child});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final consent = ref.watch(healthConsentProvider);
    final acting = ref.watch(actingOwnerProvider);
    return consent.when(
      loading: () => const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (_, __) => Scaffold(
          appBar: AppBar(),
          body: const Center(child: Text('Espace santé indisponible.', style: TextStyle(fontSize: 20)))),
      data: (ok) {
        if (ok) return child;
        if (acting != null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Ma santé')),
            body: Padding(
              padding: const EdgeInsets.all(24),
              child: Text('${acting.name} doit d\'abord donner son accord pour que ses '
                  'informations de santé soient utilisées dans l\'application.',
                  style: const TextStyle(fontSize: 22)),
            ),
          );
        }
        return Scaffold(
          appBar: AppBar(title: const Text('Vos informations de santé')),
          body: ListView(padding: const EdgeInsets.all(24), children: [
            // TODO : texte à faire valider par un juriste / DPO avant mise en production.
            const Text(
              'Pour utiliser cet espace, vous acceptez que vos informations de santé '
              '(médicaments, garanties de mutuelle, remboursements) soient enregistrées '
              'dans l\'application, uniquement pour vous aider à les suivre.\n\n'
              'Vous choisissez qui peut les voir (vos proches, via « Ma famille »). '
              'Vous pourrez les supprimer à tout moment.',
              style: TextStyle(fontSize: 21, height: 1.4),
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: () async {
                try {
                  await Supabase.instance.client.rpc('give_health_consent');
                  ref.invalidate(healthConsentProvider);
                } catch (_) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                        content: Text('Enregistrement impossible. Réessayez.', style: TextStyle(fontSize: 18))));
                  }
                }
              },
              child: const Text('J\'accepte'),
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(60)),
              onPressed: () => context.go('/'),
              child: const Text('Plus tard', style: TextStyle(fontSize: 20)),
            ),
          ]),
        );
      },
    );
  }
}

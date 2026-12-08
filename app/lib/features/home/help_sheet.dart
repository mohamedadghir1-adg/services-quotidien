import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

// À remplacer par le vrai numéro du service client (config admin plus tard).
const supportPhone = '+33000000000';

const _requests = <String, String>{
  'callback': 'Être rappelé',
  'account_setup': 'M\'aider à créer mon compte',
  'profile_help': 'M\'aider à renseigner mes informations',
  'order_help': 'M\'aider à commander',
  'calendar_help': 'M\'aider à ajouter un rendez-vous',
  'insurance_setup': 'M\'aider pour ma mutuelle',
  'message': 'Envoyer une demande',
};

void showHelpSheet(BuildContext context) {
  showModalBottomSheet(
    context: context, isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: ListView(padding: const EdgeInsets.all(20), shrinkWrap: true, children: [
        const Text('Comment pouvons-nous vous aider ?',
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
        const SizedBox(height: 16),
        FilledButton.icon(
          icon: const Icon(Icons.call, size: 30),
          label: const Text('Appeler un conseiller'),
          onPressed: () => launchUrl(Uri.parse('tel:$supportPhone')),
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          icon: const Icon(Icons.list_alt),
          label: const Text('Mes demandes d\'aide', style: TextStyle(fontSize: 20)),
          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(60)),
          onPressed: () { Navigator.pop(ctx); context.push('/aide'); },
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          icon: const Icon(Icons.report_problem_outlined),
          label: const Text('Faire une réclamation', style: TextStyle(fontSize: 20)),
          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(60)),
          onPressed: () { Navigator.pop(ctx); context.push('/reclamations'); },
        ),
        const SizedBox(height: 10),
        for (final e in _requests.entries) Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: OutlinedButton(
            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(60)),
            onPressed: () => _send(ctx, e.key),
            child: Text(e.value, style: const TextStyle(fontSize: 20)),
          ),
        ),
      ]),
    ),
  );
}

Future<void> _send(BuildContext ctx, String type) async {
  final client = Supabase.instance.client;
  final uid = client.auth.currentUser?.id;
  if (uid == null) return;
  try {
    await client.from('support_requests').insert({'owner_id': uid, 'type': type});
    if (ctx.mounted) {
      Navigator.pop(ctx);
      ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(
          content: Text('Votre demande a été envoyée. Un conseiller va vous répondre.',
              style: TextStyle(fontSize: 18))));
    }
  } catch (_) {
    if (ctx.mounted) {
      ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(
          content: Text('Envoi impossible. Vous pouvez appeler un conseiller.',
              style: TextStyle(fontSize: 18))));
    }
  }
}

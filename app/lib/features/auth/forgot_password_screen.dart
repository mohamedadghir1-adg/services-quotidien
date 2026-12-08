import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});
  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _email = TextEditingController();
  String? _msg;

  Future<void> _send() async {
    try {
      await Supabase.instance.client.auth.resetPasswordForEmail(_email.text.trim());
    } catch (_) {}
    // Message identique dans tous les cas (ne révèle pas si le compte existe)
    setState(() => _msg = 'Si cette adresse est connue, un e-mail vient d\'être envoyé.');
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Mot de passe oublié'),
            leading: BackButton(onPressed: () => context.go('/login'))),
        body: ListView(padding: const EdgeInsets.all(24), children: [
          TextField(controller: _email, decoration: const InputDecoration(labelText: 'Adresse e-mail')),
          if (_msg != null) Padding(padding: const EdgeInsets.only(top: 16),
              child: Text(_msg!, style: const TextStyle(fontSize: 18))),
          const SizedBox(height: 24),
          FilledButton(onPressed: _send, child: const Text('Recevoir un lien')),
        ]),
      );
}

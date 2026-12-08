import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _email = TextEditingController();
  final _pwd = TextEditingController();
  bool _busy = false;
  String? _error;

  Future<void> _login() async {
    setState(() { _busy = true; _error = null; });
    try {
      await Supabase.instance.client.auth
          .signInWithPassword(email: _email.text.trim(), password: _pwd.text);
    } on AuthException {
      _error = 'Adresse e-mail ou mot de passe incorrect.';
    } catch (_) {
      _error = 'Connexion impossible. Vérifiez internet.';
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Connexion')),
        body: ListView(padding: const EdgeInsets.all(24), children: [
          TextField(controller: _email, keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email],
              decoration: const InputDecoration(labelText: 'Adresse e-mail')),
          const SizedBox(height: 16),
          TextField(controller: _pwd, obscureText: true,
              autofillHints: const [AutofillHints.password],
              decoration: const InputDecoration(labelText: 'Mot de passe')),
          if (_error != null) Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Text(_error!, style: const TextStyle(color: Colors.red, fontSize: 18))),
          const SizedBox(height: 24),
          FilledButton(onPressed: _busy ? null : _login, child: const Text('Me connecter')),
          const SizedBox(height: 16),
          OutlinedButton(onPressed: () => context.go('/signup'),
              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(56)),
              child: const Text('Créer un compte', style: TextStyle(fontSize: 20))),
          TextButton(onPressed: () => context.go('/forgot'),
              child: const Text('Mot de passe oublié ?', style: TextStyle(fontSize: 18))),
          const SizedBox(height: 24),
          const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text('Besoin d\'aide pour créer votre compte ? '
                  'Un conseiller peut vous accompagner par téléphone '
                  '(numéro à configurer).', style: TextStyle(fontSize: 18)),
            ),
          ),
        ]),
      );
}

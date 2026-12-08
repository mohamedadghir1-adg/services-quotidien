import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SignupScreen extends StatefulWidget {
  const SignupScreen({super.key});
  @override
  State<SignupScreen> createState() => _SignupScreenState();
}

class _SignupScreenState extends State<SignupScreen> {
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _pwd = TextEditingController();
  bool _busy = false;
  String? _msg;

  Future<void> _signup() async {
    if (_pwd.text.length < 10) {
      setState(() => _msg = 'Le mot de passe doit contenir au moins 10 caractères.');
      return;
    }
    setState(() { _busy = true; _msg = null; });
    try {
      await Supabase.instance.client.auth.signUp(
        email: _email.text.trim(), password: _pwd.text,
        data: {'full_name': _name.text.trim()});
      _msg = 'Compte créé. Vérifiez votre e-mail si une confirmation est demandée.';
    } on AuthException catch (e) {
      _msg = e.message;
    } catch (_) {
      _msg = 'Création impossible. Réessayez.';
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Créer un compte'),
            leading: BackButton(onPressed: () => context.go('/login'))),
        body: ListView(padding: const EdgeInsets.all(24), children: [
          TextField(controller: _name, decoration: const InputDecoration(labelText: 'Nom complet')),
          const SizedBox(height: 16),
          TextField(controller: _email, keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(labelText: 'Adresse e-mail')),
          const SizedBox(height: 16),
          TextField(controller: _pwd, obscureText: true,
              decoration: const InputDecoration(labelText: 'Mot de passe (10 caractères min.)')),
          if (_msg != null) Padding(padding: const EdgeInsets.only(top: 16),
              child: Text(_msg!, style: const TextStyle(fontSize: 18))),
          const SizedBox(height: 24),
          FilledButton(onPressed: _busy ? null : _signup, child: const Text('Créer mon compte')),
        ]),
      );
}

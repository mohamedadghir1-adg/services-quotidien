import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/ui.dart';

SupabaseClient get _db => Supabase.instance.client;

/// Mon compte : profil, mot de passe, export des données, suppression du compte.
class AccountScreen extends StatefulWidget {
  const AccountScreen({super.key});
  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _address = TextEditingController();
  final _postal = TextEditingController();
  final _city = TextEditingController();
  bool _loading = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final p = await _db.from('profiles')
          .select('full_name, phone, address_line, postal_code, city')
          .eq('id', _db.auth.currentUser!.id).single();
      _name.text = p['full_name'] ?? '';
      _phone.text = p['phone'] ?? '';
      _address.text = p['address_line'] ?? '';
      _postal.text = p['postal_code'] ?? '';
      _city.text = p['city'] ?? '';
    } catch (_) {
      _error = 'Impossible de charger votre profil.';
    }
    if (mounted) setState(() => _loading = false);
  }

  String? _clean(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();

  Future<void> _save() async {
    final phone = _phone.text.trim();
    if (_name.text.trim().isEmpty) {
      setState(() => _error = 'Merci d\'indiquer votre nom.');
      return;
    }
    if (phone.isNotEmpty && !RegExp(r'^[0-9+ .()-]{6,20}$').hasMatch(phone)) {
      setState(() => _error = 'Numéro de téléphone invalide.');
      return;
    }
    if (_postal.text.trim().length > 10) {
      setState(() => _error = 'Code postal invalide.');
      return;
    }
    setState(() { _saving = true; _error = null; });
    try {
      await _db.from('profiles').update({
        'full_name': _name.text.trim(),
        'phone': _clean(_phone),
        'address_line': _clean(_address),
        'postal_code': _clean(_postal),
        'city': _clean(_city),
      }).eq('id', _db.auth.currentUser!.id);
      if (mounted) toast(context, 'Informations enregistrées.');
    } catch (_) {
      if (mounted) setState(() => _error = 'Enregistrement impossible. Réessayez.');
    }
    if (mounted) setState(() => _saving = false);
  }

  Future<void> _passwordLink() async {
    final email = _db.auth.currentUser?.email;
    if (email == null) return;
    try {
      await _db.auth.resetPasswordForEmail(email);
    } catch (_) {}
    if (mounted) toast(context, 'Un e-mail vous a été envoyé pour changer votre mot de passe.');
  }

  Future<void> _export() async {
    try {
      final data = await _db.rpc('export_my_data');
      final text = const JsonEncoder.withIndent('  ').convert(data);
      if (!mounted) return;
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Mes données'),
          content: SizedBox(
            width: double.maxFinite, height: 320,
            child: SingleChildScrollView(child: SelectableText(text, style: const TextStyle(fontSize: 13))),
          ),
          actions: [
            TextButton(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: text));
                if (ctx.mounted) toast(ctx, 'Données copiées. Vous pouvez les coller dans un document.');
              },
              child: const Text('Copier', style: TextStyle(fontSize: 19)),
            ),
            TextButton(onPressed: () => Navigator.pop(ctx),
                child: const Text('Fermer', style: TextStyle(fontSize: 19))),
          ],
        ),
      );
    } catch (_) {
      if (mounted) toast(context, 'Export impossible. Réessayez.');
    }
  }

  Future<void> _delete() async {
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Supprimer mon compte'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Cette action est définitive. Tous vos rendez-vous, médicaments, informations de mutuelle, '
              'commandes, réclamations et autorisations de proches seront supprimés.',
              style: TextStyle(fontSize: 17)),
          const SizedBox(height: 12),
          const Text('Pour confirmer, écrivez SUPPRIMER :', style: TextStyle(fontSize: 17)),
          TextField(controller: ctrl, style: const TextStyle(fontSize: 20), textCapitalization: TextCapitalization.characters),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Annuler', style: TextStyle(fontSize: 19))),
          TextButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim() == 'SUPPRIMER'),
            child: Text('Supprimer', style: TextStyle(fontSize: 19, color: Colors.red.shade700)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _db.rpc('delete_my_account', params: {'p_confirm': 'SUPPRIMER'});
      await _db.auth.signOut();
    } catch (e) {
      if (!mounted) return;
      final s = e.toString();
      toast(context, s.contains('pending_orders')
          ? 'Vous avez une commande ou une réservation en cours. Attendez qu\'elle soit terminée ou annulez-la.'
          : s.contains('staff_cannot_delete')
              ? 'Un compte professionnel doit être supprimé par un administrateur.'
              : 'Suppression impossible. Demandez de l\'aide à un conseiller.');
    }
  }

  @override
  Widget build(BuildContext context) {
    const big = TextStyle(fontSize: 20);
    const h = TextStyle(fontSize: 24, fontWeight: FontWeight.bold);
    return Scaffold(
      appBar: AppBar(title: const Text('Mon compte')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.all(20), children: [
              const Text('Mes informations', style: h),
              const SizedBox(height: 12),
              TextField(controller: _name, style: big, decoration: const InputDecoration(labelText: 'Nom complet')),
              const SizedBox(height: 12),
              TextField(controller: _phone, style: big, keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(labelText: 'Téléphone')),
              const SizedBox(height: 12),
              TextField(controller: _address, style: big,
                  decoration: const InputDecoration(labelText: 'Adresse (numéro et rue)')),
              const SizedBox(height: 12),
              Row(children: [
                SizedBox(width: 140, child: TextField(controller: _postal, style: big,
                    keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Code postal'))),
                const SizedBox(width: 12),
                Expanded(child: TextField(controller: _city, style: big,
                    decoration: const InputDecoration(labelText: 'Ville'))),
              ]),
              if (_error != null)
                Padding(padding: const EdgeInsets.only(top: 12),
                    child: Text(_error!, style: const TextStyle(color: Colors.red, fontSize: 18))),
              const SizedBox(height: 16),
              FilledButton(onPressed: _saving ? null : _save, child: const Text('Enregistrer')),
              const SizedBox(height: 32),
              const Text('Connexion', style: h),
              const SizedBox(height: 8),
              Text(_db.auth.currentUser?.email ?? '', style: big),
              const SizedBox(height: 8),
              OutlinedButton(
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(60)),
                onPressed: _passwordLink,
                child: const Text('Changer mon mot de passe', style: big),
              ),
              const SizedBox(height: 32),
              const Text('Mes données', style: h),
              const SizedBox(height: 8),
              const Text('Vous pouvez consulter une copie de toutes les informations enregistrées à votre sujet.',
                  style: TextStyle(fontSize: 17)),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(60)),
                icon: const Icon(Icons.download),
                onPressed: _export,
                label: const Text('Exporter mes données', style: big),
              ),
              const SizedBox(height: 32),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(60), foregroundColor: Colors.red.shade700,
                    side: BorderSide(color: Colors.red.shade700)),
                icon: const Icon(Icons.delete_forever),
                onPressed: _delete,
                label: const Text('Supprimer mon compte', style: big),
              ),
              const SizedBox(height: 40),
            ]),
    );
  }
}

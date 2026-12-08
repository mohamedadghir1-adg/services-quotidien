import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../calendar/event_repository.dart';
import '../health/health_utils.dart';
import 'services_models.dart';
import 'services_repository.dart';

class BookScreen extends ConsumerStatefulWidget {
  final ServicePro provider;
  const BookScreen({super.key, required this.provider});
  @override
  ConsumerState<BookScreen> createState() => _BookScreenState();
}

class _BookScreenState extends ConsumerState<BookScreen> {
  DateTime _date = DateTime.now().add(const Duration(days: 2));
  TimeOfDay _time = const TimeOfDay(hour: 10, minute: 0);
  final _notes = TextEditingController();
  bool _busy = false;
  String? _error;

  String _msg(Object e) {
    final s = e.toString();
    if (s.contains('invalid_date')) return 'Choisissez un horaire au moins 1 heure à l\'avance.';
    if (s.contains('already_booked')) return 'Vous avez déjà demandé ce prestataire à cet horaire.';
    if (s.contains('provider_unavailable')) return 'Ce prestataire n\'est plus disponible.';
    if (s.contains('forbidden')) return 'Vous n\'avez pas l\'autorisation de réserver.';
    return 'La demande n\'a pas pu être envoyée. Réessayez ou demandez de l\'aide.';
  }

  Future<void> _send() async {
    final when = DateTime(_date.year, _date.month, _date.day, _time.hour, _time.minute);
    setState(() { _busy = true; _error = null; });
    try {
      await ref.read(servicesRepositoryProvider).book(
          providerId: widget.provider.id, when: when,
          notes: _notes.text.trim().isEmpty ? null : _notes.text.trim());
      ref.invalidate(myBookingsProvider);
      ref.invalidate(upcomingEventsProvider);
      if (!mounted) return;
      Navigator.of(context).popUntil((r) => r.isFirst);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Demande envoyée. Retrouvez-la dans « Mes réservations » et dans votre calendrier.',
              style: TextStyle(fontSize: 18))));
    } catch (e) {
      if (mounted) setState(() { _busy = false; _error = _msg(e); });
    }
  }

  @override
  Widget build(BuildContext context) {
    const big = TextStyle(fontSize: 20);
    final p = widget.provider;
    return Scaffold(
      appBar: AppBar(title: const Text('Réserver')),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        Text(p.name, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold)),
        const SizedBox(height: 16),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(60)),
          icon: const Icon(Icons.calendar_today), label: Text('Date : ${dateFr(_date)}', style: big),
          onPressed: () async {
            final d = await showDatePicker(context: context, initialDate: _date,
                firstDate: DateTime.now(), lastDate: DateTime.now().add(const Duration(days: 365)));
            if (d != null) setState(() => _date = d);
          }),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(60)),
          icon: const Icon(Icons.access_time), label: Text('Heure : ${_time.format(context)}', style: big),
          onPressed: () async {
            final t = await showTimePicker(context: context, initialTime: _time);
            if (t != null) setState(() => _time = t);
          }),
        const SizedBox(height: 16),
        TextField(controller: _notes, style: big, maxLines: 3, maxLength: 500,
            decoration: const InputDecoration(labelText: 'Précisions (facultatif)')),
        const SizedBox(height: 8),
        const Text('Votre demande sera confirmée par notre équipe. Le règlement se fait '
            'directement avec le prestataire.', style: TextStyle(fontSize: 17)),
        if (p.isDemo)
          const Padding(padding: EdgeInsets.only(top: 8),
              child: Text('Prestataire de démonstration : aucune intervention réelle.',
                  style: TextStyle(fontSize: 17, fontStyle: FontStyle.italic))),
        if (_error != null)
          Padding(padding: const EdgeInsets.only(top: 12),
              child: Text(_error!, style: const TextStyle(color: Colors.red, fontSize: 18))),
        const SizedBox(height: 20),
        FilledButton(onPressed: _busy ? null : _send, child: const Text('Envoyer ma demande')),
      ]),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'event_model.dart';
import 'event_repository.dart';

class AddEventScreen extends ConsumerStatefulWidget {
  const AddEventScreen({super.key});
  @override
  ConsumerState<AddEventScreen> createState() => _AddEventScreenState();
}

class _AddEventScreenState extends ConsumerState<AddEventScreen> {
  final _title = TextEditingController();
  final _location = TextEditingController();
  final _notes = TextEditingController();
  EventKind _kind = EventKind.medical;
  DateTime _date = DateTime.now().add(const Duration(days: 1));
  TimeOfDay _time = const TimeOfDay(hour: 10, minute: 0);
  final Set<int> _reminders = {1440, 120};
  bool _busy = false;
  String? _error;

  Future<void> _pickDate() async {
    final d = await showDatePicker(
        context: context, initialDate: _date,
        firstDate: DateTime.now(), lastDate: DateTime.now().add(const Duration(days: 730)));
    if (d != null) setState(() => _date = d);
  }

  Future<void> _pickTime() async {
    final t = await showTimePicker(context: context, initialTime: _time);
    if (t != null) setState(() => _time = t);
  }

  Future<void> _save() async {
    if (_title.text.trim().isEmpty) {
      setState(() => _error = 'Merci d\'indiquer un titre.');
      return;
    }
    final start = DateTime(_date.year, _date.month, _date.day, _time.hour, _time.minute);
    if (start.isBefore(DateTime.now())) {
      setState(() => _error = 'Ce rendez-vous est déjà passé.');
      return;
    }
    setState(() { _busy = true; _error = null; });
    try {
      await ref.read(eventRepositoryProvider).add(
            kind: _kind, title: _title.text.trim(), startsAt: start,
            location: _location.text.trim().isEmpty ? null : _location.text.trim(),
            notes: _notes.text.trim().isEmpty ? null : _notes.text.trim(),
            reminderOffsets: _reminders.toList()..sort(),
          );
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      setState(() { _busy = false; _error = 'Enregistrement impossible. Réessayez.'; });
    }
  }

  @override
  Widget build(BuildContext context) {
    const big = TextStyle(fontSize: 20);
    return Scaffold(
      appBar: AppBar(title: const Text('Nouveau rendez-vous')),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        DropdownButtonFormField<EventKind>(
          value: _kind,
          decoration: const InputDecoration(labelText: 'Type'),
          style: big.copyWith(color: Theme.of(context).colorScheme.onSurface),
          items: [for (final k in EventKind.values)
            DropdownMenuItem(value: k, child: Text(k.label))],
          onChanged: (v) => setState(() => _kind = v!),
        ),
        const SizedBox(height: 16),
        TextField(controller: _title, style: big,
            decoration: const InputDecoration(labelText: 'Titre (ex. Docteur Martin)')),
        const SizedBox(height: 16),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(60)),
          icon: const Icon(Icons.calendar_today),
          label: Text('Date : ${_date.day}/${_date.month}/${_date.year}', style: big),
          onPressed: _pickDate),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(60)),
          icon: const Icon(Icons.access_time),
          label: Text('Heure : ${_time.format(context)}', style: big),
          onPressed: _pickTime),
        const SizedBox(height: 16),
        TextField(controller: _location, style: big,
            decoration: const InputDecoration(labelText: 'Lieu (facultatif)')),
        const SizedBox(height: 16),
        TextField(controller: _notes, style: big, maxLines: 3,
            decoration: const InputDecoration(labelText: 'Notes (facultatif)')),
        const SizedBox(height: 20),
        const Text('Me rappeler :', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
        for (final e in reminderChoices.entries)
          CheckboxListTile(
            title: Text(e.value, style: big),
            value: _reminders.contains(e.key),
            onChanged: (v) => setState(() => v! ? _reminders.add(e.key) : _reminders.remove(e.key)),
          ),
        if (_error != null) Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(_error!, style: const TextStyle(color: Colors.red, fontSize: 18))),
        const SizedBox(height: 16),
        FilledButton(onPressed: _busy ? null : _save, child: const Text('Enregistrer')),
      ]),
    );
  }
}

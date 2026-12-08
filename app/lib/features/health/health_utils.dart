String dateFr(DateTime d) => '${d.day}/${d.month}/${d.year}';
String timeFr(DateTime d) => '${d.hour}h${d.minute.toString().padLeft(2, '0')}';

/// "12,50" -> 1250. Renvoie null si vide ou invalide.
int? parseEuros(String s) {
  final t = s.replaceAll(',', '.').replaceAll('€', '').trim();
  if (t.isEmpty) return null;
  final v = double.tryParse(t);
  if (v == null || v < 0 || v > 100000) return null;
  return (v * 100).round();
}

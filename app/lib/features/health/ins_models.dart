import 'health_utils.dart';

const benefitCategories = <String, String>{
  'osteopathie': 'Ostéopathie',
  'psychologue': 'Psychologue',
  'podologue': 'Podologue',
  'medecines_douces': 'Médecines douces',
  'optique': 'Optique',
  'dentaire': 'Dentaire',
  'audioprothese': 'Audioprothèse',
  'prevention': 'Prévention et bien-être',
};

class Usage {
  final String id, status;
  final DateTime usedOn;
  final int? reimbursedCents;
  Usage(Map<String, dynamic> m)
      : id = m['id'], status = m['status'],
        usedOn = DateTime.parse(m['used_on']),
        reimbursedCents = m['reimbursed_cents'] as int?;

  String get statusLabel => switch (status) {
        'confirmed' => 'Confirmé par la mutuelle',
        'rejected' => 'Refusé',
        'pending' => 'En attente',
        _ => 'À confirmer',
      };
}

class Benefit {
  final String id, category;
  final int? sessionsLimit, amountLimitCents;
  final DateTime periodStart, periodEnd;
  final List<Usage> usages;
  Benefit(Map<String, dynamic> m, this.usages)
      : id = m['id'], category = m['category'],
        sessionsLimit = m['yearly_sessions_limit'] as int?,
        amountLimitCents = m['yearly_amount_limit_cents'] as int?,
        periodStart = DateTime.parse(m['period_start']),
        periodEnd = DateTime.parse(m['period_end']);

  String get label => benefitCategories[category] ?? category;
  Iterable<Usage> get _active => usages.where((u) => u.status != 'rejected');
  int get sessionsUsed => _active.length;
  int? get sessionsLeft => sessionsLimit == null ? null : (sessionsLimit! - sessionsUsed).clamp(0, 9999).toInt();
  int get confirmedCents =>
      usages.where((u) => u.status == 'confirmed').fold(0, (a, u) => a + (u.reimbursedCents ?? 0));
  int get estimatedUsedCents => _active.fold(0, (a, u) => a + (u.reimbursedCents ?? 0));
  int get toConfirm => usages.where((u) => u.status == 'declared' || u.status == 'pending').length;
  DateTime? get lastUsed => usages.isEmpty ? null : usages.map((u) => u.usedOn).reduce((a, b) => a.isAfter(b) ? a : b);

  List<String> alerts(DateTime now) {
    final out = <String>[];
    final end = DateTime(periodEnd.year, periodEnd.month, periodEnd.day, 23, 59, 59);
    if (now.isAfter(end)) return ['Cette période est terminée.'];
    final left = sessionsLeft;
    if (left != null && left == 0) out.add('Forfait atteint : plus de séance disponible.');
    if (left != null && left > 0 && end.difference(now).inDays <= 60) {
      out.add('Il vous reste $left séance${left > 1 ? 's' : ''} à utiliser avant le ${dateFr(periodEnd)}.');
    }
    if (amountLimitCents != null && estimatedUsedCents >= amountLimitCents!) {
      out.add('Plafond en euros atteint (estimation).');
    }
    if (toConfirm > 0) {
      out.add('$toConfirm prestation${toConfirm > 1 ? 's' : ''} à confirmer auprès de votre mutuelle.');
    }
    return out;
  }
}

class UserInsurance {
  final String id, insurerName;
  final String? contractRef;
  final List<Benefit> benefits;
  const UserInsurance(this.id, this.insurerName, this.contractRef, this.benefits);
}

class Insurer {
  final String id, name;
  const Insurer(this.id, this.name);
}

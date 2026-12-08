enum BudgetPeriod {
  weekly('weekly', 'Cette semaine'),
  monthly('monthly', 'Ce mois-ci');

  final String db;
  final String label;
  const BudgetPeriod(this.db, this.label);

  /// Début de la période : lundi pour la semaine, 1er du mois pour le mois.
  DateTime start(DateTime now) {
    final d = DateTime(now.year, now.month, now.day);
    return this == weekly ? d.subtract(Duration(days: d.weekday - 1)) : DateTime(now.year, now.month, 1);
  }
}

enum AlertLevel { ok, near, exceeded }

class SpendLine {
  final String category;
  final int cents;
  const SpendLine(this.category, this.cents);
}

class SpendOrder {
  final DateTime createdAt;
  final String merchant;
  final int totalCents;
  final List<SpendLine> lines;
  const SpendOrder(this.createdAt, this.merchant, this.totalCents, this.lines);

  factory SpendOrder.fromMap(Map<String, dynamic> m) => SpendOrder(
        DateTime.parse(m['created_at']).toLocal(),
        (m['merchants']?['name'] ?? 'Commerce') as String,
        m['total_cents'] as int,
        [
          for (final i in (m['order_items'] as List))
            SpendLine(
              ((i['products']?['category']) ?? 'Autre') as String,
              (i['quantity'] as int) * (i['unit_price_cents'] as int),
            )
        ],
      );
}

class BudgetSetting {
  final int amountCents;
  final double threshold;
  const BudgetSetting(this.amountCents, this.threshold);
}

class BudgetData {
  final List<SpendOrder> orders;
  final Map<BudgetPeriod, BudgetSetting> budgets;
  const BudgetData(this.orders, this.budgets);

  Iterable<SpendOrder> _in(BudgetPeriod p) {
    final s = p.start(DateTime.now());
    return orders.where((o) => !o.createdAt.isBefore(s));
  }

  int spent(BudgetPeriod p) => _in(p).fold(0, (a, o) => a + o.totalCents);

  Map<String, int> byMerchant(BudgetPeriod p) {
    final m = <String, int>{};
    for (final o in _in(p)) { m[o.merchant] = (m[o.merchant] ?? 0) + o.totalCents; }
    return m;
  }

  Map<String, int> byCategory(BudgetPeriod p) {
    final m = <String, int>{};
    for (final o in _in(p)) {
      for (final l in o.lines) { m[l.category] = (m[l.category] ?? 0) + l.cents; }
    }
    return m;
  }

  int? remaining(BudgetPeriod p) {
    final b = budgets[p];
    return b == null ? null : b.amountCents - spent(p);
  }

  AlertLevel level(BudgetPeriod p) {
    final b = budgets[p];
    if (b == null) return AlertLevel.ok;
    final s = spent(p);
    if (s > b.amountCents) return AlertLevel.exceeded;
    if (s >= b.amountCents * b.threshold) return AlertLevel.near;
    return AlertLevel.ok;
  }
}

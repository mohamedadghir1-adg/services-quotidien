// Tests unitaires de la logique métier (Dart pur, sans interface).
import 'package:flutter_test/flutter_test.dart';
import 'package:services_quotidien/features/budget/budget_models.dart';
import 'package:services_quotidien/features/calendar/event_model.dart';
import 'package:services_quotidien/features/family/family_models.dart';
import 'package:services_quotidien/features/health/health_utils.dart';
import 'package:services_quotidien/features/health/ins_models.dart';
import 'package:services_quotidien/features/health/med_models.dart';
import 'package:services_quotidien/features/shopping/shopping_models.dart';

String _d(DateTime d) => d.toIso8601String().substring(0, 10);

Benefit _benefit({
  int? sessions = 2,
  int? amount,
  required DateTime end,
  List<Map<String, dynamic>> usages = const [],
}) =>
    Benefit({
      'id': 'b1', 'category': 'osteopathie',
      'yearly_sessions_limit': sessions, 'yearly_amount_limit_cents': amount,
      'period_start': '2026-01-01', 'period_end': _d(end),
    }, [for (final u in usages) Usage(u)]);

Map<String, dynamic> _usage(String status, {int? cents, String day = '2026-10-26'}) =>
    {'id': 'u$status$day', 'status': status, 'used_on': day, 'reimbursed_cents': cents};

void main() {
  group('Montants', () {
    test('parseEuros accepte virgule, point, symbole €', () {
      expect(parseEuros('12,50'), equals(1250));
      expect(parseEuros('12.5'), equals(1250));
      expect(parseEuros(' 30 € '), equals(3000));
      expect(parseEuros('0'), equals(0));
    });
    test('parseEuros refuse le vide, le texte, le négatif, l\'excessif', () {
      expect(parseEuros(''), isNull);
      expect(parseEuros('abc'), isNull);
      expect(parseEuros('-1'), isNull);
      expect(parseEuros('100001'), isNull);
    });
    test('euro formate en euros français', () {
      expect(euro(1250), equals('12,50 €'));
      expect(euro(0), equals('0,00 €'));
      expect(euro(5), equals('0,05 €'));
      expect(euro(129), equals('1,29 €'));
    });
    test('dates et heures', () {
      expect(dateFr(DateTime(2026, 10, 26)), equals('26/10/2026'));
      expect(timeFr(DateTime(2026, 1, 1, 8, 5)), equals('8h05'));
    });
  });

  group('Commandes', () {
    Map<String, dynamic> order(String status) => {
          'id': 'o1', 'merchant_id': 'm1', 'merchants': {'name': 'Boulangerie'},
          'status': status, 'created_at': '2026-11-01T10:00:00Z', 'total_cents': 250,
          'order_items': [
            {'product_id': 'p1', 'quantity': 2, 'unit_price_cents': 125, 'products': {'name': 'Baguette'}}
          ],
        };
    test('lecture d\'une commande', () {
      final o = OrderView.fromMap(order('placed'));
      expect(o.merchantName, equals('Boulangerie'));
      expect(o.items, hasLength(1));
      expect(o.items.first.name, equals('Baguette'));
      expect(o.totalCents, equals(250));
    });
    test('libellés de statut en français', () {
      expect(OrderView.fromMap(order('placed')).statusLabel, equals('Commande envoyée'));
      expect(OrderView.fromMap(order('out_for_delivery')).statusLabel, equals('En cours de livraison'));
      expect(OrderView.fromMap(order('delivered')).statusLabel, equals('Livrée'));
      expect(OrderView.fromMap(order('cancelled')).statusLabel, equals('Annulée'));
    });
    test('commande « en cours »', () {
      expect(OrderView.fromMap(order('placed')).inProgress, isTrue);
      expect(OrderView.fromMap(order('preparing')).inProgress, isTrue);
      expect(OrderView.fromMap(order('delivered')).inProgress, isFalse);
      expect(OrderView.fromMap(order('cancelled')).inProgress, isFalse);
    });
  });

  group('Budget', () {
    test('début de semaine = lundi, début de mois = le 1er', () {
      // 26 novembre 2026 est un jeudi
      expect(BudgetPeriod.weekly.start(DateTime(2026, 11, 26, 15, 30)), equals(DateTime(2026, 11, 23)));
      expect(BudgetPeriod.weekly.start(DateTime(2026, 11, 23, 9)), equals(DateTime(2026, 11, 23)));
      expect(BudgetPeriod.weekly.start(DateTime(2026, 11, 29)), equals(DateTime(2026, 11, 23)));
      expect(BudgetPeriod.monthly.start(DateTime(2026, 11, 26)), equals(DateTime(2026, 11, 1)));
    });

    final recent = SpendOrder(DateTime.now(), 'Boulangerie', 1000,
        const [SpendLine('pain', 600), SpendLine('viennoiserie', 400)]);
    final old = SpendOrder(DateTime.now().subtract(const Duration(days: 60)), 'Primeur', 5000,
        const [SpendLine('fruits', 5000)]);

    test('les achats anciens ne comptent pas dans la période', () {
      final d = BudgetData([recent, old], const {});
      expect(d.spent(BudgetPeriod.weekly), equals(1000));
      expect(d.spent(BudgetPeriod.monthly), equals(1000));
    });
    test('répartition par commerce et par catégorie', () {
      final d = BudgetData([recent, old], const {});
      expect(d.byMerchant(BudgetPeriod.monthly), equals({'Boulangerie': 1000}));
      expect(d.byCategory(BudgetPeriod.monthly), equals({'pain': 600, 'viennoiserie': 400}));
    });
    test('niveaux d\'alerte', () {
      BudgetData budgetOf(int amount) =>
          BudgetData([recent], {BudgetPeriod.monthly: BudgetSetting(amount, 0.8)});
      expect(budgetOf(5000).level(BudgetPeriod.monthly), equals(AlertLevel.ok));
      expect(budgetOf(1200).level(BudgetPeriod.monthly), equals(AlertLevel.near));
      expect(budgetOf(1000).level(BudgetPeriod.monthly), equals(AlertLevel.near)); // pile atteint
      expect(budgetOf(900).level(BudgetPeriod.monthly), equals(AlertLevel.exceeded));
    });
    test('sans budget : pas d\'alerte et pas de reste', () {
      final d = BudgetData([recent], const {});
      expect(d.level(BudgetPeriod.monthly), equals(AlertLevel.ok));
      expect(d.remaining(BudgetPeriod.monthly), isNull);
    });
    test('budget restant', () {
      final d = BudgetData([recent], {BudgetPeriod.monthly: const BudgetSetting(1200, 0.8)});
      expect(d.remaining(BudgetPeriod.monthly), equals(200));
    });
    test('lecture d\'une commande : catégorie inconnue = « Autre »', () {
      final o = SpendOrder.fromMap({
        'created_at': '2026-11-01T10:00:00Z', 'merchants': {'name': 'X'}, 'total_cents': 300,
        'order_items': [
          {'quantity': 2, 'unit_price_cents': 100, 'products': {'category': 'pain'}},
          {'quantity': 1, 'unit_price_cents': 100, 'products': null},
        ],
      });
      expect(o.lines.first.category, equals('pain'));
      expect(o.lines.first.cents, equals(200));
      expect(o.lines.last.category, equals('Autre'));
    });
  });

  group('Mutuelle', () {
    final far = DateTime.now().add(const Duration(days: 200));
    test('exemple du cahier des charges : ostéopathie 2 séances, 1 utilisée, 30 € confirmés', () {
      final b = _benefit(end: far, usages: [_usage('confirmed', cents: 3000)]);
      expect(b.sessionsUsed, equals(1));
      expect(b.sessionsLeft, equals(1));
      expect(b.confirmedCents, equals(3000));
      expect(b.lastUsed, equals(DateTime(2026, 10, 26)));
      expect(b.toConfirm, equals(0));
      expect(b.alerts(DateTime.now()), isEmpty);
    });
    test('un remboursement déclaré n\'est JAMAIS compté comme confirmé', () {
      final b = _benefit(end: far, usages: [_usage('declared', cents: 3000)]);
      expect(b.confirmedCents, equals(0));
      expect(b.toConfirm, equals(1));
      expect(b.alerts(DateTime.now()).any((a) => a.contains('à confirmer')), isTrue);
    });
    test('un refus ne consomme pas le forfait', () {
      final b = _benefit(end: far, usages: [_usage('rejected', cents: 3000)]);
      expect(b.sessionsUsed, equals(0));
      expect(b.sessionsLeft, equals(2));
    });
    test('séances restantes jamais négatives', () {
      final b = _benefit(end: far, usages: [
        _usage('confirmed', day: '2026-01-10'), _usage('confirmed', day: '2026-02-10'),
        _usage('confirmed', day: '2026-03-10'),
      ]);
      expect(b.sessionsLeft, equals(0));
    });
    test('sans limite de séances : pas de compteur', () {
      expect(_benefit(sessions: null, amount: 20000, end: far).sessionsLeft, isNull);
    });
    test('alerte : forfait atteint', () {
      final b = _benefit(end: far, usages: [
        _usage('confirmed', day: '2026-01-10'), _usage('confirmed', day: '2026-02-10')]);
      expect(b.alerts(DateTime.now()).any((a) => a.contains('Forfait atteint')), isTrue);
    });
    test('alerte : séances à utiliser avant la fin de période', () {
      final b = _benefit(end: DateTime.now().add(const Duration(days: 30)),
          usages: [_usage('confirmed', day: '2026-01-10')]);
      expect(b.alerts(DateTime.now()).any((a) => a.contains('Il vous reste 1 séance')), isTrue);
    });
    test('alerte : plafond en euros atteint', () {
      final b = _benefit(sessions: null, amount: 3000, end: far, usages: [_usage('confirmed', cents: 3000)]);
      expect(b.alerts(DateTime.now()).any((a) => a.contains('Plafond')), isTrue);
    });
    test('période terminée', () {
      final b = _benefit(end: DateTime.now().subtract(const Duration(days: 2)));
      expect(b.alerts(DateTime.now()), equals(['Cette période est terminée.']));
    });
  });

  group('Médicaments et calendrier', () {
    test('lecture des horaires de prise', () {
      final s = Schedule.fromMap({'id': 's1', 'time_of_day': '08:30:00', 'days_of_week': [1, 2, 3]});
      expect(s.hour, equals(8));
      expect(s.minute, equals(30));
      expect(s.days, equals([1, 2, 3]));
    });
    test('lecture d\'un médicament avec ses horaires', () {
      final m = Medication.fromMap({
        'id': 'm1', 'name': 'MedA', 'dosage': '1 comprimé', 'notes': null,
        'medication_schedules': [
          {'id': 's1', 'time_of_day': '08:00:00', 'days_of_week': [1, 2, 3, 4, 5, 6, 7]},
          {'id': 's2', 'time_of_day': '20:15:00', 'days_of_week': [1, 2, 3, 4, 5, 6, 7]},
        ],
      });
      expect(m.schedules, hasLength(2));
      expect(m.schedules.last.minute, equals(15));
    });
    test('types de rendez-vous', () {
      expect(EventKind.fromDb('home_service'), equals(EventKind.homeService));
      expect(EventKind.fromDb('inconnu'), equals(EventKind.personal));
    });
    test('rappels proposés : semaine, veille, 2 h, 1 h', () {
      expect(reminderChoices.keys.toList(), equals([10080, 1440, 120, 60]));
    });
  });

  group('Famille', () {
    test('lecture d\'un proche et de ses permissions', () {
      final m = FamilyMember({
        'id': 'l1', 'email': 'bob@x.fr', 'status': 'accepted', 'name': 'Bob',
        'permissions': {'view_calendar': true, 'edit_calendar': false},
      });
      expect(m.accepted, isTrue);
      expect(m.perms['view_calendar'], isTrue);
      expect(m.perms['edit_calendar'], isFalse);
    });
    test('toutes les permissions du cahier des charges sont proposées', () {
      expect(permissionLabels.keys.toList(), equals(
          ['view_calendar', 'edit_calendar', 'manage_shopping', 'place_orders', 'view_budget', 'manage_health']));
    });
    test('l\'activité d\'un proche est identifiable', () {
      final r = ActivityRow({'at': '2026-11-26T13:05:00Z', 'table_name': 'events',
          'action': 'INSERT', 'actor_name': 'Marie'});
      expect(r.text, contains('Marie a ajouté un rendez-vous'));
      final d = ActivityRow({'at': '2026-11-26T13:05:00Z', 'table_name': 'orders',
          'action': 'DELETE', 'actor_name': null});
      expect(d.text, contains('Un proche a supprimé une commande'));
    });
  });
}

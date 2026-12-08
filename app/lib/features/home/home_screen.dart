import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/accessibility.dart';
import 'help_sheet.dart';
import '../calendar/event_repository.dart';
import '../budget/budget_models.dart';
import '../budget/budget_repository.dart';
import '../../core/acting_for.dart';
import '../../core/role.dart';
import '../../core/notifications.dart';
import '../shopping/cart.dart';
import '../calendar/calendar_screen.dart' show formatDateTime;

class _Tile {
  final String label; final IconData icon; final Color color; final String route;
  const _Tile(this.label, this.icon, this.color, this.route);
}

const _tiles = [
  _Tile('Mes courses', Icons.shopping_basket, Color(0xFF2E7D32), 'courses'),
  _Tile('Mes livraisons', Icons.local_shipping, Color(0xFFEF6C00), 'livraisons'),
  _Tile('Ma santé', Icons.favorite, Color(0xFFC62828), 'sante'),
  _Tile('Mes remboursements', Icons.euro, Color(0xFF6A1B9A), 'remboursements'),
  _Tile('Ma mutuelle', Icons.shield, Color(0xFF00838F), 'mutuelle'),
  _Tile('Mon calendrier', Icons.calendar_month, Color(0xFF1565C0), 'calendrier'),
  _Tile('Mon budget', Icons.savings, Color(0xFF558B2F), 'budget'),
  _Tile('Services à domicile', Icons.home_repair_service, Color(0xFF4E342E), 'domicile'),
  _Tile('Ma famille', Icons.family_restroom, Color(0xFFAD1457), 'famille'),
];

const _implemented = {
  'calendrier': '/calendrier',
  'courses': '/courses',
  'livraisons': '/commandes',
  'budget': '/budget',
  'famille': '/famille',
  'domicile': '/domicile',
  'sante': '/sante',
  'mutuelle': '/mutuelle',
};

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final a11y = ref.watch(accessibilityProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Mon Quotidien'),
        actions: [
          IconButton(
            tooltip: 'Mon compte',
            icon: const Icon(Icons.account_circle, size: 32),
            onPressed: () => context.push('/compte'),
          ),
          if (isStaffRole(ref.watch(myRoleProvider).valueOrNull ?? 'owner'))
            IconButton(
              tooltip: 'Espace professionnel',
              icon: const Icon(Icons.admin_panel_settings, size: 32),
              onPressed: () => context.push('/admin'),
            ),
          IconButton(
            tooltip: 'Réglages d\'affichage',
            icon: const Icon(Icons.text_fields, size: 32),
            onPressed: () => showModalBottomSheet(
              context: context,
              builder: (_) => const _A11ySheet(),
            ),
          ),
          IconButton(
            tooltip: 'Me déconnecter',
            icon: const Icon(Icons.logout, size: 28),
            onPressed: () async {
              await unregisterDeviceToken();
              await Supabase.instance.client.auth.signOut();
            },
          ),
        ],
      ),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        const _ActingBanner(),
        const _UpcomingCard(),
        const _BudgetAlertCard(),
        const SizedBox(height: 12),
        LayoutBuilder(builder: (context, c) {
          final cols = c.maxWidth > 900 ? 4 : c.maxWidth > 600 ? 3 : 2;
          return GridView.count(
            crossAxisCount: cols, shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 12, crossAxisSpacing: 12,
            childAspectRatio: a11y.textScale > 1.4 ? 0.9 : 1.1,
            children: [for (final t in _tiles) _TileButton(t)],
          );
        }),
        const SizedBox(height: 100),
      ]),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      floatingActionButton: SizedBox(
        height: 72,
        child: FloatingActionButton.extended(
          backgroundColor: Colors.red.shade700,
          foregroundColor: Colors.white,
          icon: const Icon(Icons.support_agent, size: 36),
          label: const Text('BESOIN D\'AIDE ?',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
          onPressed: () => showHelpSheet(context),
        ),
      ),
    );
  }
}

class _TileButton extends StatelessWidget {
  final _Tile t;
  const _TileButton(this.t);
  @override
  Widget build(BuildContext context) => Semantics(
        button: true, label: t.label,
        child: Material(
          color: t.color, borderRadius: BorderRadius.circular(20),
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: () => context.push(_implemented[t.route] ??
                '/m/${t.route}?t=${Uri.encodeComponent(t.label)}'),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(t.icon, size: 56, color: Colors.white),
                const SizedBox(height: 8),
                Text(t.label, textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
              ]),
            ),
          ),
        ),
      );
}

class _A11ySheet extends ConsumerWidget {
  const _A11ySheet();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final a = ref.watch(accessibilityProvider);
    final n = ref.read(accessibilityProvider.notifier);
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Text('Taille du texte', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
        Slider(value: a.textScale, min: 0.8, max: 2.0, divisions: 12,
            label: '${(a.textScale * 100).round()} %', onChanged: n.setScale),
        SwitchListTile(
          title: const Text('Contraste élevé', style: TextStyle(fontSize: 20)),
          value: a.highContrast, onChanged: n.setContrast),
      ]),
    );
  }
}

class _UpcomingCard extends ConsumerWidget {
  const _UpcomingCard();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final events = ref.watch(upcomingEventsProvider);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: events.when(
          loading: () => const Text('Chargement…', style: TextStyle(fontSize: 18)),
          error: (_, __) => const Text('Rendez-vous indisponibles pour le moment.',
              style: TextStyle(fontSize: 18)),
          data: (list) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Prochains rendez-vous',
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              if (list.isEmpty)
                const Text('Aucun rendez-vous à venir.', style: TextStyle(fontSize: 18)),
              for (final e in list.take(3))
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Text('• ${e.title} : ${formatDateTime(e.startsAt)}',
                      style: const TextStyle(fontSize: 18)),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BudgetAlertCard extends ConsumerWidget {
  const _BudgetAlertCard();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(budgetDataProvider).valueOrNull;
    if (d == null) return const SizedBox.shrink();
    final alerts = <String>[];
    for (final p in BudgetPeriod.values) {
      final l = d.level(p);
      final name = p == BudgetPeriod.weekly ? 'hebdomadaire' : 'mensuel';
      if (l == AlertLevel.exceeded) alerts.add('Budget $name dépassé.');
      if (l == AlertLevel.near) alerts.add('Budget $name presque atteint.');
    }
    if (alerts.isEmpty) return const SizedBox.shrink();
    return Card(
      color: Colors.orange.shade100,
      child: ListTile(
        leading: const Icon(Icons.warning_amber, size: 36, color: Colors.deepOrange),
        title: Text(alerts.join('\n'),
            style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold, color: Colors.black87)),
        onTap: () => context.push('/budget'),
      ),
    );
  }
}

class _ActingBanner extends ConsumerWidget {
  const _ActingBanner();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final a = ref.watch(actingOwnerProvider);
    if (a == null) return const SizedBox.shrink();
    return Card(
      color: Colors.blue.shade100,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Vous gérez le compte de ${a.name}',
              style: const TextStyle(fontSize: 21, fontWeight: FontWeight.bold, color: Colors.black87)),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: () {
              ref.read(cartProvider.notifier).clear();
              ref.read(actingOwnerProvider.notifier).state = null;
            },
            child: const Text('Revenir à mon compte', style: TextStyle(fontSize: 19)),
          ),
        ]),
      ),
    );
  }
}

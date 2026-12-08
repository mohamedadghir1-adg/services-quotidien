import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../features/auth/login_screen.dart';
import '../features/auth/signup_screen.dart';
import '../features/auth/forgot_password_screen.dart';
import '../features/home/home_screen.dart';
import '../features/home/placeholder_screen.dart';
import '../features/calendar/calendar_screen.dart';
import '../features/shopping/merchants_screen.dart';
import '../features/shopping/orders_screen.dart';
import '../features/budget/budget_screen.dart';
import '../features/family/family_screen.dart';
import '../features/account/account_screen.dart';
import '../features/complaints/my_complaints_screen.dart';
import '../features/backoffice/admin_complaints_screen.dart';
import '../features/services/services_screen.dart';
import '../features/services/my_bookings_screen.dart';
import '../features/backoffice/admin_services_screen.dart';
import '../features/backoffice/backoffice_home.dart';
import '../features/backoffice/support_queue_screen.dart';
import '../features/backoffice/admin_orders_screen.dart';
import '../features/backoffice/admin_catalog_screen.dart';
import '../features/backoffice/admin_users_screen.dart';
import '../features/backoffice/my_help_screen.dart';
import '../features/health/health_consent.dart';
import '../features/health/health_hub_screen.dart';
import '../features/health/medications_screen.dart';
import '../features/health/mutuelle_screen.dart';

class _AuthRefresh extends ChangeNotifier {
  late final StreamSubscription _sub;
  _AuthRefresh() {
    _sub = Supabase.instance.client.auth.onAuthStateChange
        .listen((_) => notifyListeners());
  }
  @override
  void dispose() { _sub.cancel(); super.dispose(); }
}

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = _AuthRefresh();
  ref.onDispose(refresh.dispose);
  const publicRoutes = {'/login', '/signup', '/forgot'};
  return GoRouter(
    initialLocation: '/',
    refreshListenable: refresh,
    redirect: (context, state) {
      final loggedIn = Supabase.instance.client.auth.currentSession != null;
      final isPublic = publicRoutes.contains(state.matchedLocation);
      if (!loggedIn && !isPublic) return '/login';
      if (loggedIn && isPublic) return '/';
      return null;
    },
    routes: [
      GoRoute(path: '/', builder: (_, __) => const HomeScreen()),
      GoRoute(path: '/login', builder: (_, __) => const LoginScreen()),
      GoRoute(path: '/signup', builder: (_, __) => const SignupScreen()),
      GoRoute(path: '/forgot', builder: (_, __) => const ForgotPasswordScreen()),
      GoRoute(path: '/calendrier', builder: (_, __) => const CalendarScreen()),
      GoRoute(path: '/courses', builder: (_, __) => const MerchantsScreen()),
      GoRoute(path: '/commandes', builder: (_, __) => const OrdersScreen()),
      GoRoute(path: '/budget', builder: (_, __) => const BudgetScreen()),
      GoRoute(path: '/famille', builder: (_, __) => const FamilyScreen()),
      GoRoute(path: '/sante', builder: (_, __) => const ConsentGate(child: HealthHubScreen())),
      GoRoute(path: '/medicaments', builder: (_, __) => const ConsentGate(child: MedicationsScreen())),
      GoRoute(path: '/mutuelle', builder: (_, __) => const ConsentGate(child: MutuelleScreen())),
      GoRoute(path: '/aide', builder: (_, __) => const MyHelpScreen()),
      GoRoute(path: '/admin', builder: (_, __) => const BackofficeHome()),
      GoRoute(path: '/admin/aide', builder: (_, __) => const SupportQueueScreen()),
      GoRoute(path: '/admin/commandes', builder: (_, __) => const AdminOrdersScreen()),
      GoRoute(path: '/admin/catalogue', builder: (_, __) => const AdminCatalogScreen()),
      GoRoute(path: '/admin/utilisateurs', builder: (_, __) => const AdminUsersScreen()),
      GoRoute(path: '/domicile', builder: (_, __) => const ServicesScreen()),
      GoRoute(path: '/domicile/reservations', builder: (_, __) => const MyBookingsScreen()),
      GoRoute(path: '/admin/services', builder: (_, __) => const AdminServicesScreen()),
      GoRoute(path: '/reclamations', builder: (_, __) => const MyComplaintsScreen()),
      GoRoute(path: '/admin/reclamations', builder: (_, __) => const AdminComplaintsScreen()),
      GoRoute(path: '/compte', builder: (_, __) => const AccountScreen()),
      // Modules à venir : pages provisoires clairement indiquées
      GoRoute(
        path: '/m/:name',
        builder: (_, s) => PlaceholderScreen(title: s.uri.queryParameters['t'] ?? ''),
      ),
    ],
  );
});

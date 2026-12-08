import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'core/accessibility.dart';
import 'core/app_router.dart';
import 'core/notifications.dart';
import 'core/theme.dart';

// Lancer avec :
// flutter run --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...
const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
const supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(url: supabaseUrl, anonKey: supabaseAnonKey);
  await initNotifications();
  runApp(const ProviderScope(child: App()));
}

class App extends ConsumerStatefulWidget {
  const App({super.key});
  @override
  ConsumerState<App> createState() => _AppState();
}

class _AppState extends ConsumerState<App> {
  @override
  void initState() {
    super.initState();
    pendingRoute.addListener(_onRoute);
    WidgetsBinding.instance.addPostFrameCallback((_) => _onRoute());
  }

  void _onRoute() {
    final r = pendingRoute.value;
    if (r == null) return;
    pendingRoute.value = null;
    ref.read(routerProvider).push(r);
  }

  @override
  void dispose() {
    pendingRoute.removeListener(_onRoute);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final a11y = ref.watch(accessibilityProvider);
    return MaterialApp.router(
      title: 'Mon Quotidien',
      scaffoldMessengerKey: scaffoldMessengerKey,
      theme: buildTheme(highContrast: a11y.highContrast),
      routerConfig: ref.watch(routerProvider),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(a11y.textScale)),
        child: child!,
      ),
    );
  }
}

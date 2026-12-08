import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final scaffoldMessengerKey = GlobalKey<ScaffoldMessengerState>();

/// Écran demandé par un toucher sur une notification (consommé par l'App).
final pendingRoute = ValueNotifier<String?>(null);

// Seuls ces écrans peuvent être ouverts depuis une notification.
const _allowedRoutes = {
  '/calendrier', '/commandes', '/aide', '/admin/aide', '/medicaments', '/budget', '/domicile/reservations', '/reclamations', '/admin/reclamations',
};

bool _ready = false;
bool _permissionAsked = false;
String? _token;

@pragma('vm:entry-point')
Future<void> firebaseBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp();
}

void _open(RemoteMessage m) {
  final route = m.data['route'];
  if (route is String && _allowedRoutes.contains(route)) pendingRoute.value = route;
}

/// Initialise Firebase s'il est configuré ; sinon les notifications restent simplement désactivées.
Future<void> initNotifications() async {
  if (kIsWeb) return;
  try {
    await Firebase.initializeApp();
  } catch (e) {
    debugPrint('Notifications désactivées (Firebase non configuré) : $e');
    return;
  }
  _ready = true;
  FirebaseMessaging.onBackgroundMessage(firebaseBackgroundHandler);
  final fm = FirebaseMessaging.instance;

  FirebaseMessaging.onMessage.listen((m) {
    final n = m.notification;
    if (n == null) return;
    final route = m.data['route'];
    scaffoldMessengerKey.currentState?.showSnackBar(SnackBar(
      duration: const Duration(seconds: 10),
      content: Text('${n.title ?? ''}\n${n.body ?? ''}', style: const TextStyle(fontSize: 18)),
      action: (route is String && _allowedRoutes.contains(route))
          ? SnackBarAction(label: 'Ouvrir', onPressed: () => pendingRoute.value = route)
          : null,
    ));
  });
  FirebaseMessaging.onMessageOpenedApp.listen(_open);
  final initial = await fm.getInitialMessage();
  if (initial != null) _open(initial);

  fm.onTokenRefresh.listen((t) { _token = t; registerDeviceToken(); });
  Supabase.instance.client.auth.onAuthStateChange.listen((s) {
    if (s.session != null) registerDeviceToken();
  });
  await registerDeviceToken();
}

/// Associe cet appareil à la personne connectée.
Future<void> registerDeviceToken() async {
  if (!_ready || Supabase.instance.client.auth.currentSession == null) return;
  try {
    final fm = FirebaseMessaging.instance;
    if (!_permissionAsked) {
      _permissionAsked = true;
      await fm.requestPermission(alert: true, badge: true, sound: true);
    }
    final t = _token ?? await fm.getToken();
    if (t == null) return;
    _token = t;
    await Supabase.instance.client.rpc('register_device_token', params: {'p_token': t});
  } catch (e) {
    debugPrint('Enregistrement de l\'appareil impossible : $e');
  }
}

/// À appeler avant la déconnexion : cet appareil ne doit plus recevoir les notifications de la personne.
Future<void> unregisterDeviceToken() async {
  final t = _token;
  if (!_ready || t == null) return;
  try {
    await Supabase.instance.client.rpc('unregister_device_token', params: {'p_token': t});
  } catch (_) {}
}

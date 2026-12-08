# Notifications push : mise en route

## 1. Firebase
1. Créer un projet Firebase, y ajouter l'app Android (et iOS).
2. **Android** : placer `google-services.json` dans `android/app/` et appliquer le plugin
   `com.google.gms.google-services` (voir la doc Firebase pour Flutter). Ajouter dans
   `android/app/src/main/AndroidManifest.xml` :
   `<uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>` (Android 13+).
3. **iOS** : placer `GoogleService-Info.plist` dans `ios/Runner/`, activer « Push Notifications »
   et « Background Modes > Remote notifications » dans Xcode, et téléverser une clé APNs dans Firebase.
4. Sans ces fichiers, l'application fonctionne normalement : les notifications sont simplement désactivées.

## 2. Envoi côté serveur
1. Firebase > Paramètres du projet > Comptes de service > générer une clé privée (JSON).
2. Définir les secrets de la fonction :
   ```
   supabase secrets set FCM_SERVICE_ACCOUNT="$(cat service-account.json)" CRON_SECRET="<une longue valeur aléatoire>"
   supabase functions deploy send-notifications --no-verify-jwt
   ```
3. Exécuter `migrations/007_notifications.sql`.
4. Planifier l'appel chaque minute (extensions `pg_cron` et `pg_net` activées) :
   ```sql
   select cron.schedule('send-notifications', '* * * * *', $$
     select net.http_post(
       url := 'https://<PROJET>.supabase.co/functions/v1/send-notifications',
       headers := jsonb_build_object('x-cron-secret', '<la même valeur que CRON_SECRET>')
     );
   $$);
   ```
   (Ne commitez jamais ce secret : stockez-le plutôt dans Supabase Vault.)

## 3. Ce qui est notifié
| Événement | Destinataire | Texte (générique) |
|---|---|---|
| Rappel de rendez-vous (1 sem., veille, 2 h, 1 h) | La personne | « Vous avez un rendez-vous demain. » |
| Heure d'un médicament (si pas encore pris) | La personne | « Il est l'heure de prendre votre traitement. » |
| Nouvelle demande d'aide | Conseillers et administrateurs | « Une personne demande de l'aide. » |
| Demande prise en charge | La personne | « Un conseiller vous aide. » |
| Statut de commande | La personne | « Votre commande est en cours de livraison. » |

Les textes ne contiennent volontairement ni nom de médicament, ni nom de médecin, ni montant.
Le fuseau horaire des rappels de médicaments est `profiles.timezone` (Europe/Paris par défaut).

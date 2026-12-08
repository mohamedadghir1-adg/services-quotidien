# Rapport de vérification

- Date : 2026-12-08T07:37:20Z
- Exécution : https://github.com/mohamedadghir1-adg/services-quotidien/actions/runs/48011854597
- 1 Décompresser : success
- 2 Flutter : success
- 3 Base de données : success

## Journal flutter (200 dernières lignes)
```
Recreating project ....
  .idea/libraries/Dart_SDK.xml (created)
  .idea/libraries/KotlinJavaRuntime.xml (created)
  .idea/runConfigurations/main_dart.xml (created)
  .idea/modules.xml (created)
  .idea/workspace.xml (created)
  android/gradle/wrapper/gradle-wrapper.properties (created)
  android/gradle.properties (created)
  android/settings.gradle.kts (created)
  android/.gitignore (created)
  android/app/src/profile/AndroidManifest.xml (created)
  android/app/src/main/res/drawable-v21/launch_background.xml (created)
  android/app/src/main/res/mipmap-xhdpi/ic_launcher.png (created)
  android/app/src/main/res/values-night/styles.xml (created)
  android/app/src/main/res/drawable/launch_background.xml (created)
  android/app/src/main/res/mipmap-hdpi/ic_launcher.png (created)
  android/app/src/main/res/mipmap-xxhdpi/ic_launcher.png (created)
  android/app/src/main/res/mipmap-mdpi/ic_launcher.png (created)
  android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png (created)
  android/app/src/main/res/values/styles.xml (created)
  android/app/src/main/AndroidManifest.xml (created)
  android/app/src/debug/AndroidManifest.xml (created)
  .gitignore (created)
  web/manifest.json (created)
  web/favicon.png (created)
  web/index.html (created)
  web/icons/Icon-maskable-192.png (created)
  web/icons/Icon-512.png (created)
  web/icons/Icon-192.png (created)
  web/icons/Icon-maskable-512.png (created)
  services_quotidien.iml (created)
  android/build.gradle.kts (created)
  android/services_quotidien_android.iml (created)
  android/app/build.gradle.kts (created)
  android/app/src/main/kotlin/com/example/services_quotidien/MainActivity.kt (created)
  test/widget_test.dart (created)
Got dependencies.
Upgrading analysis_options.yaml to exclude build and platform directories.
Wrote 38 files.

All done!
You can find general documentation for Flutter at: https://docs.flutter.dev/
Detailed API documentation is available at: https://api.flutter.dev/
If you prefer video documentation, consider: https://www.youtube.com/c/flutterdev

In order to run your application, type:

  $ flutter run

Your application code is in ./lib/main.dart.

Resolving dependencies...
Downloading packages...
  _flutterfire_internals 1.3.59 (1.4.0 available)
  firebase_core 3.15.2 (5.2.0 available)
  firebase_core_platform_interface 6.0.3 (8.2.0 available)
  firebase_core_web 2.24.1 (4.2.0 available)
  firebase_messaging 15.2.10 (17.1.0 available)
  firebase_messaging_platform_interface 4.6.10 (4.12.0 available)
  firebase_messaging_web 3.10.10 (4.4.0 available)
  flutter_lints 4.0.0 (6.0.0 available)
  flutter_riverpod 2.6.1 (3.5.0 available)
  go_router 14.8.1 (18.2.0 available)
  lints 4.0.0 (6.1.0 available)
  material_color_utilities 0.13.0 (0.13.1 available)
  riverpod 2.6.1 (3.5.0 available)
  test_api 0.7.14 (0.7.16 available)
  vector_math 2.4.3 (2.4.4 available)
Got dependencies!
15 packages have newer versions incompatible with dependency constraints.
Try `flutter pub outdated` for more information.
== flutter analyze
Analyzing app...                                                
No issues found! (ran in 5.5s)
== flutter test

::group::✅ Passing tests
✅ Montants parseEuros accepte virgule, point, symbole €
✅ Montants parseEuros refuse le vide, le texte, le négatif, l'excessif
✅ Montants euro formate en euros français
✅ Montants dates et heures
✅ Commandes lecture d'une commande
✅ Commandes libellés de statut en français
✅ Commandes commande « en cours »
✅ Budget début de semaine = lundi, début de mois = le 1er
✅ Budget les achats anciens ne comptent pas dans la période
✅ Budget répartition par commerce et par catégorie
✅ Budget niveaux d'alerte
✅ Budget sans budget : pas d'alerte et pas de reste
✅ Budget budget restant
✅ Budget lecture d'une commande : catégorie inconnue = « Autre »
✅ Mutuelle exemple du cahier des charges : ostéopathie 2 séances, 1 utilisée, 30 € confirmés
✅ Mutuelle un remboursement déclaré n'est JAMAIS compté comme confirmé
✅ Mutuelle un refus ne consomme pas le forfait
✅ Mutuelle séances restantes jamais négatives
✅ Mutuelle sans limite de séances : pas de compteur
✅ Mutuelle alerte : forfait atteint
✅ Mutuelle alerte : séances à utiliser avant la fin de période
✅ Mutuelle alerte : plafond en euros atteint
✅ Mutuelle période terminée
✅ Médicaments et calendrier lecture des horaires de prise
✅ Médicaments et calendrier lecture d'un médicament avec ses horaires
✅ Médicaments et calendrier types de rendez-vous
✅ Médicaments et calendrier rappels proposés : semaine, veille, 2 h, 1 h
✅ Famille lecture d'un proche et de ses permissions
✅ Famille toutes les permissions du cahier des charges sont proposées
✅ Famille l'activité d'un proche est identifiable
::endgroup::

🎉 30 tests passed.
== flutter build web
Compiling lib/main.dart for the Web...                          
Wasm dry run succeeded. Consider building and testing your application with the `--wasm` flag. See docs for more info: https://docs.flutter.dev/platform-integration/web/wasm
Use --no-wasm-dry-run to disable these warnings.
Font asset "MaterialIcons-Regular.otf" was tree-shaken, reducing it from 1645184 to 9864 bytes (99.4% reduction). Tree-shaking can be disabled by providing the --no-tree-shake-icons flag when building your app.
Compiling lib/main.dart for the Web...                             31.6s
✓ Built build/web
```

## Journal database (200 dernières lignes)
```
PASS famille : sans permission, pas d'accès au calendrier
PASS famille : le proche NE PEUT PAS modifier ses permissions
PASS famille : permissions normalisées (6 clés)
PASS famille : permission inconnue refusée
PASS famille : valeur non booléenne refusée
PASS famille : view_calendar => lecture
PASS famille : sans edit_calendar, écriture refusée
PASS famille : edit_calendar => écriture
PASS famille : created_by usurpé refusé
PASS audit : l'action du proche est identifiable
PASS famille : médicaments illisibles sans consentement/permission lecture (manage_health => lecture)
PASS santé : consentement initial faux
PASS santé : consentement enregistré
PASS santé : le proche autorisé voit le consentement du titulaire
PASS santé : un tiers n'obtient pas le statut de consentement
PASS commande : passée via la fonction
PASS commande : prix recalculé côté serveur (pas celui du client)
PASS commande : insertion directe interdite
PASS commande : quantité invalide refusée
PASS commande : produit d'un autre commerçant refusé
PASS commande : paiement plateforme refusé (non simulé)
PASS commande : créneau passé refusé
PASS commande : adresse obligatoire
PASS commande : un tiers ne peut pas commander pour autrui
PASS commande : un tiers ne voit pas les commandes
PASS commande : un proche autorisé (place_orders) peut commander
PASS commande : placed_by = proche, owner = titulaire
PASS commande : un utilisateur ne peut pas changer le statut
PASS commande : un admin change le statut
PASS commande : un conseiller NE change PAS le statut
PASS notification : changement de statut notifie la personne
PASS aide : création d'une demande
PASS aide : statut falsifié à la création refusé
PASS aide : le titulaire ne peut pas changer statut/affectation
PASS aide : un non-conseiller ne voit pas la file
PASS aide : un non-conseiller ne peut pas prendre une demande
PASS aide : le conseiller voit la demande
PASS aide : téléphone masqué avant prise en charge
PASS aide : téléphone visible après prise en charge
PASS aide : une demande déjà prise ne peut pas être reprise
PASS aide : sans accord, le conseiller ne voit pas le calendrier
PASS aide : portée invalide refusée (health)
PASS aide : durée invalide refusée
PASS aide : accès accordé par le titulaire
PASS aide : un tiers ne peut pas s'accorder un accès
PASS aide : accès calendrier (périmètre accordé)
PASS aide : PAS d'accès aux médicaments
PASS aide : PAS d'accès aux commandes (périmètre non accordé)
PASS aide : PAS d'accès au profil
PASS aide : le conseiller peut ajouter un rendez-vous
PASS audit : intervention du conseiller identifiable
PASS aide : fin d'intervention => accès retiré
PASS aide : historique conservé
PASS notification : les conseillers sont alertés d'une nouvelle demande
PASS notification : la personne est prévenue de la prise en charge
PASS admin : un utilisateur ne voit pas les statistiques
PASS admin : un utilisateur ne liste pas les utilisateurs
PASS admin : un conseiller n'a pas accès aux statistiques
PASS admin : statistiques accessibles
PASS admin : liste minimale (id, nom, rôle uniquement)
PASS admin : peut nommer un conseiller
PASS admin : ne peut PAS créer un admin
PASS admin : ne peut PAS modifier un super admin
PASS admin : ne peut pas changer son propre rôle
PASS admin : un super admin peut créer un admin
PASS audit : changement de rôle journalisé
PASS service : réservation créée
PASS service : rendez-vous ajouté au calendrier
PASS service : réservation à moins d'1 h refusée
PASS service : doublon refusé
PASS service : écriture directe interdite
PASS service : un tiers ne peut pas réserver pour autrui
PASS service : un tiers ne voit pas les réservations
PASS service : un tiers ne peut pas annuler
PASS service : l'admin voit adresse et téléphone
PASS notification : confirmation de réservation notifiée
PASS service : annulation supprime le rendez-vous
PASS service : annulation impossible deux fois
PASS mutuelle : created_by imposé par le serveur
PASS mutuelle : par défaut, remboursement 'declared' (jamais acquis)
PASS mutuelle : séances restantes calculées
PASS mutuelle : un tiers ne voit rien
PASS médicaments : recorded_by imposé par le serveur
PASS médicaments : prise unique par horaire
PASS notification : un utilisateur ne peut pas lancer la génération
PASS notification : un utilisateur ne peut pas lire la file d'envoi
PASS notification : jeton trop court refusé
PASS notification : un appareil = une personne
PASS notification : rappel de rendez-vous généré
PASS notification : texte générique (pas de titre du rendez-vous)
PASS notification : pas de doublon à la 2e exécution
PASS notification : rappel de médicament généré (non pris)
PASS notification : pas de rappel si déjà pris
PASS notification : texte médicament sans nom
PASS notification : l'envoi récupère les jetons de la bonne personne
PASS notification : marquée envoyée
PASS famille : le proche peut quitter le lien
PASS famille : accès coupé après retrait
PASS famille : ré-invitation possible après retrait
PASS commande : un tiers ne peut pas annuler
PASS commande : annulation par le titulaire
PASS commande : on n'annule pas une commande déjà confirmée
PASS notification : pas de notification pour sa propre annulation
PASS rendez-vous : réattribution impossible
PASS rendez-vous : auteur non falsifiable
PASS profil : fuseau horaire invalide refusé
PASS profil : fuseau horaire valide accepté
PASS aide : historique non modifiable
PASS aide : historique non supprimable
PASS aide : le conseiller commande pour la personne (périmètre 'shopping')
PASS aide : et voit ses commandes
PASS aide : mais pas son calendrier (périmètre non accordé)
PASS anonyme : ne voit aucun rendez-vous
PASS anonyme : ne peut pas appeler les fonctions métier
PASS anonyme : ne voit pas les profils
PASS catalogue : produits d'un commerce désactivé masqués
PASS réclamation : dépôt par l'utilisateur
PASS réclamation : sujet trop court refusé
PASS réclamation : texte trop long refusé
PASS réclamation : insertion directe interdite
PASS réclamation : l'utilisateur ne peut pas se répondre / clôturer
PASS réclamation : commande d'autrui refusée
PASS réclamation : un tiers ne voit pas les réclamations
PASS réclamation : un non-admin ne liste pas les réclamations
PASS réclamation : limite de 5 réclamations en cours
PASS notification : les administrateurs sont alertés
PASS réclamation : un conseiller n'y a pas accès
PASS réclamation : l'admin voit les réclamations avec nom et commerce
PASS réclamation : réponse obligatoire pour clôturer
PASS réclamation : statut invalide refusé
PASS réclamation : traitée par l'admin
PASS réclamation : déjà traitée, plus modifiable
PASS réclamation : la personne voit la réponse
PASS notification : la personne est prévenue de la réponse
PASS audit : réponse de l'admin journalisée
PASS export : contient les données de la personne
PASS export : médicaments et horaires inclus
PASS export : mutuelle, garanties et séances incluses
PASS export : ne contient JAMAIS les données d'autrui
PASS suppression : un conseiller ne peut pas supprimer son compte
PASS suppression : confirmation obligatoire
PASS suppression : refusée avec une commande en cours
PASS suppression d'un proche : compte supprimé
PASS suppression d'un proche : les rendez-vous qu'il a créés chez autrui restent (auteur effacé)
PASS suppression d'un proche : la commande qu'il a passée reste (auteur effacé)
PASS suppression d'un proche : liens familiaux supprimés
PASS suppression d'un proche : jeton d'appareil supprimé
PASS suppression d'un proche : journal anonymisé
PASS suppression du titulaire : compte et profil supprimés
PASS suppression du titulaire : plus aucune donnée personnelle
PASS suppression du titulaire : journal anonymisé
PASS suppression du titulaire : les données des autres sont intactes

==== 167/167 tests réussis ====
== deno check
[0m[32mDownload[0m https://esm.sh/@supabase/supabase-js@2
[0m[32mDownload[0m https://esm.sh/@supabase/supabase-js@2.120.0
[0m[32mDownload[0m https://esm.sh/@supabase/supabase-js@2.120.0/dist/index.d.mts
[0m[32mDownload[0m https://esm.sh/@supabase/functions-js@2.120.0/dist/module/index.d.ts
[0m[32mDownload[0m https://esm.sh/@supabase/postgrest-js@2.120.0/dist/index.d.mts
[0m[32mDownload[0m https://esm.sh/@supabase/realtime-js@2.120.0/dist/module/index.d.ts
[0m[32mDownload[0m https://esm.sh/@supabase/storage-js@2.120.0/dist/index.d.mts
[0m[32mDownload[0m https://esm.sh/@supabase/auth-js@2.120.0/dist/module/index.d.ts
[0m[32mDownload[0m https://esm.sh/@supabase/functions-js@2.120.0/dist/module/FunctionsClient.d.ts
[0m[32mDownload[0m https://esm.sh/@supabase/functions-js@2.120.0/dist/module/types.d.ts
[0m[32mDownload[0m https://esm.sh/@supabase/realtime-js@2.120.0/dist/module/RealtimeClient.d.ts
[0m[32mDownload[0m https://esm.sh/@supabase/realtime-js@2.120.0/dist/module/RealtimeChannel.d.ts
[0m[32mDownload[0m https://esm.sh/@supabase/realtime-js@2.120.0/dist/module/RealtimePresence.d.ts
[0m[32mDownload[0m https://esm.sh/@supabase/realtime-js@2.120.0/dist/module/lib/websocket-factory.d.ts
[0m[32mDownload[0m https://esm.sh/iceberg-js@0.8.1/dist/index.d.ts
[0m[32mDownload[0m https://esm.sh/@supabase/auth-js@2.120.0/dist/module/GoTrueAdminApi.d.ts
[0m[32mDownload[0m https://esm.sh/@supabase/auth-js@2.120.0/dist/module/GoTrueClient.d.ts
[0m[32mDownload[0m https://esm.sh/@supabase/auth-js@2.120.0/dist/module/AuthAdminApi.d.ts
[0m[32mDownload[0m https://esm.sh/@supabase/auth-js@2.120.0/dist/module/AuthClient.d.ts
[0m[32mDownload[0m https://esm.sh/@supabase/auth-js@2.120.0/dist/module/lib/types.d.ts
[0m[32mDownload[0m https://esm.sh/@supabase/auth-js@2.120.0/dist/module/lib/errors.d.ts
[0m[32mDownload[0m https://esm.sh/@supabase/auth-js@2.120.0/dist/module/lib/locks.d.ts
[0m[32mDownload[0m https://esm.sh/@supabase/realtime-js@2.120.0/dist/module/lib/serializer.d.ts
[0m[32mDownload[0m https://esm.sh/@supabase/realtime-js@2.120.0/dist/module/phoenix/types.d.ts
[0m[32mDownload[0m https://esm.sh/@supabase/realtime-js@2.120.0/dist/module/lib/constants.d.ts
[0m[32mDownload[0m https://esm.sh/@supabase/realtime-js@2.120.0/dist/module/RealtimePostgresFilterBuilder.d.ts
[0m[32mDownload[0m https://esm.sh/@supabase/phoenix@0.4.5/priv/static/types/index.d.ts
[0m[32mDownload[0m https://esm.sh/@supabase/auth-js@2.120.0/dist/module/lib/fetch.d.ts
[0m[32mDownload[0m https://esm.sh/@supabase/auth-js@2.120.0/dist/module/lib/helpers.d.ts
[0m[32mDownload[0m https://esm.sh/@supabase/auth-js@2.120.0/dist/module/lib/web3/ethereum.d.ts
[0m[32mDownload[0m https://esm.sh/@supabase/auth-js@2.120.0/dist/module/lib/web3/solana.d.ts
[0m[32mDownload[0m https://esm.sh/@supabase/auth-js@2.120.0/dist/module/lib/webauthn.d.ts
[0m[32mDownload[0m https://esm.sh/@supabase/auth-js@2.120.0/dist/module/lib/webauthn.dom.d.ts
[0m[32mDownload[0m https://esm.sh/@supabase/auth-js@2.120.0/dist/module/lib/error-codes.d.ts
[0m[32mDownload[0m https://esm.sh/@supabase/phoenix@0.4.5/priv/static/types/types.d.ts
[0m[32mDownload[0m https://esm.sh/@supabase/phoenix@0.4.5/priv/static/types/channel.d.ts
[0m[32mDownload[0m https://esm.sh/@supabase/phoenix@0.4.5/priv/static/types/longpoll.d.ts
[0m[32mDownload[0m https://esm.sh/@supabase/phoenix@0.4.5/priv/static/types/presence.d.ts
[0m[32mDownload[0m https://esm.sh/@supabase/phoenix@0.4.5/priv/static/types/push.d.ts
[0m[32mDownload[0m https://esm.sh/@supabase/phoenix@0.4.5/priv/static/types/serializer.d.ts
[0m[32mDownload[0m https://esm.sh/@supabase/phoenix@0.4.5/priv/static/types/socket.d.ts
[0m[32mDownload[0m https://esm.sh/@supabase/phoenix@0.4.5/priv/static/types/timer.d.ts
[0m[32mDownload[0m https://esm.sh/@supabase/auth-js@2.120.0/dist/module/lib/webauthn.errors.d.ts
[0m[32mDownload[0m https://esm.sh/@supabase/phoenix@0.4.5/priv/static/types/constants.d.ts
[0m[32mCheck[0m supabase/functions/send-notifications/index.ts
```

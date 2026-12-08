# Mon Quotidien : application Flutter

## Installation
1. Créer un projet Supabase (en production : hébergement HDS, voir `../ARCHITECTURE.md`).
2. Dans l'éditeur SQL, exécuter dans l'ordre : `../supabase/schema.sql`, puis `../supabase/migrations/002` à `012`.
3. Authentication > URL : configurer les redirections de réinitialisation de mot de passe.
4. Installer Flutter (≥ 3.19), puis dans ce dossier :
   ```
   flutter create . --platforms=android,ios,web
   flutter pub get
   flutter analyze
   flutter run --dart-define=SUPABASE_URL=https://xxx.supabase.co --dart-define=SUPABASE_ANON_KEY=xxx
   ```
   (`flutter create .` génère les dossiers Android/iOS/Web sans écraser `lib/` ni `pubspec.yaml`.)
5. Notifications : voir `../docs/NOTIFICATIONS.md` (facultatif, l'application fonctionne sans).

## Premier administrateur
Après avoir créé votre compte dans l'application :
```sql
update profiles set role = 'super_admin' where id = '<votre-uuid>';
```
Le super administrateur crée ensuite conseillers et administrateurs depuis « Utilisateurs et rôles ».

## Contenu
Accessibilité (texte réglable, contraste), inscription/connexion, calendrier et rappels, courses et commandes,
budget, famille et permissions, santé (médicaments, mutuelle, consentement), services à domicile,
assistance humaine (conseillers, accès temporaire), réclamations, notifications push, back-office,
mon compte (profil, export et suppression des données).

## Pas encore fait
Remboursements Assurance Maladie (import PDF), paiements Stripe, ordonnances en photo/PDF,
photos des produits, réglages des notifications. Les commerçants et prestataires fournis sont des démonstrations.

## Vérifications
- Base de données : `../supabase/tests/` (167 tests de sécurité automatiques, tous réussis).
- Code Flutter : syntaxe vérifiée (62 fichiers), mais jamais compilé ici : lancez `flutter analyze`.

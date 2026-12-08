# Plateforme de services du quotidien : Architecture technique (Partie 1)

## 1. Hypothèses et contraintes

- Public : personnes âgées, isolées, en situation de handicap → accessibilité prioritaire (WCAG 2.1 AA, texte ajustable, grandes zones tactiles ≥ 56 px).
- Données de santé → RGPD + hébergement HDS **obligatoire en production**. Supabase Cloud standard n'est pas HDS : prévoir un Supabase auto-hébergé chez un hébergeur HDS (OVHcloud, Scaleway, Clever Cloud HDS…) ou équivalent.
- Aucune API publique Ameli ni mutuelle : import de décomptes PDF + saisie manuelle. Écrans « démo » clairement étiquetés.
- Aucune connexion aux enseignes : catalogue administrable manuellement, via des adaptateurs de « connecteurs » ajoutables plus tard.
- Aucun remboursement, paiement ou commande simulé comme réel.

## 2. Vue d'ensemble

```
┌──────────────────────────── Clients ────────────────────────────┐
│  Flutter (Android / iOS / Web)        Back-office (Flutter Web)  │
│  Rôles : titulaire, proche            Rôles : conseiller, admin  │
└───────────────┬──────────────────────────────┬───────────────────┘
                │ HTTPS / JWT                  │
        ┌───────▼──────────────────────────────▼───────┐
        │                   Supabase                    │
        │  Auth · PostgREST · Realtime · Storage        │
        │  Edge Functions (logique sensible)            │
        │  PostgreSQL + RLS (autorisations par ligne)   │
        └───┬──────────────┬───────────────┬───────────┘
            │              │               │
     Firebase FCM       Stripe        Connecteurs externes
     (notifications)   (paiements)    (modulaires, désactivés
                                       par défaut)
```

## 3. Organisation du code Flutter (modulaire)

```
lib/
  core/            thème, accessibilité, routeur, client Supabase, erreurs
  shared/          widgets (GrosBouton, CarteRubrique), utilitaires
  features/
    auth/          inscription, connexion, mot de passe oublié
    home/          tableau de bord, bouton « BESOIN D'AIDE ? »
    shopping/      courses, panier, commandes
    health/        médicaments, remboursements, mutuelle
    calendar/      rendez-vous, rappels
    budget/        suivi des dépenses
    family/        invitations, autorisations
    services/      services à domicile
    support/       assistance humaine
  admin/           back-office
```

Chaque feature : `data/` (repositories), `domain/` (modèles), `presentation/` (écrans). État : Riverpod. Navigation : go_router.

**Extensibilité** : un commerce, une mutuelle ou un service = une ligne en base + éventuellement un adaptateur implémentant une interface (`CatalogConnector`, `InsuranceConnector`). Aucun code spécifique dans l'UI.

## 4. Sécurité et conformité

| Sujet | Décision |
|---|---|
| Authentification | Supabase Auth (email/téléphone + mot de passe), MFA optionnelle, session courte + refresh |
| Autorisations | RLS PostgreSQL sur toutes les tables ; accès proche = table `family_links.permissions` |
| Conseillers | Accès **temporaire** via `support_grants` (consentement du titulaire, durée limitée, périmètre) |
| Journalisation | `audit_logs` écrit par triggers et fonctions ; chaque action d'un proche/conseiller identifiable |
| Identifiants Ameli | **Jamais stockés** ; import PDF uniquement tant qu'aucune API autorisée |
| Chiffrement | TLS en transit ; chiffrement disque HDS ; colonnes sensibles (n° sécu) via `pgsodium`/Vault |
| RGPD | Consentements tracés, export et suppression de compte, minimisation |
| Documents | Bucket Storage privé, URL signées courtes |

## 5. Flux clés

1. **Proche → action pour le titulaire** : le client envoie `acting_for = owner_id` ; la RLS vérifie `family_links` (statut `accepted` + permission) ; un trigger écrit `audit_logs.actor_id` (proche) et `owner_id` (titulaire).
2. **Demande d'aide** : le titulaire crée `support_requests` ; un conseiller la prend en charge ; l'accès aux données exige un `support_grants` actif accordé par le titulaire (ou à l'oral via le conseiller, enregistré).
3. **Mutuelle** : saisie des garanties (`insurance_benefits`) ; les consommations (`benefit_usages`) viennent de la saisie ou de l'import. Statut `declared` / `confirmed` : aucun remboursement n'est « acquis » sans `confirmed`.
4. **Rappels** : une tâche planifiée (pg_cron + Edge Function) lit `reminders` dus et envoie via FCM.

## 6. API

- CRUD simple : PostgREST (auto-généré, protégé par RLS).
- Logique métier sensible : Edge Functions (`place-order`, `import-statement`, `grant-support-access`, `send-reminders`, `stripe-webhook`).
- Versionnement : fonctions préfixées `v1_`.

## 7. Compromis assumés

- **Supabase** : rapide à mettre en place, mais l'hébergement HDS impose l'auto-hébergement (coût d'exploitation en plus).
- **Pas de connexions enseignes** : plus lent à alimenter en catalogue, mais légalement sûr.
- **Paiement Stripe** : activé seulement quand le modèle commercial est décidé (champ `payment_mode` par commerçant).

## 8. À réexaminer quand le projet grandit

- Séparer un service de commandes si les volumes augmentent.
- Moteur de recherche dédié (Meilisearch) pour les catalogues.
- Partitionnement des `audit_logs`.
- Faire valider le schéma par un DPO / juriste santé avant toute mise en production.

## 9. Feuille de route

| Étape | Contenu | Statut |
|---|---|---|
| 1 | Architecture + schéma BDD | ✅ Cette partie |
| 2-3 | Écrans + socle Flutter (thème, accueil, aide) | ✅ Socle inclus |
| 4 | Base de données | ✅ `schema.sql` |
| 5 | Inscription / connexion | ✅ Squelette inclus |
| 6-9 | Courses, santé, calendrier, budget, famille, admin, connexions, tests | ⏳ Plus tard |

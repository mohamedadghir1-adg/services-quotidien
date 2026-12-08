# Mon Quotidien

Application mobile et web qui aide les personnes âgées, isolées ou en situation de handicap à gérer leur
quotidien (courses, santé, mutuelle, rendez-vous, budget, services à domicile) avec une assistance humaine.

> ⚠️ **Dépôt à garder PRIVÉ.** L'application traite des données de santé. Ne publiez jamais de clé
> (Supabase `service_role`, compte de service Firebase, etc.) : le `.gitignore` en exclut les plus courantes.

## Structure
| Dossier | Contenu |
|---|---|
| `app/` | Application Flutter (Android, iOS, Web) |
| `supabase/schema.sql`, `supabase/migrations/` | Base de données PostgreSQL et règles de sécurité (à exécuter dans l'ordre) |
| `supabase/functions/` | Fonction serveur d'envoi des notifications |
| `supabase/tests/` | 167 tests automatiques de sécurité de la base |
| `docs/`, `ARCHITECTURE.md` | Architecture et mise en route des notifications |

## Vérifications automatiques (GitHub Actions)
À chaque envoi de code, GitHub exécute :
- **Flutter** : génération des dossiers de plateforme, `flutter analyze`, `flutter test`, compilation web ;
- **Database** : application du schéma et des migrations sur un PostgreSQL vierge, puis les tests de sécurité ;
- vérification de la fonction serveur (Deno).

Une croix rouge dans l'onglet **Actions** signifie qu'il faut corriger : ouvrez l'exécution en échec et
copiez le message d'erreur pour le faire corriger.

## Démarrage en local
Voir `app/README.md` (installation, création du premier administrateur) et `docs/NOTIFICATIONS.md`.

## État
Fonctionnel : tous les modules décrits dans `ARCHITECTURE.md` sauf ceux listés ci-dessous.
À faire : remboursements Assurance Maladie (import PDF), paiements Stripe,
ordonnances en photo, photos des produits. Avant une vraie mise en ligne : hébergement HDS, validation
juridique (RGPD / données de santé), textes légaux, vraies données commerciales.

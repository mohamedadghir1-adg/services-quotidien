# Tests de sécurité de la base de données

167 vérifications automatiques (qui voit quoi, famille, conseillers, administrateurs, commandes, réclamations, compte (export, suppression),
services, notifications). Elles tournent sur un vrai PostgreSQL local, avec une imitation minimale
de Supabase (schéma `auth`, rôles `anon` / `authenticated` / `service_role`).

```
pip install pgserver "psycopg[binary]"
python3 setup.py          # applique schema.sql + migrations 002 à 012 sur une base vide
python3 test_security.py  # lance les tests (code de sortie 0 = tout passe)
```
Les chemins sont relatifs : lancez les scripts depuis n'importe où. Ces tests tournent aussi sur GitHub (workflow « Database »).
À relancer après chaque nouvelle migration. Ces tests ne remplacent pas un audit de sécurité.

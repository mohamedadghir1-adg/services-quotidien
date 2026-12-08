import os, tempfile, pgserver, psycopg, sys, warnings
from pathlib import Path
warnings.filterwarnings("ignore")
BASE = Path(os.environ.get('SQLTEST_DIR', Path(tempfile.gettempdir()) / 'sqltest'))
BASE.mkdir(parents=True, exist_ok=True)
ROOT = Path(__file__).resolve().parents[1]  # dossier supabase/
srv = pgserver.get_server(str(BASE / 'pgdata'), cleanup_mode=None)
uri = srv.get_uri()
print("URI", uri)
(BASE / 'uri.txt').write_text(uri)
conn = psycopg.connect(uri, autocommit=True)
cur = conn.cursor()
cur.execute("drop schema if exists public cascade; create schema public; drop schema if exists auth cascade;")
for r in ('anon','authenticated','service_role'):
    cur.execute(f"do $$ begin if not exists (select 1 from pg_roles where rolname='{r}') then create role {r} nologin; end if; end $$;")
cur.execute("alter role service_role bypassrls")
cur.execute("""
create schema auth;
create table auth.users (id uuid primary key default gen_random_uuid(), email text,
  email_confirmed_at timestamptz, raw_user_meta_data jsonb default '{}'::jsonb);
create function auth.uid() returns uuid language sql stable as
  $$ select nullif(current_setting('request.jwt.claim.sub', true), '')::uuid $$;
create function auth.jwt() returns jsonb language sql stable as
  $$ select jsonb_build_object('email', current_setting('request.jwt.claim.email', true)) $$;
grant usage on schema auth to anon, authenticated, service_role;
grant usage on schema public to anon, authenticated, service_role;
""")
files = [str(ROOT / 'schema.sql')] + [str(f) for f in sorted((ROOT / 'migrations').glob('*.sql'))]
ok = True
for f in files:
    sql = open(f).read().replace('create extension if not exists "pgcrypto";', "")
    try:
        cur.execute(sql)
        print("OK  ", f.split('/')[-1])
    except Exception as e:
        ok = False
        print("FAIL", f.split('/')[-1], "->", str(e).strip().splitlines()[0:4])
        break
cur.execute("""
grant all on all tables in schema public to authenticated, service_role;
grant all on all sequences in schema public to authenticated, service_role;
grant select on all tables in schema public to anon;
""")
print("ALL OK" if ok else "STOPPED")
sys.exit(0 if ok else 1)

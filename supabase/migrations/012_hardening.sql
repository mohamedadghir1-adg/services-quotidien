-- Durcissement (recommandations du contrôle de sécurité Supabase).

-- Fonctions de déclencheur : elles ne doivent jamais être appelables à la main (API /rpc).
-- Un déclencheur s'exécute sans ce droit : il n'est vérifié qu'à la création du déclencheur.
revoke all on function handle_new_user, log_change, notify_staff_new_request, notify_owner_request_taken,
  notify_order_status, notify_booking_status from public, anon, authenticated;

-- Chemin de recherche fixé pour les fonctions de déclencheur restantes
alter function check_timezone() set search_path = '';
alter function keep_event_origin() set search_path = '';
alter function set_created_by() set search_path = '';
alter function set_recorded_by() set search_path = '';

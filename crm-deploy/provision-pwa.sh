#!/usr/bin/env bash
# One-time, additive database migration. Public customer entry remains disabled.
set -Eeuo pipefail
export PATH=/usr/sbin:/usr/bin:/sbin:/bin
[[ $EUID -eq 0 ]] || { echo "Root required for the one-time schema migration"; exit 1; }
[[ $# -eq 1 && -f "$1" ]] || { echo "Usage: provision-pwa.sh /path/to/reviewed/pwa-v1.sql"; exit 1; }
for cmd in runuser pg_dump psql systemctl curl python3 flock; do
  command -v "$cmd" >/dev/null || { echo "Missing command: $cmd"; exit 1; }
done
systemctl is-active --quiet perfume-crm-orders.service
umask 077
exec 9>/run/lock/perfume-pwa-provision.lock
flock -w 15 9
install -d -o root -g root -m 0700 /var/backups/perfume-crm
backup=$(mktemp /var/backups/perfume-crm/pre-pwa-XXXXXXXX.dump)
if ! runuser -u postgres -- pg_dump -Fc perfume_crm > "$backup"; then
  rm -f -- "$backup"
  echo "Backup failed; no migration attempted" >&2
  exit 1
fi
[[ -s "$backup" ]] || { echo "Empty backup; no migration attempted" >&2; exit 1; }
echo "CRM BACKUP OK"
# Fixed SQL from the same pinned revision. Existing orders are not migrated.
runuser -u postgres -- env PGOPTIONS='-c lock_timeout=5s -c statement_timeout=60s' \
  psql -X -v ON_ERROR_STOP=1 -d perfume_crm < "$1"
# Verify the actual database role, without assuming that a matching OS user exists.
runuser -u postgres -- psql -X -v ON_ERROR_STOP=1 -d perfume_crm <<'SQL'
BEGIN;
SET LOCAL ROLE crm_orders;
SELECT id FROM crm.pwa_phone_accounts_v1 LIMIT 0;
SELECT id FROM crm.pwa_call_challenges_v1 LIMIT 0;
SELECT id FROM crm.pwa_sessions_v1 LIMIT 0;
SELECT order_id FROM crm.pwa_order_owners_v1 LIMIT 0;
DO $$
BEGIN
 IF EXISTS (
   SELECT 1 FROM unnest(ARRAY['pwa_phone_accounts_v1','pwa_call_challenges_v1','pwa_sessions_v1','pwa_order_owners_v1']) t(name)
   CROSS JOIN unnest(ARRAY['SELECT','INSERT','UPDATE','DELETE']) p(priv)
   WHERE NOT has_table_privilege(current_user,'crm.'||t.name,p.priv)
 ) THEN RAISE EXCEPTION 'Missing PWA table privilege'; END IF;
END $$;
ROLLBACK;
SQL
echo "PWA SCHEMA VERIFIED"
# Reload the cached readiness state in the already deployed CRM service.
systemctl restart perfume-crm-orders.service
ok=0
for n in {1..15}; do
  if systemctl is-active --quiet perfume-crm-orders.service &&
     curl --noproxy '*' -fsS --max-time 5 http://127.0.0.1:8768/health >/dev/null; then
    ok=1; break
  fi
  sleep 2
done
[[ "$ok" == 1 ]] || { echo "CRM health check failed after restart; inspect service" >&2; exit 1; }
for shop in gagarin minina; do
  curl --noproxy '*' -fsS --max-time 30 \
    -H 'Content-Type: application/json' \
    -H 'Origin: https://vadimskobenko-collab.github.io' \
    --data "{\"action\":\"config\",\"shop\":\"$shop\"}" http://127.0.0.1:8768/api |
  python3 -c 'import json,sys; d=json.load(sys.stdin); assert d.get("orders") is True and d.get("samplesV1") is True,"Legacy checkout unavailable"; assert d.get("pwaServerV1") is True,"PWA server not deployed"; assert d.get("pwaStorageV1") is True,"PWA storage not ready"; assert all(d.get(k) is False for k in ("pwaCallV1","pwaAccountV1","pwaCheckoutV1")),"Unexpected release state"; print(sys.argv[1]+": CRM AND PWA STORAGE READY")' "$shop"
done
echo "PWA PROVISION COMPLETE — CUSTOMER ENTRY REMAINS CLOSED"

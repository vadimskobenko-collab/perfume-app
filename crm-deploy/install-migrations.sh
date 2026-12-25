#!/usr/bin/env bash
# Install a fixed runner. Future GitHub changes are SQL only, under a limited role.
set -Eeuo pipefail
export PATH=/usr/sbin:/usr/bin:/sbin:/bin
umask 077
[[ $EUID -eq 0 && $# -eq 1 && -f "$1" ]] || { echo "Usage: sudo bash install-migrations.sh /path/to/runner.py"; exit 1; }
for cmd in runuser psql pg_dump systemctl install useradd getent python3; do command -v "$cmd" >/dev/null || { echo "Missing command: $cmd"; exit 1; }; done
/usr/bin/python3 -I -c 'import psycopg2'
/usr/bin/python3 -I -c 'import ast,sys; ast.parse(open(sys.argv[1]).read())' "$1"
systemctl is-active --quiet perfume-crm-orders.service
role=crm_migrator
if ! id "$role" >/dev/null 2>&1; then
  useradd --system --no-create-home --shell /usr/sbin/nologin "$role"
fi
# No password and no superuser. No membership in the existing CRM role.
runuser -u postgres -- psql -X -v ON_ERROR_STOP=1 -d perfume_crm <<'SQL'
BEGIN;
DO $$
BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='crm_migrator') THEN
   CREATE ROLE crm_migrator LOGIN NOINHERIT NOSUPERUSER NOCREATEROLE NOCREATEDB NOREPLICATION NOBYPASSRLS;
 END IF;
 IF EXISTS(SELECT 1 FROM pg_roles WHERE rolname='crm_migrator'
   AND (rolsuper OR rolcreaterole OR rolcreatedb OR rolreplication OR rolbypassrls OR rolinherit OR NOT rolcanlogin))
   OR EXISTS(SELECT 1 FROM pg_auth_members WHERE member=(SELECT oid FROM pg_roles WHERE rolname='crm_migrator'))
 THEN RAISE EXCEPTION 'Existing migration role is not restricted'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='crm_orders') OR to_regclass('crm.orders') IS NULL
 THEN RAISE EXCEPTION 'Expected CRM database not found'; END IF;
END $$;
ALTER ROLE crm_migrator PASSWORD NULL;
GRANT CONNECT ON DATABASE perfume_crm TO crm_migrator;
GRANT USAGE,CREATE ON SCHEMA crm TO crm_migrator;
GRANT REFERENCES(id) ON crm.orders TO crm_migrator;
CREATE SCHEMA IF NOT EXISTS crm_migration_meta AUTHORIZATION postgres;
CREATE TABLE IF NOT EXISTS crm_migration_meta.applied (
 name text PRIMARY KEY,
 sha256 text NOT NULL CHECK(sha256 ~ '^[0-9a-f]{64}$'),
 applied_at timestamptz NOT NULL DEFAULT now()
);
REVOKE ALL ON SCHEMA crm_migration_meta FROM PUBLIC;
REVOKE ALL ON crm_migration_meta.applied FROM PUBLIC;
GRANT USAGE ON SCHEMA crm_migration_meta TO crm_migrator;
GRANT SELECT,INSERT ON crm_migration_meta.applied TO crm_migrator;
DO $$
BEGIN
 IF EXISTS (
   SELECT 1 FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
   WHERE n.nspname='crm' AND c.relkind IN ('r','p','v','m','f')
   AND c.relowner<>(SELECT oid FROM pg_roles WHERE rolname='crm_migrator')
   AND (has_table_privilege('crm_migrator',c.oid,'SELECT')
     OR has_table_privilege('crm_migrator',c.oid,'INSERT')
     OR has_table_privilege('crm_migrator',c.oid,'UPDATE')
     OR has_table_privilege('crm_migrator',c.oid,'DELETE')
     OR has_table_privilege('crm_migrator',c.oid,'TRUNCATE')
     OR has_table_privilege('crm_migrator',c.oid,'TRIGGER'))
 ) THEN RAISE EXCEPTION 'Migration role has unexpected existing CRM data access'; END IF;
END $$;
COMMIT;
SQL
# Verify local peer authentication as the actual OS/DB role. No pg_hba edits.
runuser -u "$role" -- psql -X -v ON_ERROR_STOP=1 -d perfume_crm -U "$role" -Atc \
  "SELECT current_user=session_user AND current_user='crm_migrator'" | grep -qx t
install -d -o root -g root -m 0755 /usr/local/lib/perfume-crm-migrations
install -o root -g root -m 0755 "$1" /usr/local/lib/perfume-crm-migrations/runner.py
install -d -o root -g root -m 0700 /var/lib/perfume-crm-migrations /var/backups/perfume-crm
cat > /etc/systemd/system/perfume-crm-migrations.service <<'UNIT'
[Unit]
Description=Apply reviewed CRM SQL migrations from GitHub
Wants=network-online.target
After=network-online.target postgresql.service

[Service]
Type=oneshot
User=root
UMask=0077
ExecStart=/usr/bin/python3 -I /usr/local/lib/perfume-crm-migrations/runner.py
TimeoutStartSec=15min
UNIT
cat > /etc/systemd/system/perfume-crm-migrations.timer <<'UNIT'
[Unit]
Description=Check CRM schema migrations

[Timer]
OnActiveSec=1min
OnUnitInactiveSec=5min
AccuracySec=15s
Unit=perfume-crm-migrations.service

[Install]
WantedBy=timers.target
UNIT
systemctl daemon-reload
systemctl enable --now perfume-crm-migrations.timer
rm -f /var/lib/perfume-crm-migrations/failed-revision
if ! systemctl start perfume-crm-migrations.service; then
  journalctl -u perfume-crm-migrations.service -n 25 --no-pager
  echo "Migration mechanism installed; first migration failed. Customer access stays closed." >&2
  exit 1
fi
journalctl -u perfume-crm-migrations.service -n 25 --no-pager
systemctl is-active --quiet perfume-crm-migrations.timer
echo "CRM MIGRATION ACCESS READY"

#!/usr/bin/env bash
# Local-only CRM bootstrap for Ubuntu 24.04 / PostgreSQL 16.
# Does not change the live storefronts, UFW rules or SSH settings.
set -Eeuo pipefail
export LC_ALL=C
trap 'echo "SETUP FAILED at line $LINENO" >&2' ERR
[[ $EUID -eq 0 ]] || { echo "Run as root"; exit 1; }
cd /
if ! ufw status | grep -q '^Status: active'; then
  echo "UFW must be active before setup."; exit 1
fi
if ! pg_isready -q; then
  echo "PostgreSQL must be running."; exit 1
fi
pglocal=$(runuser -u postgres -- psql -XAt -d postgres -c 'SHOW listen_addresses')
[[ "$pglocal" == "localhost" || -z "$pglocal" ]] || { echo "PostgreSQL is not restricted to localhost; stopping."; exit 1; }

echo "[1/6] Installing packages"
export DEBIAN_FRONTEND=noninteractive
# Do not install a default publicly listening nginx server.
apt-get update
apt-get install -y --no-install-recommends python3 curl nginx

echo "[2/6] Creating database and importing existing schema"
if [[ $(runuser -u postgres -- psql -XAt -d postgres -c "SELECT count(*) FROM pg_database WHERE datname='perfume_crm'") == 0 ]]; then
  runuser -u postgres -- createdb perfume_crm
fi
install -d -m 0700 /var/backups/perfume-crm
# Preserve any existing database before schema changes.
umask 077
pre=$(mktemp /var/backups/perfume-crm/before-XXXXXXXX.dump)
runuser -u postgres -- pg_dump -Fc perfume_crm > "$pre"
pg_restore -l "$pre" >/dev/null
has_schema=$(runuser -u postgres -- psql -XAt -d perfume_crm -c "SELECT count(*) FROM pg_namespace WHERE nspname='crm'")
if [[ "$has_schema" == 0 ]]; then
runuser -u postgres -- psql -X -v ON_ERROR_STOP=1 -d perfume_crm <<'SQL'
BEGIN;
CREATE SCHEMA IF NOT EXISTS crm;
REVOKE ALL ON SCHEMA crm FROM PUBLIC;
CREATE TABLE crm.customers (
 telegram_id bigint PRIMARY KEY CHECK (telegram_id > 0),
 created_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE crm.customer_contacts (
 telegram_id bigint PRIMARY KEY REFERENCES crm.customers ON DELETE CASCADE,
 phone text,
 display_name text,
 updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE crm.daily_visitors (
 visit_date date NOT NULL,
 store text NOT NULL CHECK (store IN ('gagarin','by_minina')),
 telegram_id bigint NOT NULL REFERENCES crm.customers ON DELETE CASCADE,
 first_seen timestamptz NOT NULL DEFAULT now(),
 PRIMARY KEY (visit_date, store, telegram_id)
);
CREATE INDEX daily_visitors_person_date ON crm.daily_visitors (telegram_id, visit_date);
CREATE VIEW crm.daily_store_stats AS
 SELECT visit_date, store, count(*) AS unique_visitors
 FROM crm.daily_visitors GROUP BY visit_date, store;
CREATE VIEW crm.daily_total_stats AS
 SELECT visit_date, count(DISTINCT telegram_id) AS unique_visitors
 FROM crm.daily_visitors GROUP BY visit_date;
REVOKE ALL ON ALL TABLES IN SCHEMA crm FROM PUBLIC;
COMMIT;
SQL
else
  echo "Existing crm schema found. Leaving it unchanged."
fi
relations=$(runuser -u postgres -- psql -XAt -d perfume_crm -c "SELECT count(*) FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace WHERE n.nspname='crm' AND c.relname IN ('customers','customer_contacts','daily_visitors','daily_store_stats','daily_total_stats')")
[[ "$relations" == 5 ]] || { echo "CRM schema incomplete; stopping."; exit 1; }

echo "[3/6] Setting up local health API"
if ! id crm_health >/dev/null 2>&1; then
  useradd --system --no-create-home --shell /usr/sbin/nologin crm_health
fi
if [[ $(runuser -u postgres -- psql -XAt -d postgres -c "SELECT count(*) FROM pg_roles WHERE rolname='crm_health'") == 0 ]]; then
  runuser -u postgres -- psql -X -v ON_ERROR_STOP=1 -d postgres -c 'CREATE ROLE crm_health LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION'
fi
runuser -u postgres -- psql -X -v ON_ERROR_STOP=1 -d postgres -c 'GRANT CONNECT ON DATABASE perfume_crm TO crm_health'
install -d -m 0755 /opt/perfume-crm
cat > /opt/perfume-crm/health.py <<'PY'
from http.server import BaseHTTPRequestHandler, HTTPServer
import subprocess

class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path != "/health":
            self.send_error(404)
            return
        try:
            r = subprocess.run(
                ["/usr/bin/psql", "-XAt", "-w", "-d", "perfume_crm", "-c", "SELECT 1"],
                capture_output=True, timeout=3, check=False,
            )
            ok = r.returncode == 0 and r.stdout.strip() == b"1"
        except (OSError, subprocess.TimeoutExpired):
            ok = False
        body = b'{"status":"ok","database":"ok"}' if ok else b'{"status":"error"}'
        self.send_response(200 if ok else 503)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

HTTPServer(("127.0.0.1", 8765), Handler).serve_forever()
PY
chmod 0644 /opt/perfume-crm/health.py
cat > /etc/systemd/system/perfume-crm-health.service <<'UNIT'
[Unit]
Description=Perfume CRM local health check
After=postgresql.service
Requires=postgresql.service

[Service]
User=crm_health
Group=crm_health
ExecStart=/usr/bin/python3 /opt/perfume-crm/health.py
Restart=on-failure
NoNewPrivileges=true
PrivateTmp=true
ProtectSystem=strict
ProtectHome=true

[Install]
WantedBy=multi-user.target
UNIT
chmod 0644 /etc/systemd/system/perfume-crm-health.service
systemctl daemon-reload
systemctl enable perfume-crm-health.service
systemctl restart perfume-crm-health.service

echo "[4/6] Configuring local-only web proxy"
# Only remove the unmodified package default symlink; never delete custom sites.
if [[ -L /etc/nginx/sites-enabled/default ]] && [[ $(readlink -f /etc/nginx/sites-enabled/default) == /etc/nginx/sites-available/default ]]; then
  rm /etc/nginx/sites-enabled/default
fi
cat > /etc/nginx/conf.d/perfume-crm-local.conf <<'NGINX'
server {
    listen 127.0.0.1:8080;
    server_name localhost;
    location = /health {
        proxy_pass http://127.0.0.1:8765/health;
    }
    location / {
        return 404;
    }
}
NGINX
chmod 0644 /etc/nginx/conf.d/perfume-crm-local.conf
nginx -t
systemctl enable nginx
systemctl restart nginx

echo "[5/6] Creating local daily database backups"
cat > /usr/local/sbin/perfume-crm-backup <<'BACKUP'
#!/usr/bin/env bash
set -euo pipefail
umask 077
cd /
dir=/var/backups/perfume-crm
install -d -m 0700 "$dir"
tmp=$(mktemp "$dir/.backup-XXXXXXXX")
trap 'rm -f "$tmp"' EXIT
runuser -u postgres -- pg_dump -Fc perfume_crm > "$tmp"
pg_restore -l "$tmp" >/dev/null
mv "$tmp" "$dir/crm-$(date -u +%Y%m%dT%H%M%SZ).dump"
find "$dir" -maxdepth 1 -type f -name 'crm-*.dump' -mtime +7 -delete
BACKUP
chmod 0700 /usr/local/sbin/perfume-crm-backup
cat > /etc/systemd/system/perfume-crm-backup.service <<'UNIT'
[Unit]
Description=Local Perfume CRM database backup
After=postgresql.service

[Service]
Type=oneshot
ExecStart=/usr/local/sbin/perfume-crm-backup
UNIT
cat > /etc/systemd/system/perfume-crm-backup.timer <<'UNIT'
[Unit]
Description=Daily Perfume CRM database backup

[Timer]
OnCalendar=daily
Persistent=true

[Install]
WantedBy=timers.target
UNIT
chmod 0644 /etc/systemd/system/perfume-crm-backup.{service,timer}
systemctl daemon-reload
systemctl start perfume-crm-backup.service
systemctl enable --now perfume-crm-backup.timer

echo "[6/6] Checking services"
systemctl is-active --quiet perfume-crm-health.service
systemctl is-active --quiet nginx
systemctl is-active --quiet perfume-crm-backup.timer
curl --noproxy '*' -fsS --retry 5 --retry-connrefused --retry-delay 1 --max-time 10 http://127.0.0.1:8080/health
echo
echo "CRM SETUP OK (LOCAL TEST ONLY)"
echo "No public API or real customer data. Local backups are not off-site backups."

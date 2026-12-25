#!/usr/bin/env bash
# Run only after integration CI and review. Schema only; never activates login or restarts CRM.
set -Eeuo pipefail
[[ $EUID -eq 0 ]] || { echo "Root required for the one-time schema migration"; exit 1; }
[[ $# -eq 1 && -f "$1" ]] || { echo "Usage: provision-pwa.sh /path/to/reviewed/pwa-v1.sql"; exit 1; }
systemctl is-active --quiet perfume-crm-orders.service
umask 077
install -d -m 0700 /var/backups/perfume-crm
backup="/var/backups/perfume-crm/pre-pwa-$(date -u +%Y%m%dT%H%M%SZ).dump"
runuser -u postgres -- pg_dump -Fc perfume_crm > "$backup"
runuser -u postgres -- psql -X -v ON_ERROR_STOP=1 -d perfume_crm < "$1"
runuser -u crm_orders -- psql -X -v ON_ERROR_STOP=1 -d perfume_crm -c 'SELECT id FROM crm.pwa_phone_accounts_v1 LIMIT 0' >/dev/null
echo "PWA SCHEMA VERIFIED; public login remains disabled"

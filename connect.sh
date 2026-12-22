#!/bin/bash
set -Eeuo pipefail
[[ $EUID -eq 0 ]]
systemctl is-active --quiet perfume-crm-orders.service
curl --noproxy '*' -fsS --max-time 5 http://127.0.0.1:8768/health
echo
domain=perfume-crm.duckdns.org
conf=/etc/nginx/conf.d/perfume-crm-public.conf
limits=/etc/nginx/conf.d/perfume-crm-limits.conf
[[ -s /etc/letsencrypt/live/$domain/fullchain.pem && -s /etc/letsencrypt/live/$domain/privkey.pem ]]
[[ "$(getent ahostsv4 "$domain" | awk '{print $1}' | sort -u)" == "46.173.218.220" ]] || { echo "DNS mismatch"; exit 1; }
[[ -f "$conf" ]] || { echo "Existing HTTPS config missing"; exit 1; }
umask 077
backup=$(mktemp -d /var/backups/perfume-crm/nginx-XXXXXXXX)
cp -a "$conf" "$backup/public.conf"
if [[ -f "$limits" ]]; then cp -a "$limits" "$backup/limits.conf"; fi
rollback() {
    cp -a "$backup/public.conf" "$conf"
    if [[ -f "$backup/limits.conf" ]]; then cp -a "$backup/limits.conf" "$limits"; else rm -f "$limits"; fi
    nginx -t && systemctl reload nginx
}
cat > "$limits" <<'NGINX'
limit_req_zone $binary_remote_addr zone=perfume_crm_ip:2m rate=20r/m;
limit_req_zone $server_name zone=perfume_crm_total:1m rate=60r/m;
limit_conn_zone $server_name zone=perfume_crm_conns:1m;
NGINX
cat > "$conf" <<'NGINX'
server {
    listen 80;
    server_name perfume-crm.duckdns.org;
    location ^~ /.well-known/acme-challenge/ {
        root /var/www/perfume-acme;
        default_type text/plain;
        try_files $uri =404;
    }
    location / { return 301 https://perfume-crm.duckdns.org$request_uri; }
}
server {
    listen 443 ssl;
    server_name perfume-crm.duckdns.org;
    ssl_certificate /etc/letsencrypt/live/perfume-crm.duckdns.org/fullchain.pem;
    ssl_certificate_key /etc/letsencrypt/live/perfume-crm.duckdns.org/privkey.pem;
    ssl_protocols TLSv1.2 TLSv1.3;
    add_header X-Content-Type-Options nosniff always;
    location = /health {
        default_type text/plain;
        return 200 "HTTPS OK\n";
    }
    location = /api {
        client_max_body_size 32k;
        limit_req zone=perfume_crm_ip burst=10 nodelay;
        limit_req zone=perfume_crm_total burst=20 nodelay;
        limit_req_status 429;
        limit_conn perfume_crm_conns 6;
        limit_conn_status 429;
        access_log off;
        proxy_connect_timeout 3s;
        proxy_send_timeout 10s;
        proxy_read_timeout 60s;
        proxy_pass http://127.0.0.1:8768/api;
        proxy_set_header Host $host;
        proxy_set_header Authorization $http_authorization;
        proxy_set_header Origin $http_origin;
    }
    location / { return 404; }
}
NGINX
chmod 0644 "$conf" "$limits"
if ! nginx -t || ! systemctl reload nginx; then rollback; exit 1; fi
# Verify activation without creating any real order or requesting credentials.
url="https://$domain/api"
ready=0
for attempt in $(seq 1 10); do
    if curl --noproxy '*' -fsS --max-time 5 --resolve "$domain:443:127.0.0.1" -H 'Origin: https://vadimskobenko-collab.github.io' -H 'Content-Type: application/json' --data '{"action":"config","shop":"gagarin"}' "$url" 2>/dev/null | python3 -c 'import json,sys; assert json.load(sys.stdin)["orders"] is True' 2>/dev/null; then
        ready=1
        break
    fi
    sleep 2
done
if [[ "$ready" != 1 ]]; then
    echo "HTTPS API unavailable after reload. Active server definitions:"
    nginx -T 2>&1 | grep -E 'configuration file |listen .*443|server_name |location = /api|conflicting server name' || true
    echo "Local API response:"
    curl --noproxy '*' -sS --max-time 5 -H 'Origin: https://vadimskobenko-collab.github.io' -H 'Content-Type: application/json' --data '{"action":"config","shop":"gagarin"}' http://127.0.0.1:8768/api || true
    echo
    rollback
    exit 1
fi
code=$(curl --noproxy '*' -sS --max-time 10 --resolve "$domain:443:127.0.0.1" -o /dev/null -w '%{http_code}' -H 'Origin: https://vadimskobenko-collab.github.io' -H 'Content-Type: application/json' --data '{"action":"dashboard","shop":"gagarin"}' "$url")
if [[ "$code" != 401 ]]; then rollback; echo "Admin authorization check failed"; exit 1; fi
systemctl enable --now perfume-crm-backup.timer certbot.timer
echo "CRM CONNECTED OK"
echo "Orders: $url"
echo "Contacts and mailing disabled; orders are unconfirmed requests until manually verified in Telegram."

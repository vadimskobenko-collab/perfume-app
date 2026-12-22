#!/usr/bin/env bash
# Public TLS readiness endpoint only. No CRM data or API is exposed.
set -Eeuo pipefail
export LC_ALL=C
trap 'echo "HTTPS SETUP FAILED at line $LINENO" >&2' ERR
[[ $EUID -eq 0 ]] || { echo "Run as root"; exit 1; }
domain=perfume-crm.duckdns.org
expected=46.173.218.220
ufw status | grep -q '^Status: active' || { echo "UFW is inactive"; exit 1; }
ufw status | grep -Eq '^22/tcp[[:space:]]+DENY' || { echo "SSH deny rule not found; stopping"; exit 1; }
[[ "$(getent ahostsv4 "$domain" | awk '{print $1}' | sort -u)" == "$expected" ]] || { echo "DNS mismatch"; exit 1; }
systemctl is-active --quiet nginx
echo "[1/4] Installing Certbot"
export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get install -y --no-install-recommends certbot
install -d -m 0755 /var/www/perfume-acme
conf=/etc/nginx/conf.d/perfume-crm-public.conf
echo "[2/4] Configuring HTTP certificate challenge"
if [[ ! -s /etc/letsencrypt/live/$domain/fullchain.pem || ! -s /etc/letsencrypt/live/$domain/privkey.pem ]]; then
cat > "$conf" <<'NGINX'
server {
    listen 80;
    server_name perfume-crm.duckdns.org;
    location ^~ /.well-known/acme-challenge/ {
        root /var/www/perfume-acme;
        default_type text/plain;
        try_files $uri =404;
    }
    location / { return 404; }
}
NGINX
nginx -t
systemctl reload nginx
fi
ufw allow 80/tcp
echo "[3/4] Obtaining certificate"
certbot certonly --webroot -w /var/www/perfume-acme -d "$domain" --cert-name "$domain" --non-interactive --agree-tos --register-unsafely-without-email --keep-until-expiring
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
    location / { return 404; }
}
NGINX
nginx -t
systemctl reload nginx
ufw allow 443/tcp
echo "[4/4] Enabling renewal and testing HTTPS"
install -d -m 0755 /etc/letsencrypt/renewal-hooks/deploy
printf '%s\n' '#!/bin/sh' 'nginx -t && systemctl reload nginx' > /etc/letsencrypt/renewal-hooks/deploy/perfume-nginx
chmod 0755 /etc/letsencrypt/renewal-hooks/deploy/perfume-nginx
systemctl enable --now certbot.timer
systemctl is-active --quiet certbot.timer
[[ "$(curl --noproxy '*' -fsS --max-time 10 --resolve "$domain:443:127.0.0.1" "https://$domain/health")" == "HTTPS OK" ]]
[[ "$(curl --noproxy '*' -sS --max-time 10 --resolve "$domain:443:127.0.0.1" -o /dev/null -w '%{http_code}' "https://$domain/api")" == 404 ]]
echo "HTTPS SETUP OK"
echo "Public endpoint: https://$domain/health"
echo "CRM remains local. Renewal timer enabled; renewal itself not yet tested."

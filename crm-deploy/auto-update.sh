#!/usr/bin/env bash
# Install an outbound-only, periodic CRM deployment check on the existing VPS.
set -Eeuo pipefail
export PATH=/usr/sbin:/usr/bin:/sbin:/bin
[[ $EUID -eq 0 ]] || { echo 'Run this installer with sudo'; exit 1; }
for cmd in curl sha256sum systemctl install flock bash; do command -v "$cmd" >/dev/null || { echo "Missing command: $cmd"; exit 1; }; done
[[ -x /usr/local/sbin/perfume-crm-deploy && -f /opt/perfume-crm-orders/orders.py ]] || { echo 'Existing CRM deployment command not found'; exit 1; }
install -d -o root -g root -m 0700 /var/lib/perfume-crm-auto
stage=$(mktemp -d)
trap 'rm -rf -- "$stage"' EXIT
cat > "$stage/check" <<'CHECK'
#!/usr/bin/env bash
set -Eeuo pipefail
export PATH=/usr/sbin:/usr/bin:/sbin:/bin
umask 077
state=/var/lib/perfume-crm-auto
exec 8>/run/lock/perfume-crm-auto.lock
flock -n 8 || exit 0
tmp=$(mktemp -d "$state/check.XXXXXX")
trap 'rm -rf -- "$tmp"' EXIT
curl --proto '=https' --tlsv1.2 --fail --silent --show-error --connect-timeout 10 --max-time 30 --retry 1 \
  https://raw.githubusercontent.com/vadimskobenko-collab/perfume-app/main/crm-deploy/patch.py -o "$tmp/patch"
[[ -s "$tmp/patch" ]] || { echo 'Empty CRM patch; no changes made' >&2; exit 1; }
read -r digest _ < <(sha256sum "$tmp/patch")
[[ "$digest" =~ ^[0-9a-f]{64}$ ]] || exit 1
if [[ -f "$state/last-success.sha256" ]] && [[ "$(cat "$state/last-success.sha256")" == "$digest" ]]; then
  echo 'CRM patch unchanged; deployment skipped'
  exit 0
fi
echo "New CRM patch detected: $digest"
/usr/local/sbin/perfume-crm-deploy
# Record success only after the existing deploy command's tests and health checks pass.
printf '%s\n' "$digest" > "$tmp/success"
mv -f -- "$tmp/success" "$state/last-success.sha256"
echo 'CRM AUTO UPDATE SUCCESS'
CHECK
cat > "$stage/perfume-crm-auto.service" <<'UNIT'
[Unit]
Description=Check GitHub and deploy updated Perfume CRM
Wants=network-online.target
After=network-online.target

[Service]
Type=oneshot
User=root
UMask=0077
ExecStart=/usr/local/sbin/perfume-crm-auto-check
TimeoutStartSec=15min
UNIT
cat > "$stage/perfume-crm-auto.timer" <<'UNIT'
[Unit]
Description=Check for Perfume CRM updates every three minutes

[Timer]
OnActiveSec=1min
OnUnitInactiveSec=3min
AccuracySec=15s
Unit=perfume-crm-auto.service

[Install]
WantedBy=timers.target
UNIT
bash -n "$stage/check"
if command -v systemd-analyze >/dev/null; then
  # The service refers to the installed path, so verify after installing it.
  :
fi
install -o root -g root -m 0755 "$stage/check" /usr/local/sbin/perfume-crm-auto-check
install -o root -g root -m 0644 "$stage/perfume-crm-auto.service" /etc/systemd/system/perfume-crm-auto.service
install -o root -g root -m 0644 "$stage/perfume-crm-auto.timer" /etc/systemd/system/perfume-crm-auto.timer
systemctl daemon-reload
systemctl enable --now perfume-crm-auto.timer
echo 'CRM AUTO TIMER ENABLED'
# Run the first check now. If it fails, leave the timer enabled for future retries.
if ! systemctl start perfume-crm-auto.service; then
  journalctl -u perfume-crm-auto.service -n 40 --no-pager
  echo 'CRM AUTO TIMER ENABLED; FIRST UPDATE FAILED (will retry)' >&2
  exit 1
fi
journalctl -u perfume-crm-auto.service -n 30 --no-pager
systemctl is-enabled --quiet perfume-crm-auto.timer
systemctl is-active --quiet perfume-crm-auto.timer
systemctl list-timers perfume-crm-auto.timer --no-pager
echo 'CRM AUTO DEPLOY READY'

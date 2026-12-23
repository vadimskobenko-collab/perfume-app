#!/usr/bin/env bash
# One-time provisioning on the existing CRM host. Does not deploy CRM by itself.
set -Eeuo pipefail
export PATH=/usr/sbin:/usr/bin:/sbin:/bin
[[ $EUID -eq 0 ]] || { echo 'Run as root (sudo bash ...)'; exit 1; }
for cmd in sudo visudo curl python3 ssh-keygen runuser flock systemctl useradd install; do command -v "$cmd" >/dev/null || { echo "Missing required command: $cmd"; exit 1; }; done
[[ -f /opt/perfume-crm-orders/orders.py && -f /etc/ssh/ssh_host_ed25519_key.pub ]] || { echo 'CRM or SSH host key not found'; exit 1; }
systemctl is-active --quiet perfume-crm-orders.service
id nobody >/dev/null
account=perfume-deploy
home=/var/lib/perfume-deploy
keys=/root/perfume-deploy-credentials
if id "$account" >/dev/null 2>&1; then
  [[ "$(getent passwd "$account" | cut -d: -f6)" == "$home" ]] || { echo 'Unexpected existing deploy account; stopped'; exit 1; }
else
  useradd --system --no-create-home --home-dir "$home" --shell /bin/bash "$account"
fi
install -d -o root -g root -m 0755 "$home" "$home/.ssh"
install -d -o root -g root -m 0700 "$keys" /var/lib/perfume-crm-deploy-backups
if [[ ! -s "$keys/actions" || ! -s "$keys/actions.pub" ]]; then
  umask 077
  ssh-keygen -q -t ed25519 -N '' -C perfume-crm-actions -f "$keys/actions"
fi
cat > /usr/local/sbin/perfume-crm-deploy <<'DEPLOY'
#!/usr/bin/env bash
set -Eeuo pipefail
export PATH=/usr/sbin:/usr/bin:/sbin:/bin
umask 077
[[ $EUID -eq 0 && $# -eq 0 ]] || exit 1
exec 9>/run/lock/perfume-crm-deploy.lock
flock -w 60 9
app=/opt/perfume-crm-orders
file="$app/orders.py"
service=perfume-crm-orders.service
backupdir=/var/lib/perfume-crm-deploy-backups
repo=vadimskobenko-collab/perfume-app
fetch(){ curl --proto '=https' --tlsv1.2 --fail --silent --show-error --max-time 45 --retry 2 "$@"; }
sha=$(fetch "https://api.github.com/repos/$repo/git/ref/heads/main" | python3 -c 'import json,sys; print(json.load(sys.stdin)["object"]["sha"])')
[[ "$sha" =~ ^[0-9a-f]{40}$ ]] || { echo 'Invalid revision'; exit 1; }
stage=$(mktemp -d)
candidate=''
backup=''
installed=0
complete=0
cleanup(){
  local status=$?
  trap - EXIT
  if [[ "$installed" == 1 && "$complete" == 0 ]]; then
    echo 'Deployment failed; restoring previous CRM' >&2
    cp -a -- "$backup" "$file"
    systemctl restart "$service" || true
  fi
  [[ -z "$candidate" ]] || rm -f -- "$candidate"
  rm -rf -- "$stage"
  exit "$status"
}
trap cleanup EXIT
# Repository code is executed only as nobody; it never receives root or SSH privileges.
chgrp "$(id -gn nobody)" "$stage"
chmod 0750 "$stage"
fetch "https://raw.githubusercontent.com/$repo/$sha/crm-deploy/patch.py" > "$stage/patch.py"
cp -- "$file" "$stage/input.py"
chgrp "$(id -gn nobody)" "$stage/patch.py" "$stage/input.py"
chmod 0640 "$stage/patch.py" "$stage/input.py"
timeout 90 runuser -u nobody -- python3 -I -B "$stage/patch.py" "$stage/input.py" /dev/stdout > "$stage/new.py"
[[ -s "$stage/new.py" ]] || { echo 'Patch returned empty file'; exit 1; }
python3 -I -c 'import ast,sys; ast.parse(open(sys.argv[1]).read())' "$stage/new.py"
check(){
  systemctl is-active --quiet "$service" || return 1
  curl --noproxy '*' -fsS --max-time 5 http://127.0.0.1:8768/health >/dev/null || return 1
  for shop in gagarin minina; do
    curl --noproxy '*' -fsS --max-time 5 -H 'Origin: https://vadimskobenko-collab.github.io' -H 'Content-Type: application/json' --data "{\"action\":\"config\",\"shop\":\"$shop\"}" http://127.0.0.1:8768/api | python3 -c 'import json,sys; d=json.load(sys.stdin); assert d.get("orders") is True and d.get("samplesV1") is True' || return 1
  done
}
if cmp -s "$file" "$stage/new.py"; then check; echo "CRM already current: $sha"; complete=1; exit 0; fi
backup="$backupdir/orders-$(date -u +%Y%m%dT%H%M%SZ)-$sha.py"
cp -a -- "$file" "$backup"
candidate=$(mktemp "$app/.deploy-candidate-XXXXXX")
cp -- "$stage/new.py" "$candidate"
chmod --reference="$file" "$candidate"
chown --reference="$file" "$candidate"
installed=1
mv -fT -- "$candidate" "$file"
candidate=''
systemctl restart "$service"
ok=0
for n in {1..10}; do if check; then ok=1; break; fi; sleep 2; done
[[ "$ok" == 1 ]] || { echo 'CRM health or config check failed'; exit 1; }
complete=1
echo "CRM SAMPLES CONNECTED OK — $sha"
DEPLOY
cat > /usr/local/sbin/perfume-crm-ssh <<'SSH'
#!/usr/bin/env bash
set -eu
[[ "${SSH_ORIGINAL_COMMAND:-}" == deploy ]] || { echo 'Only CRM deployment is permitted'; exit 1; }
exec /usr/bin/sudo -n /usr/local/sbin/perfume-crm-deploy
SSH
chown root:root /usr/local/sbin/perfume-crm-deploy /usr/local/sbin/perfume-crm-ssh
chmod 0755 /usr/local/sbin/perfume-crm-deploy /usr/local/sbin/perfume-crm-ssh
temp=$(mktemp)
printf '%s\n' 'perfume-deploy ALL=(root) NOPASSWD: /usr/local/sbin/perfume-crm-deploy ""' > "$temp"
visudo -cf "$temp" >/dev/null
install -o root -g root -m 0440 "$temp" /etc/sudoers.d/perfume-crm-deploy
rm -f -- "$temp"
printf 'restrict,command="/usr/local/sbin/perfume-crm-ssh" %s\n' "$(cat "$keys/actions.pub")" > "$home/.ssh/authorized_keys"
chown root:root "$home/.ssh/authorized_keys"
chmod 0644 "$home/.ssh/authorized_keys"
python3 - "$keys" <<'PY'
import json,sys
from pathlib import Path
p=Path(sys.argv[1])
hostkey=Path('/etc/ssh/ssh_host_ed25519_key.pub').read_text().split()
bundle=dict(private_key=(p/'actions').read_text(),known_hosts='perfume-crm.duckdns.org '+ ' '.join(hostkey[:2])+'\n')
(p/'github-secret.json').write_text(json.dumps(bundle,separators=(',',':'))+'\n')
(p/'github-secret.json').chmod(0o600)
PY
echo 'DEPLOY SETUP OK'
echo 'Create GitHub Actions secret CRM_DEPLOY_BUNDLE using this file (do NOT paste into chat):'
echo '  sudo cat /root/perfume-deploy-credentials/github-secret.json'
echo 'No CRM service or orders were modified during setup.'

#!/usr/bin/env bash
# One-time bootstrap for the existing CRM host. The unprivileged migration
# worker reads SQL from main. Never change the public customer release flag.
set -Eeuo pipefail
export PATH=/usr/sbin:/usr/bin:/sbin:/bin
umask 077
[[ $EUID -eq 0 ]] || { echo "Run on the CRM host as root"; exit 1; }
systemctl is-active --quiet perfume-crm-orders.service || { echo "CRM service not active"; exit 1; }
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
cd "$work"
base=https://raw.githubusercontent.com/vadimskobenko-collab/perfume-app/9dbcb0d88ac4a7cceb12bbb396c3270cfbea73be/crm-deploy
for file in install-migrations.sh migration-runner.py; do
  curl -fsS --proto '=https' --max-time 40 --retry 2 -o "$file" "$base/$file"
done
sha256sum --check <<'HASHES'
510dc79deb185180e32ec19649e9e4d20da97df09426e064bda5c2bee80cf750  install-migrations.sh
c885642ea4f022aca3ce406808cd241ee3a106c3ad1a9b3b8c9e2acbbbeb9da9  migration-runner.py
HASHES
# Avoid inheriting the root-only temporary directory in runuser.
(cd / && bash "$work/install-migrations.sh" "$work/migration-runner.py")
python3 -I - <<'PY'
import json
from urllib import request
opener = request.build_opener(request.ProxyHandler({}))
for shop in ("gagarin", "minina"):
    req = request.Request("http://127.0.0.1:8768/api",
        data=json.dumps(dict(action="config", shop=shop)).encode(),
        headers={"Content-Type": "application/json", "Origin": "https://vadimskobenko-collab.github.io"})
    with opener.open(req, timeout=30) as r:
        cfg = json.loads(r.read(32768))
    if cfg.get("shop") != shop or any(cfg.get(k) is not True for k in ("orders", "samplesV1", "pwaServerV1", "pwaStorageV1")):
        raise SystemExit(shop + " CRM STORAGE CHECK FAILED")
    if any(cfg.get(k) is not False for k in ("pwaStorageSetupRequiredV1", "pwaCallV1", "pwaAccountV1", "pwaCheckoutV1")):
        raise SystemExit(shop + " UNEXPECTED RELEASE STATE")
    print(shop + " CRM STORAGE OK")
PY
echo "BOTH STORES READY FOR PWA TESTING"

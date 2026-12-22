#!/usr/bin/env bash
# Local synthetic order API. No real customer information, no public listeners.
set -Eeuo pipefail
export LC_ALL=C
trap 'echo "API SETUP FAILED at line $LINENO" >&2' ERR
[[ $EUID -eq 0 ]] || { echo "Run as root"; exit 1; }
cd /
ufw status | grep -q '^Status: active' || { echo "UFW is inactive"; exit 1; }
pg_isready -q
[[ "$(runuser -u postgres -- psql -XAt -d postgres -c 'SHOW listen_addresses')" == localhost ]] || { echo "Check PostgreSQL listeners"; exit 1; }
apt-get install -y --no-install-recommends python3-psycopg2
if ! id crm_test >/dev/null 2>&1; then
  useradd --system --no-create-home --shell /usr/sbin/nologin crm_test
fi
if [[ "$(runuser -u postgres -- psql -XAt -d postgres -c "SELECT count(*) FROM pg_roles WHERE rolname='crm_test'")" == 0 ]]; then
  runuser -u postgres -- psql -X -v ON_ERROR_STOP=1 -d postgres -c 'CREATE ROLE crm_test LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION'
fi
if [[ "$(runuser -u postgres -- psql -XAt -d postgres -c "SELECT count(*) FROM pg_database WHERE datname='perfume_crm_test'")" == 0 ]]; then
  runuser -u postgres -- createdb perfume_crm_test
fi
runuser -u postgres -- psql -X -v ON_ERROR_STOP=1 -d perfume_crm_test <<'SQL'
BEGIN;
REVOKE ALL ON DATABASE perfume_crm_test FROM PUBLIC;
GRANT CONNECT ON DATABASE perfume_crm_test TO crm_test;
CREATE SCHEMA IF NOT EXISTS crm_test_data;
REVOKE ALL ON SCHEMA crm_test_data FROM PUBLIC;
CREATE TABLE IF NOT EXISTS crm_test_data.orders (
 id uuid PRIMARY KEY,
 shop text NOT NULL CHECK (shop IN ('gagarin','by_minina')),
 at timestamptz NOT NULL DEFAULT now(),
 amount integer NOT NULL CHECK (amount=1500),
 state text NOT NULL DEFAULT 'new' CHECK (state IN ('new','confirmed','sent','done','cancelled'))
);
GRANT USAGE ON SCHEMA crm_test_data TO crm_test;
GRANT SELECT, INSERT, UPDATE ON crm_test_data.orders TO crm_test;
COMMIT;
SQL
install -d -m 0755 /opt/perfume-crm
install -d -m 0750 -o root -g crm_test /etc/perfume-crm-test
if [[ ! -s /etc/perfume-crm-test/token ]]; then
  umask 077
  python3 -c 'import secrets; print(secrets.token_hex(32))' > /etc/perfume-crm-test/token
fi
chown root:crm_test /etc/perfume-crm-test/token
chmod 0640 /etc/perfume-crm-test/token
cat > /opt/perfume-crm/test_api.py <<'PY'
import hmac
import json
import uuid
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path
import psycopg2

TOKEN = Path("/etc/perfume-crm-test/token").read_text().strip()
SHOPS = {"gagarin": "gagarin", "minina": "by_minina", "by_minina": "by_minina"}
STATES = {"new", "confirmed", "sent", "done", "cancelled"}

class Bad(Exception):
    def __init__(self, status, message):
        self.status, self.message = status, message

def uid(value):
    try:
        if not isinstance(value, str):
            raise ValueError()
        return str(uuid.UUID(value))
    except (ValueError, AttributeError):
        raise Bad(400, "Invalid order ID")

def dispatch(data):
    if not isinstance(data, dict):
        raise Bad(400, "Invalid request")
    action = data.get("action")
    shop = SHOPS.get(data.get("shop")) if isinstance(data.get("shop"), str) else None
    if not shop:
        raise Bad(400, "Unknown shop")
    if action == "config":
        return {"bot": False, "mail": False, "policy": "", "test": True}
    if action not in ("order", "dashboard", "state"):
        raise Bad(403, "Not enabled in test mode")
    # Reject real customer data and unknown fields. Only fixed synthetic product accepted.
    allowed = {
        "order": {"action","shop","id","items","amount","method","set"},
        "dashboard": {"action","shop"},
        "state": {"action","shop","id","state","previous"}
    }[action]
    if set(data) - allowed:
        raise Bad(400, "Only synthetic test requests are allowed")
    with psycopg2.connect(dbname="perfume_crm_test", connect_timeout=3) as conn:
        with conn.cursor() as cur:
            if action == "order":
                order_id = uid(data.get("id"))
                if (data.get("items") != [{"id":"test-perfume","qty":10}]
                    or type(data.get("amount")) is not int or data["amount"] != 1500
                    or data.get("method") != "pickup" or data.get("set") is not False):
                    raise Bad(400, "Only the fixed test order is allowed")
                cur.execute("INSERT INTO crm_test_data.orders (id,shop,amount) VALUES (%s,%s,1500) ON CONFLICT (id) DO NOTHING", (order_id,shop))
                cur.execute("SELECT shop FROM crm_test_data.orders WHERE id=%s", (order_id,))
                if cur.fetchone()[0] != shop:
                    raise Bad(409, "Order ID conflict")
                return {"id":order_id, "test":True}
            if action == "state":
                order_id = uid(data.get("id"))
                state, previous = data.get("state"), data.get("previous")
                if not isinstance(state,str) or not isinstance(previous,str) or state not in STATES or previous not in STATES:
                    raise Bad(400, "Invalid state")
                cur.execute("UPDATE crm_test_data.orders SET state=%s WHERE shop=%s AND id=%s AND state=%s", (state,shop,order_id,previous))
                if cur.rowcount != 1:
                    raise Bad(409, "Order not found or state changed")
                return {"id":order_id,"state":state,"test":True}
            cur.execute("SELECT id::text, at, amount, state FROM crm_test_data.orders WHERE shop=%s ORDER BY at DESC LIMIT 1000", (shop,))
            return {"people":[],"orders":[{"id":i,"at":int(at.timestamp()*1000),"amount":a,"state":s,"person":None,"detail":"TEST: 10 ml"} for i,at,a,s in cur.fetchall()],"jobs":[],"mail":False,"test":True}

class Handler(BaseHTTPRequestHandler):
    def log_message(self, fmt, *args):
        pass
    def reply(self, status, value):
        body=json.dumps(value, separators=(",",":")).encode()
        self.send_response(status)
        self.send_header("Content-Type","application/json")
        self.send_header("Cache-Control","no-store")
        self.send_header("Content-Length",str(len(body)))
        self.end_headers()
        self.wfile.write(body)
    def do_POST(self):
        if self.path != "/api":
            return self.reply(404, {"error":"Not found"})
        if not hmac.compare_digest(self.headers.get("Authorization","").encode(), ("Bearer "+TOKEN).encode()):
            return self.reply(401,{"error":"Unauthorized"})
        try:
            n=int(self.headers.get("Content-Length","0"))
            if not 0<n<=16384:
                raise Bad(400,"Invalid body size")
            self.connection.settimeout(5)
            data=json.loads(self.rfile.read(n))
            result=dispatch(data)
            self.reply(200,result)
        except Bad as e:
            self.reply(e.status,{"error":e.message})
        except (ValueError, TypeError, UnicodeError, TimeoutError):
            self.reply(400,{"error":"Invalid request"})
        except Exception:
            self.reply(500,{"error":"Internal error"})

HTTPServer(("127.0.0.1",8766),Handler).serve_forever()
PY
chmod 0644 /opt/perfume-crm/test_api.py
python3 -m py_compile /opt/perfume-crm/test_api.py
cat > /etc/systemd/system/perfume-crm-test-api.service <<'UNIT'
[Unit]
Description=Perfume CRM synthetic local order API
After=postgresql.service
Requires=postgresql.service
[Service]
User=crm_test
Group=crm_test
ExecStart=/usr/bin/python3 /opt/perfume-crm/test_api.py
Restart=on-failure
NoNewPrivileges=true
PrivateTmp=true
ProtectSystem=strict
ProtectHome=true
[Install]
WantedBy=multi-user.target
UNIT
systemctl daemon-reload
systemctl enable perfume-crm-test-api.service
systemctl restart perfume-crm-test-api.service
python3 - <<'PY'
import json, time, uuid
from pathlib import Path
from urllib.request import Request, urlopen
from urllib.error import HTTPError, URLError
token=Path("/etc/perfume-crm-test/token").read_text().strip()
def call(action,shop="gagarin",expected=200,auth=True,**extra):
    request=Request("http://127.0.0.1:8766/api",data=json.dumps(dict(action=action,shop=shop,**extra)).encode(),headers={"Content-Type":"application/json",**({"Authorization":"Bearer "+token} if auth else {})})
    try:
        with urlopen(request,timeout=5) as r:
            status=r.status
            body=json.load(r)
    except HTTPError as e:
        status=e.code
        body=json.load(e)
    assert status==expected,(action,status,body)
    return body
for _ in range(20):
    try:
        call("config")
        break
    except URLError:
        time.sleep(0.5)
else:
    raise RuntimeError("API did not start")
call("dashboard",auth=False,expected=401)
ids={shop:str(uuid.uuid4()) for shop in ("gagarin","minina")}
for shop,i in ids.items():
    payload=dict(id=i,items=[{"id":"test-perfume","qty":10}],amount=1500,method="pickup",set=False)
    call("order",shop,**payload)
    call("order",shop,**payload)
    call("order",shop,expected=400,**dict(payload,phone="synthetic-rejected"))
    call("state",shop,id=i,state="confirmed",previous="new")
    call("state",shop,id=i,state="done",previous="confirmed")
    call("state",shop,id=i,state="done",previous="new",expected=409)
for shop,i in ids.items():
    orders=call("dashboard",shop)["orders"]
    assert sum(o["id"]==i and o["state"]=="done" for o in orders)==1
    assert not any(o["id"] in ids.values() and o["id"]!=i for o in orders)
    print(shop+": ORDER / DUPLICATE / STATUS / ISOLATION OK")
call("campaign",expected=403)
print("CRM API TEST OK")
PY
echo "Local test only. Production database and live stores unchanged."

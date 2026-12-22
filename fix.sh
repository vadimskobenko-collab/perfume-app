#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
trap 'echo "ORDERS SETUP FAILED at line $LINENO" >&2' ERR
[[ $EUID -eq 0 ]] || exit 1
cd /
ufw status | grep -q '^Status: active'
pg_isready -q
[[ "$(runuser -u postgres -- psql -XAt -d postgres -c 'SHOW listen_addresses')" == localhost ]]
apt-get install -y --no-install-recommends python3-psycopg2
id crm_stage >/dev/null 2>&1 || useradd --system --no-create-home --shell /usr/sbin/nologin crm_stage
if [[ "$(runuser -u postgres -- psql -XAt -d postgres -c "SELECT count(*) FROM pg_roles WHERE rolname='crm_stage'")" == 0 ]]; then
 runuser -u postgres -- psql -X -v ON_ERROR_STOP=1 -c 'CREATE ROLE crm_stage LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION'
fi
if [[ "$(runuser -u postgres -- psql -XAt -d postgres -c "SELECT count(*) FROM pg_database WHERE datname='perfume_crm_stage'")" == 0 ]]; then
 runuser -u postgres -- createdb perfume_crm_stage
fi
runuser -u postgres -- psql -X -v ON_ERROR_STOP=1 -d perfume_crm_stage <<'SQL'
BEGIN;
REVOKE ALL ON DATABASE perfume_crm_stage FROM PUBLIC;
GRANT CONNECT ON DATABASE perfume_crm_stage TO crm_stage;
CREATE SCHEMA IF NOT EXISTS stage;
REVOKE ALL ON SCHEMA stage FROM PUBLIC;
CREATE TABLE IF NOT EXISTS stage.orders (
 id uuid PRIMARY KEY,
 shop text NOT NULL CHECK (shop IN ('gagarin','by_minina')),
 at timestamptz NOT NULL DEFAULT now(),
 amount integer NOT NULL CHECK(amount>0),
 detail text NOT NULL,
 payload jsonb NOT NULL,
 state text NOT NULL DEFAULT 'new' CHECK(state IN ('new','confirmed','sent','done','cancelled'))
);
GRANT USAGE ON SCHEMA stage TO crm_stage;
GRANT SELECT,INSERT,UPDATE ON stage.orders TO crm_stage;
COMMIT;
SQL
install -d -m 0755 /opt/perfume-crm-stage
install -d -m 0750 -o root -g crm_stage /etc/perfume-crm-stage
if [[ ! -s /etc/perfume-crm-stage/token ]]; then
 (umask 077; python3 -c 'import secrets; print(secrets.token_hex(32))' > /etc/perfume-crm-stage/token)
fi
chown root:crm_stage /etc/perfume-crm-stage/token
chmod 0640 /etc/perfume-crm-stage/token
cat > /opt/perfume-crm-stage/auth.py <<'PYAUTH'
"""Server-side identity validation. No real credentials or customer data.
Run python3 auth.py for synthetic tests. Not wired to public API yet.
"""
import hashlib
import hmac
import json
import re
import time
from urllib.parse import parse_qsl, urlencode
from urllib.request import Request, build_opener, HTTPRedirectHandler
from urllib.error import HTTPError, URLError

SUPABASE_URL = "https://lsfvqgbcgykyyrdbgdtn.supabase.co"
ADMIN_ID = "790e859f-04ee-414c-8743-f32fa3c7f532"
# Public key already shipped in the storefront; never use service-role here.
PUBLISHABLE_KEY = "sb_publishable_S5pCoXPFy-du30YsyJljHA_AnrGP1cO"

class AuthError(Exception):
    pass

class NoRedirect(HTTPRedirectHandler):
    def redirect_request(self, *args, **kwargs):
        return None

def lookup_user(token):
    request = Request(SUPABASE_URL + "/auth/v1/user", headers={
        "apikey": PUBLISHABLE_KEY,
        "Authorization": "Bearer " + token,
        "Accept": "application/json",
    })
    try:
        with build_opener(NoRedirect()).open(request, timeout=5) as response:
            return json.loads(response.read(65536))
    except (HTTPError, URLError, OSError, ValueError):
        raise AuthError("Authentication unavailable or invalid") from None

def require_admin(header, *, lookup=lookup_user):
    if not isinstance(header, str):
        raise AuthError("Missing credentials")
    match = re.fullmatch(r"Bearer ([A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+)", header)
    if not match or len(header) > 8192:
        raise AuthError("Invalid credentials")
    try:
        user = lookup(match[1])
    except Exception:
        raise AuthError("Authentication unavailable or invalid") from None
    if not isinstance(user, dict) or user.get("id") != ADMIN_ID or user.get("role") != "authenticated":
        raise AuthError("Admin access required")
    return ADMIN_ID

def telegram_user(init_data, bot_token, *, now=None, max_age=900):
    if not isinstance(init_data, str) or not 1 <= len(init_data) <= 16384:
        raise AuthError("Invalid Telegram data")
    if not isinstance(bot_token, str) or not bot_token:
        raise AuthError("Bot is not configured")
    try:
        pairs = parse_qsl(init_data, keep_blank_values=True, strict_parsing=True, max_num_fields=40, errors="strict")
        fields = dict(pairs)
        if len(pairs) != len(fields):
            raise AuthError("Duplicate Telegram field")
        actual = fields.pop("hash", "")
        if not re.fullmatch(r"[a-fA-F0-9]{64}", actual):
            raise AuthError("Invalid Telegram hash")
        check = "\n".join(f"{key}={value}" for key, value in sorted(fields.items()))
        secret = hmac.new(b"WebAppData", bot_token.encode(), hashlib.sha256).digest()
        expected = hmac.new(secret, check.encode(), hashlib.sha256).hexdigest()
        if not hmac.compare_digest(expected, actual.lower()):
            raise AuthError("Invalid Telegram signature")
        age = (time.time() if now is None else now) - int(fields["auth_date"])
        if age < -30 or age > max_age:
            raise AuthError("Telegram session expired")
        user = json.loads(fields["user"])
        if not isinstance(user, dict) or type(user.get("id")) is not int or not 0 < user["id"] < 2**63:
            raise AuthError("Invalid Telegram identity")
        return user["id"]
    except (KeyError, ValueError, UnicodeError, TypeError):
        raise AuthError("Invalid Telegram data") from None

if __name__ == "__main__":
    def reject(fn):
        try:
            fn()
        except AuthError:
            return
        raise AssertionError("Invalid credential was accepted")

    assert require_admin("Bearer aaa.bbb.ccc", lookup=lambda _: {"id":ADMIN_ID,"role":"authenticated"}) == ADMIN_ID
    reject(lambda: require_admin("Bearer aaa.bbb.ccc", lookup=lambda _: {"id":"another","role":"authenticated"}))
    reject(lambda: require_admin("Bearer aaa.bbb.ccc", lookup=lambda _: {"id":ADMIN_ID,"role":"anon"}))
    reject(lambda: require_admin(""))
    reject(lambda: require_admin("Bearer aaa.bbb.ccc", lookup=lambda _: None))
    print("Admin: allowlist / wrong user / anonymous / missing / invalid OK")

    fake_token = "test-token-not-a-real-bot"
    stamp = 1800000000
    fields = {"auth_date":str(stamp),"user":json.dumps({"id":12345},separators=(",",":"))}
    message = "\n".join(f"{k}={v}" for k,v in sorted(fields.items()))
    key = hmac.new(b"WebAppData",fake_token.encode(),hashlib.sha256).digest()
    fields["hash"] = hmac.new(key,message.encode(),hashlib.sha256).hexdigest()
    signed = urlencode(fields)
    assert telegram_user(signed,fake_token,now=stamp)==12345
    reject(lambda: telegram_user(signed,"different-bot",now=stamp))
    reject(lambda: telegram_user(signed.replace("12345","54321"),fake_token,now=stamp))
    reject(lambda: telegram_user(signed,fake_token,now=stamp+901))
    reject(lambda: telegram_user(signed,fake_token,now=stamp-31))
    reject(lambda: telegram_user(signed+"&auth_date=1",fake_token,now=stamp))
    print("Telegram: signed / wrong bot / modified / expired / future / duplicate OK")
    print("CRM AUTH UNIT TEST OK (synthetic only)")
PYAUTH
cat > /opt/perfume-crm-stage/orders.py <<'PYORDERS'
"""Order service: local staging only. No real identities or tokens."""
import hmac
import json
import re
import uuid
import traceback
from decimal import Decimal
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path
from urllib.parse import unquote
import psycopg2
from psycopg2.extras import Json
from auth import require_admin, AuthError

SHOPS={"gagarin":"gagarin","minina":"by_minina","by_minina":"by_minina"}
STATES={"new","confirmed","sent","done","cancelled"}
TEST_CATALOG={
    "normal":{"name":"TEST normal","price_per_ml":150,"category":"Perfume"},
    "sale":{"name":"TEST sale","price_per_ml":150,"category":"Perfume","description":"<!--PERFUME_FILTER_META_V1:%7B%22sale%22%3Atrue%7D-->"},
    "pack":{"name":"TEST packaging","price_per_ml":250,"category":"Подарочная упаковка"},
}
TOKEN=Path("/etc/perfume-crm-stage/token").read_text().strip()

class Bad(Exception):
    def __init__(self,status,message):
        self.status,self.message=status,message

def order_id(value):
    try:
        if not isinstance(value,str):
            raise ValueError()
        return str(uuid.UUID(value))
    except ValueError:
        raise Bad(400,"Invalid order ID")

def sale_flag(p):
    m=re.search(r"<!--PERFUME_FILTER_META_V1:([^>]*)-->\s*$",p.get("description") or "")
    if not m:
        return False
    try:
        meta=json.loads(unquote(m[1]))
        return isinstance(meta,dict) and meta.get("sale") is True
    except (ValueError,TypeError):
        return False

def quote(data,catalog):
    if type(data.get("set")) is not bool or data.get("method") not in ("pickup","ozon"):
        raise Bad(400,"Invalid order")
    items=data.get("items")
    if not isinstance(items,list) or not 1<=len(items)<=100:
        raise Bad(400,"Invalid items")
    lines=[]
    for item in items:
        if not isinstance(item,dict) or set(item)!={"id","qty"}:
            raise Bad(400,"Invalid item")
        if type(item["id"]) not in (str,int) or type(item["qty"]) is not int or not 1<=item["qty"]<=1000:
            raise Bad(400,"Invalid quantity")
        p=catalog.get(str(item["id"]))
        if p is None:
            raise Bad(400,"Unknown product")
        pack=(p.get("category") or "").strip().casefold()=="подарочная упаковка"
        price=Decimal(str(p["price_per_ml"]))
        if not price.is_finite() or price<0:
            raise Bad(400,"Invalid catalog price")
        lines.append((str(item["id"]),item["qty"],p["name"],pack,price,sale_flag(p) and not pack))
    volume=sum(q for _,q,_,pack,_,_ in lines if not pack)
    if data["set"]:
        if len(lines)!=3 or any(q!=10 or pack for _,q,_,pack,_,_ in lines):
            raise Bad(400,"Invalid gift set")
        if data.get("box") not in ("Красный","Чёрный","Болотный") or data.get("bottle") not in ("Белый","Чёрный","Серебро"):
            raise Bad(400,"Invalid gift set colors")
        total=Decimal(4900)
    else:
        if len({i for i,*_ in lines})!=len(lines):
            raise Bad(400,"Duplicate product")
        total=sum((q*(Decimal(100) if sale or (volume>=100 and not pack and price==150) else price) for _,q,_,pack,price,sale in lines), Decimal(0))
    amount=data.get("amount")
    if type(amount) not in (int,float) or not Decimal(str(amount)).is_finite() or Decimal(str(amount))!=total:
        raise Bad(409,"Catalog price mismatch")
    if total!=total.to_integral_value() or not 0<total<=10000000:
        raise Bad(400,"Invalid total")
    detail=", ".join(f"{name}: {q} {'pcs' if pack else 'ml'}" for _,q,name,pack,_,_ in lines)
    if data["set"]:
        detail+="; set: "+data["box"]+"/"+data["bottle"]
    return int(total),detail

def dispatch(data):
    if not isinstance(data,dict):
        raise Bad(400,"Invalid request")
    action=data.get("action")
    shop=SHOPS.get(data.get("shop")) if isinstance(data.get("shop"),str) else None
    if not shop:
        raise Bad(400,"Unknown store")
    if action=="config":
        return {"bot":False,"mail":False,"policy":"","test":True}
    allowed={
        "order":{"action","shop","id","items","amount","method","set","box","bottle"},
        "dashboard":{"action","shop"},
        "state":{"action","shop","id","state","previous"}
    }
    if not isinstance(action,str) or action not in allowed:
        raise Bad(403,"Disabled in staging")
    if set(data)-allowed[action]:
        raise Bad(400,"Personal data or unknown fields rejected")
    with psycopg2.connect(dbname="perfume_crm_stage",connect_timeout=3) as conn:
        with conn.cursor() as cur:
            if action=="order":
                oid=order_id(data.get("id"))
                amount,detail=quote(data,TEST_CATALOG)
                payload={k:data[k] for k in ("items","method","set","box","bottle") if k in data}
                cur.execute("INSERT INTO stage.orders(id,shop,amount,detail,payload) VALUES(%s,%s,%s,%s,%s) ON CONFLICT(id) DO NOTHING",(oid,shop,amount,detail,Json(payload)))
                cur.execute("SELECT shop,amount,payload FROM stage.orders WHERE id=%s",(oid,))
                old=cur.fetchone()
                if old!=(shop,amount,payload):
                    raise Bad(409,"Conflicting order ID")
                return {"id":oid,"test":True}
            if action=="state":
                oid=order_id(data.get("id"))
                state,previous=data.get("state"),data.get("previous")
                if not isinstance(state,str) or not isinstance(previous,str) or state not in STATES or previous not in STATES:
                    raise Bad(400,"Invalid state")
                cur.execute("UPDATE stage.orders SET state=%s WHERE shop=%s AND id=%s AND state=%s",(state,shop,oid,previous))
                if cur.rowcount!=1:
                    raise Bad(409,"Order not found or changed")
                return {"id":oid,"state":state,"test":True}
            cur.execute("SELECT id::text,at,amount,detail,state FROM stage.orders WHERE shop=%s ORDER BY at DESC LIMIT 1000",(shop,))
            return {"people":[],"orders":[{"id":i,"at":int(at.timestamp()*1000),"amount":a,"detail":d,"state":s,"person":None} for i,at,a,d,s in cur.fetchall()],"jobs":[],"mail":False,"test":True}

class Handler(BaseHTTPRequestHandler):
    def log_message(self,*args):
        pass
    def reply(self,status,result):
        body=json.dumps(result).encode()
        self.send_response(status)
        self.send_header("Content-Type","application/json")
        self.send_header("Cache-Control","no-store")
        self.send_header("Content-Length",str(len(body)))
        self.end_headers()
        self.wfile.write(body)
    def do_POST(self):
        if self.path!="/api":
            return self.reply(404,{"error":"Not found"})
        if not hmac.compare_digest(self.headers.get("Authorization","").encode(),("Bearer "+TOKEN).encode()):
            return self.reply(401,{"error":"Unauthorized"})
        try:
            self.connection.settimeout(5)
            n=int(self.headers.get("Content-Length","0"))
            if not 0<n<=32768:
                raise Bad(400,"Invalid size")
            result=dispatch(json.loads(self.rfile.read(n)))
            self.reply(200,result)
        except Bad as e:
            self.reply(e.status,{"error":e.message})
        except (ValueError,TypeError,UnicodeError,TimeoutError):
            self.reply(400,{"error":"Invalid request"})
        except Exception:
            traceback.print_exc()
            self.reply(500,{"error":"Internal error"})

if __name__=="__main__":
    HTTPServer(("127.0.0.1",8767),Handler).serve_forever()
PYORDERS
chmod 0644 /opt/perfume-crm-stage/*.py
python3 -m py_compile /opt/perfume-crm-stage/*.py
python3 /opt/perfume-crm-stage/auth.py
python3 - <<'PYPRICE'
import sys
sys.path.insert(0,"/opt/perfume-crm-stage")
from orders import quote, TEST_CATALOG
for product, qty, expected in [("normal",90,13500),("normal",100,10000),("sale",10,1000),("pack",1,250)]:
    assert quote({"set":False,"method":"pickup","items":[{"id":product,"qty":qty}],"amount":expected}, TEST_CATALOG)[0] == expected
print("Price calculation regression tests OK")
PYPRICE
cat > /etc/systemd/system/perfume-crm-stage.service <<'UNIT'
[Unit]
Description=Perfume CRM order staging
After=postgresql.service
Requires=postgresql.service
[Service]
User=crm_stage
Group=crm_stage
ExecStart=/usr/bin/python3 /opt/perfume-crm-stage/orders.py
Restart=on-failure
NoNewPrivileges=true
PrivateTmp=true
ProtectSystem=strict
ProtectHome=true
[Install]
WantedBy=multi-user.target
UNIT
systemctl daemon-reload
systemctl enable perfume-crm-stage.service
systemctl restart perfume-crm-stage.service
python3 - <<'PY'
import json,time,uuid
from pathlib import Path
from urllib.request import Request,urlopen
from urllib.error import HTTPError,URLError
token=Path("/etc/perfume-crm-stage/token").read_text().strip()
def call(action,shop="gagarin",expected=200,auth=True,**extra):
    r=Request("http://127.0.0.1:8767/api",data=json.dumps(dict(action=action,shop=shop,**extra)).encode(),headers={"Content-Type":"application/json",**({"Authorization":"Bearer "+token} if auth else {})})
    try:
        with urlopen(r,timeout=5) as res:
            status,body=res.status,json.load(res)
    except HTTPError as e:
        status,body=e.code,json.load(e)
    assert status==expected,(action,status,body)
    return body
for _ in range(20):
    try:
        call("config")
        break
    except URLError:
        time.sleep(.5)
else:
    raise RuntimeError("Stage API did not start")
call("dashboard",auth=False,expected=401)
ids={}
for shop in ("gagarin","minina"):
    cases=[
        ([{"id":"normal","qty":90}],13500,{}),
        ([{"id":"normal","qty":100}],10000,{}),
        ([{"id":"normal","qty":90},{"id":"sale","qty":10},{"id":"pack","qty":1}],10250,{}),
        ([{"id":"normal","qty":10},{"id":"normal","qty":10},{"id":"sale","qty":10}],4900,{"set":True,"box":"Красный","bottle":"Белый"})
    ]
    ids[shop]=[]
    for items,amount,extra in cases:
        oid=str(uuid.uuid4())
        ids[shop].append(oid)
        p=dict(id=oid,items=items,amount=amount,method="pickup",set=False)
        p.update(extra)
        call("order",shop,**p)
        call("order",shop,**p)
        call("order",shop,expected=409,**dict(p,amount=1))
        call("order",shop,expected=400,**dict(p,phone="reject"))
        call("state",shop,id=oid,state="done",previous="new")
        call("state",shop,id=oid,state="sent",previous="new",expected=409)
for shop,own in ids.items():
    orders=call("dashboard",shop)["orders"]
    assert sum(o["id"] in own and o["state"]=="done" for o in orders)==4
    other=set(i for s,values in ids.items() if s!=shop for i in values)
    assert not any(o["id"] in other for o in orders)
    print(shop+": pricing / gift set / duplicate / status / isolation OK")
call("campaign",expected=403)
print("CRM ORDERS STAGE OK")
PY
echo "Local only. No real data. No changes to Nginx or storefronts."

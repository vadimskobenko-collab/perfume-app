#!/bin/bash
# Install and activate shared live-catalog order CRM. Contacts and mailing remain disabled.
set -Eeuo pipefail
export LC_ALL=C.UTF-8
trap 'echo "FINAL INSTALL FAILED at line $LINENO" >&2' ERR
[[ $EUID -eq 0 ]] || { echo "Run as root"; exit 1; }
cd /
ufw status | grep -q '^Status: active'
ufw status | grep -Eq '^22/tcp[[:space:]]+DENY' || { echo 'SSH firewall deny rule missing'; exit 1; }
pg_isready -q
[[ "$(runuser -u postgres -- psql -XAt -d postgres -c 'SHOW listen_addresses')" == localhost ]]
systemctl is-active --quiet nginx
apt-get install -y --no-install-recommends python3-psycopg2
id crm_orders >/dev/null 2>&1 || useradd --system --no-create-home --shell /usr/sbin/nologin crm_orders
if [[ "$(runuser -u postgres -- psql -XAt -d postgres -c "SELECT count(*) FROM pg_roles WHERE rolname='crm_orders'")" == 0 ]]; then
 runuser -u postgres -- psql -X -v ON_ERROR_STOP=1 -c 'CREATE ROLE crm_orders LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION'
fi
install -d -m 0700 /var/backups/perfume-crm
(umask 077; runuser -u postgres -- pg_dump -Fc perfume_crm > "/var/backups/perfume-crm/pre-final-$(date -u +%Y%m%dT%H%M%SZ).dump")
runuser -u postgres -- psql -X -v ON_ERROR_STOP=1 -d perfume_crm <<'SQL'
BEGIN;
GRANT CONNECT ON DATABASE perfume_crm TO crm_orders;
GRANT USAGE ON SCHEMA crm TO crm_orders;
CREATE TABLE IF NOT EXISTS crm.orders (
 id uuid PRIMARY KEY,
 shop text NOT NULL CHECK (shop IN ('gagarin','by_minina')),
 at timestamptz NOT NULL DEFAULT now(),
 amount numeric(12,2) NOT NULL CHECK(amount>0),
 detail text NOT NULL,
 payload jsonb NOT NULL,
 state text NOT NULL DEFAULT 'new' CHECK(state IN ('new','confirmed','sent','done','cancelled'))
);
ALTER TABLE crm.orders ALTER COLUMN amount TYPE numeric(12,2);
CREATE INDEX IF NOT EXISTS orders_shop_at ON crm.orders(shop,at DESC);
REVOKE ALL ON crm.orders FROM PUBLIC;
GRANT SELECT,INSERT,UPDATE ON crm.orders TO crm_orders;
COMMIT;
SQL
install -d -m 0755 /opt/perfume-crm-orders
cat > /opt/perfume-crm-orders/auth.py <<'PYAUTH'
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
cat > /opt/perfume-crm-orders/catalog.py <<'PYCATALOG'
"""Read active products from the shared public Supabase catalog.

No customer information, authentication tokens or service-role credentials are sent.
This module is intended for the server-side order pricing layer.
"""
import json
from urllib.parse import urlencode
from urllib.request import Request, build_opener
from auth import SUPABASE_URL, PUBLISHABLE_KEY, NoRedirect

def fetch_catalog():
    rows = {}
    page_size = 100
    opener = build_opener(NoRedirect())
    offset = 0
    while offset < 10000:
        query = urlencode({
            "select": "id,name,category,description,price_per_ml,is_active",
            "is_active": "eq.true",
            "order": "id.asc",
            "limit": page_size,
            "offset": offset,
        })
        request = Request(SUPABASE_URL + "/rest/v1/products?" + query,
                          headers={"apikey": PUBLISHABLE_KEY, "Accept": "application/json"})
        with opener.open(request, timeout=15) as response:
            raw = response.read(4000001)
        if len(raw) > 4000000:
            raise RuntimeError("Catalog response is too large")
        page = json.loads(raw)
        if not isinstance(page, list) or len(page) > page_size:
            raise RuntimeError("Unexpected catalog response")
        for p in page:
            if not isinstance(p, dict) or p.get("is_active") is not True:
                raise RuntimeError("Unexpected product record")
            if type(p.get("id")) not in (int, str) or not isinstance(p.get("name"), str):
                raise RuntimeError("Invalid product identifier")
            key = str(p["id"])
            if key in rows:
                raise RuntimeError("Catalog changed during pagination; retry")
            rows[key] = p
        if not page:
            if not rows:
                raise RuntimeError("No active products found")
            return rows
        offset += len(page)
    raise RuntimeError("Catalog limit exceeded")
PYCATALOG
cat > /opt/perfume-crm-orders/orders.py <<'PYORDERS'
"""Live-catalog CRM orders; personal data and messaging intentionally disabled."""
import json
import re
import uuid
import logging
from decimal import Decimal
from http.server import BaseHTTPRequestHandler, HTTPServer
from urllib.parse import unquote
from contextlib import closing
import psycopg2
from psycopg2.extras import Json
from auth import require_admin, AuthError
from catalog import fetch_catalog

SHOPS={"gagarin":"gagarin","minina":"by_minina","by_minina":"by_minina"}
STATES={"new","confirmed","sent","done","cancelled"}
ORIGIN="https://vadimskobenko-collab.github.io"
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
    if total!=total.quantize(Decimal("0.01")) or not 0<total<=10000000:
        raise Bad(400,"Invalid total")
    detail=", ".join(f"{name}: {q} {'pcs' if pack else 'ml'}" for _,q,name,pack,_,_ in lines)
    if data["set"]:
        detail+="; set: "+data["box"]+"/"+data["bottle"]
    return total,detail

def dispatch(data,header):
    if not isinstance(data,dict):
        raise Bad(400,"Invalid request")
    action=data.get("action")
    shop=SHOPS.get(data.get("shop")) if isinstance(data.get("shop"),str) else None
    if not shop:
        raise Bad(400,"Unknown store")
    if action=="config":
        if set(data)!={"action","shop"}:
            raise Bad(400,"Invalid configuration request")
        return {"bot":False,"mail":False,"policy":"","orders":True,"contacts":False}
    if action in ("dashboard","state"):
        try:
            require_admin(header)
        except AuthError:
            raise Bad(401,"Unauthorized") from None
    allowed={
        "order":{"action","shop","id","items","amount","method","set","box","bottle"},
        "dashboard":{"action","shop"},
        "state":{"action","shop","id","state","previous"}
    }
    if not isinstance(action,str) or action not in allowed:
        raise Bad(403,"Action disabled")
    if set(data)-allowed[action]:
        raise Bad(400,"Personal data or unknown fields rejected")
    if action=="order":
        oid=order_id(data.get("id"))
        try:
            products=fetch_catalog()
        except Exception:
            raise Bad(503,"Catalog unavailable") from None
        amount,detail=quote(data,products)
        payload={k:data[k] for k in ("items","method","set","box","bottle") if k in data}
        with closing(psycopg2.connect(dbname="perfume_crm",connect_timeout=3)) as conn:
            with conn,conn.cursor() as cur:
                cur.execute("INSERT INTO crm.orders(id,shop,amount,detail,payload) VALUES(%s,%s,%s,%s,%s) ON CONFLICT(id) DO NOTHING",(oid,shop,amount,detail,Json(payload)))
                cur.execute("SELECT shop,amount,payload FROM crm.orders WHERE id=%s",(oid,))
                if cur.fetchone()!=(shop,amount,payload):
                    raise Bad(409,"Conflicting order ID")
        return {"id":oid,"state":"new"}
    with closing(psycopg2.connect(dbname="perfume_crm",connect_timeout=3)) as conn:
        with conn,conn.cursor() as cur:
            if action=="state":
                oid=order_id(data.get("id"))
                state,previous=data.get("state"),data.get("previous")
                if not isinstance(state,str) or not isinstance(previous,str) or state not in STATES or previous not in STATES:
                    raise Bad(400,"Invalid state")
                cur.execute("UPDATE crm.orders SET state=%s WHERE shop=%s AND id=%s AND state=%s",(state,shop,oid,previous))
                if cur.rowcount!=1:
                    raise Bad(409,"Order not found or changed")
                return {"id":oid,"state":state}
            cur.execute("SELECT id::text,at,amount,detail,state FROM crm.orders WHERE shop=%s ORDER BY at DESC LIMIT 1000",(shop,))
            return {"people":[],"orders":[{"id":i,"at":int(at.timestamp()*1000),"amount":float(a),"detail":d,"state":s,"person":None} for i,at,a,d,s in cur.fetchall()],"jobs":[],"mail":False}

class Handler(BaseHTTPRequestHandler):
    def log_message(self,*args):
        pass
    def reply(self,status,result=None):
        body=json.dumps(result,ensure_ascii=False).encode() if result is not None else b""
        self.send_response(status)
        if self.headers.get("Origin")==ORIGIN:
            self.send_header("Access-Control-Allow-Origin",ORIGIN)
            self.send_header("Vary","Origin")
            self.send_header("Access-Control-Allow-Methods","POST, OPTIONS")
            self.send_header("Access-Control-Allow-Headers","Content-Type, Authorization")
        self.send_header("Content-Type","application/json; charset=utf-8")
        self.send_header("Cache-Control","no-store")
        self.send_header("Content-Length",str(len(body)))
        self.end_headers()
        if body:
            self.wfile.write(body)
    def do_OPTIONS(self):
        if self.path!="/api" or self.headers.get("Origin")!=ORIGIN:
            return self.reply(403,{"error":"Forbidden"})
        self.reply(204)
    def do_GET(self):
        if self.path=="/health":
            return self.reply(200,{"status":"ok","orders":True,"contacts":False})
        self.reply(404,{"error":"Not found"})
    def do_POST(self):
        if self.path!="/api":
            return self.reply(404,{"error":"Not found"})
        origin=self.headers.get("Origin")
        if origin!=ORIGIN:
            return self.reply(403,{"error":"Forbidden"})
        if self.headers.get_content_type()!="application/json":
            return self.reply(415,{"error":"JSON required"})
        try:
            self.connection.settimeout(8)
            n=int(self.headers.get("Content-Length","0"))
            if not 0<n<=32768:
                raise Bad(400,"Invalid size")
            result=dispatch(json.loads(self.rfile.read(n)),self.headers.get("Authorization",""))
            self.reply(200,result)
        except Bad as e:
            self.reply(e.status,{"error":e.message})
        except (ValueError,TypeError,UnicodeError,TimeoutError):
            self.reply(400,{"error":"Invalid request"})
        except Exception:
            logging.error("CRM request failed")
            self.reply(500,{"error":"Internal error"})

if __name__=="__main__":
    HTTPServer(("127.0.0.1",8768),Handler).serve_forever()
PYORDERS
chmod 0644 /opt/perfume-crm-orders/*.py
python3 -m py_compile /opt/perfume-crm-orders/*.py
# Fail closed if the catalog is unavailable. No real orders created by the installer.
runuser -u crm_orders -- python3 -c 'import sys; sys.path.insert(0,"/opt/perfume-crm-orders"); from catalog import fetch_catalog; print("Live catalog:",len(fetch_catalog()),"active products")'
cat > /etc/systemd/system/perfume-crm-orders.service <<'UNIT'
[Unit]
Description=Perfume CRM live catalog order service
After=postgresql.service network-online.target
Requires=postgresql.service
Wants=network-online.target
[Service]
User=crm_orders
Group=crm_orders
ExecStart=/usr/bin/python3 /opt/perfume-crm-orders/orders.py
Restart=on-failure
NoNewPrivileges=true
PrivateTmp=true
ProtectSystem=strict
ProtectHome=true
[Install]
WantedBy=multi-user.target
UNIT
systemctl daemon-reload
systemctl enable perfume-crm-orders.service
systemctl restart perfume-crm-orders.service
curl --noproxy '*' -fsS --retry 5 --retry-connrefused --retry-delay 1 --max-time 10 http://127.0.0.1:8768/health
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
if ! curl --noproxy '*' -fsS --max-time 10 --resolve "$domain:443:127.0.0.1" -H 'Origin: https://vadimskobenko-collab.github.io' -H 'Content-Type: application/json' --data '{"action":"config","shop":"gagarin"}' "$url" | python3 -c 'import json,sys; assert json.load(sys.stdin)["orders"] is True'; then rollback; exit 1; fi
code=$(curl --noproxy '*' -sS --max-time 10 --resolve "$domain:443:127.0.0.1" -o /dev/null -w '%{http_code}' -H 'Origin: https://vadimskobenko-collab.github.io' -H 'Content-Type: application/json' --data '{"action":"dashboard","shop":"gagarin"}' "$url")
if [[ "$code" != 401 ]]; then rollback; echo "Admin authorization check failed"; exit 1; fi
systemctl enable --now perfume-crm-backup.timer certbot.timer
echo "CRM CONNECTED OK"
echo "Orders: $url"
echo "Contacts and mailing disabled; orders are unconfirmed requests until manually verified in Telegram."

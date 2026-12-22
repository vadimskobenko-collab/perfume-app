#!/bin/bash
# Shared CRM installation with verified Telegram identities and opt-in mailing.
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
[[ -s /etc/letsencrypt/live/perfume-crm.duckdns.org/fullchain.pem ]]
install -d -m 0750 /etc/perfume-crm
# Collect secrets from the local terminal, never from chat or GitHub.
python3 - <<'PYCONFIG'
import getpass,json,os,re,sys,html,tempfile
from urllib.request import urlopen
from urllib.error import URLError
from pathlib import Path
path=Path("/etc/perfume-crm/config.json")
def prompt(label):
    with open("/dev/tty","w") as tty_out, open("/dev/tty","r") as tty_in:
        tty_out.write(label);tty_out.flush()
        value=tty_in.readline()
        if not value: sys.exit("Terminal closed")
        return value.rstrip("\r\n")
if path.exists():
    print("Existing CRM configuration found.")
    with open(path) as f: cfg=json.load(f)
else:
    cfg={"bots":{}}
    for shop,name in [("gagarin","Gagarin_Parfum_bot"),("by_minina","by_Minina_bot")]:
        while True:
            token=getpass.getpass("BotFather token for @"+name+": ")
            if not re.fullmatch(r"[0-9]{5,16}:[A-Za-z0-9_-]{20,100}",token):
                print("Invalid token format. Try again."); continue
            try:
                with urlopen("https://api.telegram.org/bot"+token+"/getMe",timeout=15) as res:
                    bot=json.load(res)
                if not bot.get("ok") or bot["result"]["username"].lower()!=name.lower():
                    print("This is not the expected bot. Try again.");continue
            except Exception:
                print("Telegram could not verify the token. Check it and server connectivity.");continue
            cfg["bots"][shop]=token
            print("@"+name+" verified.")
            break
    def ask(label,maxlen):
        while True:
            v=prompt(label).strip()
            if 1<=len(v)<=maxlen and all(ord(c)>=32 for c in v): return v
    cfg["operator"]=ask("Legal name of operator / IP / company: ",240)
    while True:
        email=ask("Public privacy contact email: ",160)
        if re.fullmatch(r"[^@\s]+@[^@\s]+\.[^@\s]+",email):
            cfg["email"]=email;break
        print("Enter an email address.")
    print("Public notice: "+cfg["operator"]+"; privacy contact: "+cfg["email"])
    print("The notice describes Telegram ID, optional name/phone/gender, order history and separate opt-in messages.")
    print("It is a generated basic notice, not a legal review. Confirm only if the details and purposes are correct.")
    if prompt("Approve publication and activation (yes): ").strip().lower()!="yes":
        sys.exit("Not approved; no customer collection enabled.")
    cfg["policy_version"]="v1"
    fd,tmp=tempfile.mkstemp(dir=str(path.parent))
    with os.fdopen(fd,"w") as f: json.dump(cfg,f,ensure_ascii=False)
    os.chmod(tmp,0o600);os.replace(tmp,path)
PYCONFIG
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
CREATE TABLE IF NOT EXISTS crm.store_people (
 shop text NOT NULL CHECK(shop IN ('gagarin','by_minina')),
 telegram_id bigint NOT NULL CHECK(telegram_id>0),
 name text NOT NULL DEFAULT '',
 username text NOT NULL DEFAULT '',
 phone text NOT NULL DEFAULT '',
 gender text NOT NULL DEFAULT '',
 seen timestamptz NOT NULL DEFAULT now(),
 contact_consent_at timestamptz,
 subscription_consent_at timestamptz,
 sub boolean NOT NULL DEFAULT false,
 unsub_token text UNIQUE,
 policy_version text NOT NULL,
 PRIMARY KEY(shop,telegram_id)
);
ALTER TABLE crm.orders ADD COLUMN IF NOT EXISTS person bigint;
CREATE TABLE IF NOT EXISTS crm.campaigns (
 id uuid PRIMARY KEY,
 shop text NOT NULL CHECK(shop IN ('gagarin','by_minina')),
 at timestamptz NOT NULL DEFAULT now(),
 body text NOT NULL,
 photo bytea,
 mime text,
 audience text NOT NULL,
 n integer NOT NULL,
 state text NOT NULL DEFAULT 'waiting'
);
CREATE TABLE IF NOT EXISTS crm.deliveries (
 campaign uuid NOT NULL REFERENCES crm.campaigns(id) ON DELETE CASCADE,
 telegram_id bigint NOT NULL,
 state text NOT NULL DEFAULT 'waiting',
 PRIMARY KEY(campaign,telegram_id)
);
CREATE INDEX IF NOT EXISTS crm_delivery_state ON crm.deliveries(state);
REVOKE ALL ON crm.store_people,crm.campaigns,crm.deliveries FROM PUBLIC;
GRANT SELECT,INSERT,UPDATE ON crm.store_people,crm.campaigns,crm.deliveries TO crm_orders;
COMMIT;
SQL
chown root:crm_orders /etc/perfume-crm /etc/perfume-crm/config.json
chmod 0750 /etc/perfume-crm
chmod 0640 /etc/perfume-crm/config.json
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
cat > /opt/perfume-crm-orders/contacts.py <<'PYCONTACTS'
"""Consent, bot validation and opt-in mailing."""
import base64, html, json, re, secrets, time, uuid
from pathlib import Path
from urllib.parse import parse_qsl, urlencode
from urllib.request import Request, build_opener
from urllib.error import HTTPError, URLError
from auth import telegram_user, AuthError, NoRedirect
from psycopg2.extras import Binary

CFG=json.loads(Path("/etc/perfume-crm/config.json").read_text())
BASE="https://perfume-crm.duckdns.org"
LABELS={"gagarin":"GAGARIN","by_minina":"Perfume by Minina"}
STORES={"gagarin":"https://t.me/Gagarin_Parfum_bot","by_minina":"https://t.me/by_Minina_bot"}
def policy(shop):
    return BASE+"/policy/"+shop
def verified(data,shop):
    init=data.get("init")
    uid=telegram_user(init,CFG["bots"][shop])
    user=json.loads(dict(parse_qsl(init))["user"])
    name=" ".join(str(user.get(k) or "") for k in ("first_name","last_name")).strip()[:160]
    username=str(user.get("username") or "")[:64]
    return uid,name,username
def profile(cur,shop,uid,name,username,*,contact=False,subscribe=False,phone="",gender=""):
    cur.execute("""INSERT INTO crm.store_people(shop,telegram_id,name,username,phone,gender,contact_consent_at,subscription_consent_at,sub,unsub_token,policy_version)
    VALUES(%s,%s,%s,%s,%s,%s,CASE WHEN %s THEN now() END,CASE WHEN %s THEN now() END,%s,%s,%s)
    ON CONFLICT(shop,telegram_id) DO UPDATE SET
     name=EXCLUDED.name,username=EXCLUDED.username,seen=now(),
     phone=CASE WHEN EXCLUDED.contact_consent_at IS NOT NULL AND EXCLUDED.phone<>'' THEN EXCLUDED.phone ELSE crm.store_people.phone END,
     gender=CASE WHEN EXCLUDED.contact_consent_at IS NOT NULL THEN EXCLUDED.gender ELSE crm.store_people.gender END,
     contact_consent_at=COALESCE(EXCLUDED.contact_consent_at,crm.store_people.contact_consent_at),
     subscription_consent_at=COALESCE(EXCLUDED.subscription_consent_at,crm.store_people.subscription_consent_at),
     sub=CASE WHEN EXCLUDED.sub THEN true ELSE crm.store_people.sub END,
     unsub_token=CASE WHEN EXCLUDED.sub AND NOT crm.store_people.sub THEN EXCLUDED.unsub_token ELSE crm.store_people.unsub_token END,
     policy_version=EXCLUDED.policy_version""",
     (shop,uid,name,username,phone,gender,contact,subscribe,subscribe,secrets.token_urlsafe(32),CFG["policy_version"]))
def audience(cur,shop,group):
    cur.execute("""SELECT p.telegram_id FROM crm.store_people p
      LEFT JOIN (SELECT person,count(*) AS n FROM crm.orders WHERE shop=%s AND state='done' GROUP BY person) o ON o.person=p.telegram_id
      WHERE p.shop=%s AND p.sub=true AND p.subscription_consent_at IS NOT NULL
      AND (%s='all' OR (%s='buyers' AND COALESCE(o.n,0)>0) OR (%s='repeat' AND COALESCE(o.n,0)>=2) OR (%s='visitors' AND COALESCE(o.n,0)=0))
      ORDER BY p.telegram_id""",(shop,shop,group,group,group,group))
    return [row[0] for row in cur.fetchall()]
def decode_photo(value):
    if value is None: return None,None
    if not isinstance(value,str): raise ValueError("Invalid image")
    m=re.fullmatch(r"data:(image/(?:png|jpeg));base64,([A-Za-z0-9+/=]+)",value)
    if not m: raise ValueError("Invalid image")
    data=base64.b64decode(m[2],validate=True)
    if not 0<len(data)<3000000: raise ValueError("Invalid image size")
    if (m[1]=="image/png" and not data.startswith(b"\x89PNG\r\n\x1a\n")) or (m[1]=="image/jpeg" and not data.startswith(b"\xff\xd8\xff")):
        raise ValueError("Invalid image format")
    return data,m[1]
def send(shop,uid,body,photo,mime,unsubscribe):
    token=CFG["bots"][shop]
    markup=json.dumps({"inline_keyboard":[[{"text":"Перейти в каталог","url":STORES[shop]}],[{"text":"Отписаться","url":BASE+"/unsubscribe/"+unsubscribe}]]},ensure_ascii=False)
    fields={"chat_id":str(uid),"reply_markup":markup}
    if photo is None:
        fields["text"]=body
        content=json.dumps(fields,ensure_ascii=False).encode()
        headers={"Content-Type":"application/json"}
        method="sendMessage"
    else:
        fields["caption"]=body
        boundary=secrets.token_hex(24)
        parts=[]
        for k,v in fields.items():
            parts.append(("--"+boundary+"\r\nContent-Disposition: form-data; name=\""+k+"\"\r\n\r\n"+v+"\r\n").encode())
        parts.append(("--"+boundary+"\r\nContent-Disposition: form-data; name=\"photo\"; filename=\"photo."+("png" if mime=="image/png" else "jpg")+"\"\r\nContent-Type: "+mime+"\r\n\r\n").encode()+bytes(photo)+b"\r\n")
        parts.append(("--"+boundary+"--\r\n").encode())
        content=b"".join(parts)
        headers={"Content-Type":"multipart/form-data; boundary="+boundary}
        method="sendPhoto"
    request=Request("https://api.telegram.org/bot"+token+"/"+method,data=content,headers=headers)
    try:
        with build_opener(NoRedirect()).open(request,timeout=12) as res:
            result=json.load(res)
        return "sent" if result.get("ok") else "error"
    except HTTPError as e:
        # Never retry automatically after an uncertain send.
        return "error" if 400<=e.code<500 else "unknown"
    except Exception:
        return "unknown"
def notice(shop):
    label=html.escape(LABELS[shop])
    operator=html.escape(CFG["operator"])
    email=html.escape(CFG["email"])
    return """<!doctype html><html lang="ru"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>Обработка данных</title><body style="font:16px system-ui;max-width:760px;margin:32px auto;padding:16px"><h1>Обработка данных — """+label+"""</h1><p>Оператор: """+operator+""". Контакт для обращений, отзыва согласия и удаления данных: """+email+""".</p><p>При отдельном согласии на сохранение контактов в Telegram Mini App магазин сохраняет проверенный Telegram ID, имя, логин, при указании — телефон и пол, и связывает их с заявкой и историей заказов. Цель: обработка заявки, обслуживание и история покупок.</p><p>Без согласия контакты не сохраняются в CRM; заявка может сохраняться без привязки к профилю. Основной способ оформления — сообщение продавцу в Telegram.</p><p>Подписка на сообщения оформляется отдельным согласием. Отписаться можно через кнопку в магазине или ссылку в сообщении. Рассылка использует Telegram, а база CRM хранится на российском VPS. Данные не используются для рассылки без отдельной подписки.</p><p>Данные хранятся для указанных целей; для уточнения сроков, доступа, исправления, удаления или отзыва согласия обратитесь к оператору. Отписка прекращает дальнейшие рекламные сообщения, но не удаляет автоматически историю заказов.</p><p>Версия: v1.</p></body></html>"""

PYCONTACTS
cat > /opt/perfume-crm-orders/orders.py <<'PYORDERS'
"""Live-catalog CRM with consent-based contacts and mailing."""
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
from contacts import CFG,LABELS,verified,profile,audience,decode_photo,policy,notice
from urllib.parse import urlsplit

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
        return {"bot":True,"mail":True,"policy":policy(shop),"orders":True,"contacts":True}
    if action in ("dashboard","state","campaign"):
        try:
            require_admin(header)
        except AuthError:
            raise Bad(401,"Unauthorized") from None
    allowed={
        "order":{"action","shop","id","items","amount","method","set","box","bottle","accept","init","phone","name","gender"},
        "dashboard":{"action","shop"},
        "state":{"action","shop","id","state","previous"},
        "prefs":{"action","shop","init"},
        "subscribe":{"action","shop","init","accept"},
        "unsubscribe":{"action","shop","init","accept"},
        "campaign":{"action","shop","id","group","body","photo","count","confirm"}
    }
    if not isinstance(action,str) or action not in allowed:
        raise Bad(403,"Action disabled")
    if set(data)-allowed[action]:
        raise Bad(400,"Unknown fields rejected")
    if action in ("prefs","subscribe","unsubscribe"):
        try:
            uid,name,username=verified(data,shop)
        except AuthError:
            raise Bad(401,"Reopen Telegram Mini App") from None
        with closing(psycopg2.connect(dbname="perfume_crm",connect_timeout=3)) as conn:
            with conn,conn.cursor() as cur:
                if action=="subscribe":
                    if data.get("accept") is not True:
                        raise Bad(400,"Consent required")
                    profile(cur,shop,uid,name,username,subscribe=True)
                elif action=="unsubscribe":
                    cur.execute("UPDATE crm.store_people SET sub=false,unsub_token=NULL WHERE shop=%s AND telegram_id=%s",(shop,uid))
                cur.execute("SELECT sub FROM crm.store_people WHERE shop=%s AND telegram_id=%s",(shop,uid))
                row=cur.fetchone()
                return {"sub":bool(row and row[0])}
    if action=="order":
        oid=order_id(data.get("id"))
        try:
            products=fetch_catalog()
        except Exception:
            raise Bad(503,"Catalog unavailable") from None
        amount,detail=quote(data,products)
        uid=None
        if data.get("accept") is True:
            try:
                uid,name,username=verified(data,shop)
            except AuthError:
                raise Bad(401,"Reopen Telegram Mini App") from None
            phone=data.get("phone","")
            gender=data.get("gender","")
            if not isinstance(phone,str) or (phone and not re.fullmatch(r"7\d{10}",phone)) or gender not in ("","М","Ж"):
                raise Bad(400,"Invalid contact details")
        elif set(data)&{"init","phone","name","gender"}:
            raise Bad(400,"Consent required")
        payload={k:data[k] for k in ("items","method","set","box","bottle") if k in data}
        with closing(psycopg2.connect(dbname="perfume_crm",connect_timeout=3)) as conn:
            with conn,conn.cursor() as cur:
                cur.execute("INSERT INTO crm.orders(id,shop,amount,detail,payload,person) VALUES(%s,%s,%s,%s,%s,%s) ON CONFLICT(id) DO NOTHING",(oid,shop,amount,detail,Json(payload),uid))
                cur.execute("SELECT shop,amount,payload,person FROM crm.orders WHERE id=%s",(oid,))
                if cur.fetchone()!=(shop,amount,payload,uid):
                    raise Bad(409,"Conflicting order ID")
                if uid is not None:
                    profile(cur,shop,uid,name,username,contact=True,phone=phone,gender=gender)
        return {"id":oid,"state":"new"}
    with closing(psycopg2.connect(dbname="perfume_crm",connect_timeout=3)) as conn:
        with conn,conn.cursor() as cur:
            if action=="campaign":
                cid=order_id(data.get("id"))
                group,body,count=data.get("group"),data.get("body"),data.get("count")
                if group not in ("all","buyers","repeat","visitors") or not isinstance(body,str) or not 1<=len(body)<=950 or type(count) is not int or not 1<=count<=10000 or data.get("confirm")!=LABELS[shop]:
                    raise Bad(400,"Invalid campaign")
                try: photo,mime=decode_photo(data.get("photo"))
                except ValueError: raise Bad(400,"Invalid photo") from None
                cur.execute("SELECT shop,body,audience,n FROM crm.campaigns WHERE id=%s",(cid,))
                old=cur.fetchone()
                if old:
                    if old!=(shop,body,group,count): raise Bad(409,"Campaign ID conflict")
                    return {"id":cid,"queued":old[3]}
                people=audience(cur,shop,group)
                if len(people)!=count: raise Bad(409,"Audience changed; refresh")
                cur.execute("INSERT INTO crm.campaigns(id,shop,body,photo,mime,audience,n) VALUES(%s,%s,%s,%s,%s,%s,%s)",(cid,shop,body,photo,mime,group,count))
                cur.executemany("INSERT INTO crm.deliveries(campaign,telegram_id) VALUES(%s,%s)",[(cid,uid) for uid in people])
                return {"id":cid,"queued":count}
            if action=="state":
                oid=order_id(data.get("id"))
                state,previous=data.get("state"),data.get("previous")
                if not isinstance(state,str) or not isinstance(previous,str) or state not in STATES or previous not in STATES:
                    raise Bad(400,"Invalid state")
                cur.execute("UPDATE crm.orders SET state=%s WHERE shop=%s AND id=%s AND state=%s",(state,shop,oid,previous))
                if cur.rowcount!=1:
                    raise Bad(409,"Order not found or changed")
                return {"id":oid,"state":state}
            cur.execute("SELECT id::text,at,amount,detail,state,person FROM crm.orders WHERE shop=%s ORDER BY at DESC LIMIT 10000",(shop,))
            orders=[{"id":i,"at":int(at.timestamp()*1000),"amount":float(a),"detail":d,"state":s,"person":str(p) if p else None} for i,at,a,d,s,p in cur.fetchall()]
            cur.execute("SELECT telegram_id,name,username,phone,gender,sub,seen FROM crm.store_people WHERE shop=%s ORDER BY seen DESC",(shop,))
            people=[{"id":str(i),"name":n,"username":u,"phone":p,"gender":g,"sub":sub,"seen":int(t.timestamp()*1000)} for i,n,u,p,g,sub,t in cur.fetchall()]
            cur.execute("SELECT at,body,state,n FROM crm.campaigns WHERE shop=%s ORDER BY at DESC LIMIT 100",(shop,))
            jobs=[{"at":int(t.timestamp()*1000),"body":b,"state":s,"n":n} for t,b,s,n in cur.fetchall()]
            return {"people":people,"orders":orders,"jobs":jobs,"mail":True}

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
    def page(self,body,status=200):
        b=body.encode()
        self.send_response(status)
        self.send_header("Content-Type","text/html; charset=utf-8")
        self.send_header("Cache-Control","no-store")
        self.send_header("Referrer-Policy","no-referrer")
        self.send_header("Content-Security-Policy","default-src 'none'; style-src 'unsafe-inline'; form-action 'self'; frame-ancestors 'none'")
        self.send_header("Content-Length",str(len(b)))
        self.end_headers();self.wfile.write(b)
    def do_GET(self):
        if self.path=="/health":
            return self.reply(200,{"status":"ok","orders":True,"contacts":True})
        if self.path in ("/policy/gagarin","/policy/by_minina"):
            return self.page(notice(self.path.rsplit("/",1)[1]))
        match=re.fullmatch(r"/unsubscribe/([A-Za-z0-9_-]{43})",self.path)
        if match:
            return self.page('<!doctype html><meta charset="utf-8"><meta name="viewport" content="width=device-width"><h1>Отписаться от рассылки?</h1><form method="post"><button type="submit">Подтвердить отписку</button></form>')
        self.reply(404,{"error":"Not found"})
    def do_POST(self):
        match=re.fullmatch(r"/unsubscribe/([A-Za-z0-9_-]{43})",self.path)
        if match:
            if self.headers.get("Origin") not in (None,"https://perfume-crm.duckdns.org"):
                return self.reply(403,{"error":"Forbidden"})
            with closing(psycopg2.connect(dbname="perfume_crm",connect_timeout=3)) as conn:
                with conn,conn.cursor() as cur:
                    cur.execute("UPDATE crm.store_people SET sub=false,unsub_token=NULL WHERE unsub_token=%s",(match[1],))
            return self.page('<!doctype html><meta charset="utf-8"><h1>Вы отписаны</h1><p>Рекламные сообщения больше не будут отправляться по этой подписке.</p>')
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
            if not 0<n<=4200000:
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
cat > /opt/perfume-crm-orders/mail_worker.py <<'PYWORKER'
"""One worker; uncertain deliveries are not automatically resent."""
import time
import psycopg2
from contextlib import closing
from contacts import send
def main():
    with closing(psycopg2.connect(dbname="perfume_crm",connect_timeout=3)) as conn:
        with conn,conn.cursor() as cur:
            cur.execute("UPDATE crm.deliveries SET state='unknown' WHERE state='sending'")
        while True:
            with conn,conn.cursor() as cur:
                cur.execute("""SELECT d.campaign,d.telegram_id,c.shop,c.body,c.photo,c.mime
                  FROM crm.deliveries d JOIN crm.campaigns c ON c.id=d.campaign
                  WHERE d.state='waiting' ORDER BY c.at,d.telegram_id LIMIT 1 FOR UPDATE OF d SKIP LOCKED""")
                row=cur.fetchone()
                if row:
                    cid,uid,shop,body,photo,mime=row
                    cur.execute("UPDATE crm.deliveries SET state='sending' WHERE campaign=%s AND telegram_id=%s",(cid,uid))
                    cur.execute("UPDATE crm.campaigns SET state='sending' WHERE id=%s",(cid,))
                cur.execute("""UPDATE crm.campaigns c SET state=CASE
                     WHEN EXISTS(SELECT 1 FROM crm.deliveries d WHERE d.campaign=c.id AND d.state='unknown') THEN 'unknown'
                     WHEN EXISTS(SELECT 1 FROM crm.deliveries d WHERE d.campaign=c.id AND d.state='error') THEN 'error'
                     WHEN EXISTS(SELECT 1 FROM crm.deliveries d WHERE d.campaign=c.id AND d.state='sent') THEN 'sent'
                     ELSE 'skipped' END,photo=NULL,mime=NULL
                     WHERE c.state IN ('waiting','sending') AND NOT EXISTS(SELECT 1 FROM crm.deliveries d WHERE d.campaign=c.id AND d.state IN ('waiting','sending'))""")
            if not row:
                time.sleep(3);continue
            with conn,conn.cursor() as cur:
                cur.execute("SELECT sub,unsub_token FROM crm.store_people WHERE shop=%s AND telegram_id=%s FOR UPDATE",(shop,uid))
                p=cur.fetchone()
                result=send(shop,uid,body,photo,mime,p[1]) if p and p[0] and p[1] else "skipped"
                cur.execute("UPDATE crm.deliveries SET state=%s WHERE campaign=%s AND telegram_id=%s",(result,cid,uid))
            time.sleep(1)
if __name__=="__main__":
    main()
PYWORKER
chmod 0644 /opt/perfume-crm-orders/mail_worker.py
python3 -m py_compile /opt/perfume-crm-orders/mail_worker.py
cat > /etc/systemd/system/perfume-crm-mail.service <<'UNIT'
[Unit]
Description=Perfume CRM opted-in campaign queue
After=postgresql.service network-online.target
Requires=postgresql.service
Wants=network-online.target
[Service]
User=crm_orders
Group=crm_orders
ExecStart=/usr/bin/python3 /opt/perfume-crm-orders/mail_worker.py
Restart=on-failure
RestartSec=5
NoNewPrivileges=true
PrivateTmp=true
ProtectSystem=strict
ProtectHome=true
[Install]
WantedBy=multi-user.target
UNIT
systemctl daemon-reload
systemctl enable --now perfume-crm-mail.service
systemctl restart perfume-crm-mail.service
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
        client_max_body_size 5m;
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
    location ~ "^/(policy/(gagarin|by_minina)|unsubscribe/[A-Za-z0-9_-]{43})$" {
        access_log off;
        client_max_body_size 1k;
        proxy_pass http://127.0.0.1:8768;
        proxy_set_header Host $host;
        proxy_set_header Origin $http_origin;
        proxy_read_timeout 15s;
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
systemctl is-active --quiet perfume-crm-mail.service
curl --noproxy '*' -fsS --max-time 10 --resolve "$domain:443:127.0.0.1" "https://$domain/policy/gagarin" >/dev/null
echo "CRM ALL CONNECTED OK"
echo "Orders, Telegram contacts, opt-in subscriptions and campaign queue enabled."
echo "No campaign sent by the installer."

#!/bin/bash
# Upgrade existing CRM to voluntary one-time account consent.
set -Eeuo pipefail
export LC_ALL=C.UTF-8
echo 'PROFILE INSTALLER V1 — customer registration'
phase=preflight
trap 'rc=$?; echo "ERROR: phase=$phase line=$LINENO exit=$rc" >&2' ERR
[[ $EUID -eq 0 ]] || { echo "Run on the VPS as root"; exit 1; }
cd /
app=/opt/perfume-crm-orders
conf=/etc/nginx/conf.d/perfume-crm-public.conf
cfg=/etc/perfume-crm-history
domain=perfume-crm.duckdns.org
systemctl is-active --quiet perfume-crm-orders.service
systemctl is-active --quiet nginx
ufw status | grep -q '^Status: active'
[[ "$(runuser -u postgres -- psql -XAt -d postgres -c 'SHOW listen_addresses')" == localhost ]]
[[ -f "$app/orders.py" && -f "$app/auth.py" && -f "$app/catalog.py" && -f "$conf" && -f "$cfg/config.json" ]] || { echo "Existing history installation required"; exit 1; }
apt-get install -y --no-install-recommends python3-cryptography
umask 077
install -d -m 0700 /var/backups/perfume-crm
backup=$(mktemp -d /var/backups/perfume-crm/history-XXXXXXXX)
cp -a "$app/orders.py" "$backup/orders.py"
cp -a "$conf" "$backup/nginx.conf"
if [[ -d "$cfg" ]]; then cp -a "$cfg" "$backup/config"; fi
if [[ -f "$app/history_auth.py" ]]; then cp -a "$app/history_auth.py" "$backup/history_auth.py"; fi
runuser -u postgres -- pg_dump -Fc perfume_crm > "$backup/database.dump"
work=$(mktemp -d /var/tmp/perfume-history-XXXXXXXX)
chmod 0700 "$work"
changed=0
rollback(){
    if [[ "$changed" == 1 ]]; then
        cp -a "$backup/orders.py" "$app/orders.py"
        cp -a "$backup/nginx.conf" "$conf"
        if [[ -d "$backup/config" ]]; then rm -rf "$cfg"; cp -a "$backup/config" "$cfg"; else rm -rf "$cfg"; fi
        if [[ -f "$backup/history_auth.py" ]]; then cp -a "$backup/history_auth.py" "$app/history_auth.py"; else rm -f "$app/history_auth.py"; fi
        systemctl restart perfume-crm-orders.service || true
        nginx -t && systemctl reload nginx || true
        echo "Previous API restored; no orders deleted."
    fi
}
cleanup(){ rc=$?; trap - EXIT; if [[ $rc != 0 ]]; then rollback; echo "History update stopped. Backup: $backup"; fi; rm -rf "$work"; exit "$rc"; }
trap cleanup EXIT
python3 - "$work" "$cfg" <<'PYCONFIG'
import sys,json,re,html,os,datetime
from pathlib import Path
work=Path(sys.argv[1])
existing=Path(sys.argv[2])/"config.json"
cfg=json.loads(existing.read_text())
if not isinstance(cfg.get("operators"),dict) or set(cfg["operators"])!={"gagarin","by_minina"}:
    sys.exit("Separate privacy details required in existing configuration")
if not cfg["version"].endswith("-account-v1"):
    cfg["version"]+="-account-v1"
print("Using existing public bot IDs and separate operator details.")
(work/"config.json").write_text(json.dumps(cfg,ensure_ascii=False),encoding="utf-8")
for shop,label in [("gagarin","GAGARIN"),("by_minina","Perfume by Minina")]:
    esc=html.escape
    page='''<!doctype html><html lang="ru"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>Обработка данных</title></head><body style="font:16px system-ui;max-width:760px;margin:32px auto;padding:16px;line-height:1.55"><h1>Обработка данных — '''+esc(label)+'''</h1><p>Оператор: '''+esc(cfg["operators"][shop]["operator"])+'''. Контакт по вопросам обработки данных: '''+esc(cfg["operators"][shop]["email"])+'''.</p><p>При добровольном подключении личного кабинета магазин сохраняет подтверждённый Telegram ID, имя и логин Telegram, состав, стоимость, дату, статус и указанную причину отмены последующих заявок, и номер телефона, указанный при оформлении. Цель — обработка заявок, обслуживание, доступ к истории и повторное оформление. При подключении кабинета также сохраняются имя, фамилия, отчество (если указано), дата рождения для персонального предложения ко дню рождения и телефон только для уточнения деталей заказа. Согласие предоставляется кнопкой подключения кабинета и действует до отключения.</p><p>Подключение кабинета добровольно. Без подключения новая заявка сохраняется без привязки к профилю Telegram. Для оформления заказа независимо от подключения кабинета обязателен контактный телефон: он хранится в заказе и используется для связи, согласования получения и исполнения заказа. Он не означает согласие на рекламные рассылки. Оформить заказ через Telegram можно в любом случае. При отключении кабинета связь заявок с профилем и контактная запись кабинета удаляются, если нет отдельной подписки. Сами заявки, включая предоставленный для исполнения заказа контактный телефон, могут сохраняться без привязки к профилю для исполнения заказа и учёта. Локальные данные и резервные копии не удаляются этой кнопкой. Сохранённые в разделе «Мои ПВЗ Ozon» адреса и телефон остаются на устройстве до удаления пользователем; при оформлении данные доставки передаются продавцу в сообщении Telegram.</p><p>База CRM находится на российском VPS. Доступ к истории предоставляется только после проверки подписи Telegram. По отдельному добровольному согласию на новости и предложения магазин сохраняет Telegram ID, имя и логин, дату и версию согласия для будущих рекламных сообщений. Отказ не влияет на заказ или историю. Отписаться можно в кабинете. Автоматическая отправка пока не включена.</p><p>Для вопросов о сроках хранения, доступа, исправления, удаления, отзыва согласия и иных обращений свяжитесь с оператором по указанному адресу. Оператор рассматривает обращение в соответствии с применимыми требованиями законодательства.</p><p>Версия: '''+esc(cfg["version"])+'''.</p></body></html>'''
    (work/(shop+".html")).write_text(page,encoding="utf-8")
PYCONFIG
runuser -u postgres -- psql -X -v ON_ERROR_STOP=1 -d perfume_crm <<'SQL'
BEGIN;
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
ALTER TABLE crm.orders ADD COLUMN IF NOT EXISTS cancel_reason text;
ALTER TABLE crm.orders ADD COLUMN IF NOT EXISTS cancelled_at timestamptz;
ALTER TABLE crm.orders ADD COLUMN IF NOT EXISTS order_no bigint CHECK (order_no>0);
ALTER TABLE crm.orders ADD COLUMN IF NOT EXISTS contact_phone text CHECK (contact_phone IS NULL OR contact_phone ~ '^7[0-9]{10}$');
CREATE UNIQUE INDEX IF NOT EXISTS orders_unique_number ON crm.orders(order_no);
CREATE TABLE IF NOT EXISTS crm.order_number_counter (singleton boolean PRIMARY KEY CHECK(singleton), next_no bigint NOT NULL CHECK(next_no>0));
INSERT INTO crm.order_number_counter(singleton,next_no)
 SELECT true,COALESCE(MAX(order_no),0)+1 FROM crm.orders WHERE true ON CONFLICT(singleton) DO NOTHING;
REVOKE ALL ON crm.order_number_counter FROM PUBLIC;
GRANT SELECT,UPDATE ON crm.order_number_counter TO crm_orders;
ALTER TABLE crm.store_people ADD COLUMN IF NOT EXISTS first_name text;
ALTER TABLE crm.store_people ADD COLUMN IF NOT EXISTS last_name text;
ALTER TABLE crm.store_people ADD COLUMN IF NOT EXISTS patronymic text;
ALTER TABLE crm.store_people ADD COLUMN IF NOT EXISTS birth_date date;
ALTER TABLE crm.store_people ADD COLUMN IF NOT EXISTS profile_phone text;
ALTER TABLE crm.store_people ADD COLUMN IF NOT EXISTS account_consent_at timestamptz;
ALTER TABLE crm.store_people ADD COLUMN IF NOT EXISTS account_policy_version text;
ALTER TABLE crm.store_people ADD COLUMN IF NOT EXISTS subscription_policy_version text;
CREATE INDEX IF NOT EXISTS orders_person_history ON crm.orders(shop,person,at DESC) WHERE person IS NOT NULL;
REVOKE ALL ON crm.store_people FROM PUBLIC;
GRANT SELECT,INSERT,UPDATE,DELETE ON crm.store_people TO crm_orders;
COMMIT;
SQL
cat > "$work/history_auth.py" <<'PYAUTH'
"""Verify Telegram Mini App signatures offline, with a pinned production key."""
import base64, json, re, time
from pathlib import Path
from urllib.parse import parse_qsl
from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PublicKey
from cryptography.exceptions import InvalidSignature
from auth import AuthError

CONFIG=json.loads(Path("/etc/perfume-crm-history/config.json").read_text())
PUBLIC_KEY=Ed25519PublicKey.from_public_bytes(bytes.fromhex("e7bf03a2fa4602af4580703d88dda5bb59f32ed8b02a56c187fe7d34caed242d"))
POLICY_VERSION=CONFIG["version"]

def _verify(init, bot_id, key, now):
    if not isinstance(init,str) or not 1<=len(init)<=16384:
        raise AuthError("Invalid Telegram data")
    try:
        pairs=parse_qsl(init,keep_blank_values=True,strict_parsing=True,max_num_fields=40,encoding="utf-8",errors="strict")
        fields=dict(pairs)
        if len(pairs)!=len(fields) or any(not re.fullmatch(r"[a-zA-Z0-9_]+",k) or "\n" in v or "\r" in v for k,v in pairs):
            raise AuthError("Invalid Telegram fields")
        sig=fields.pop("signature","")
        fields.pop("hash",None)
        if not re.fullmatch(r"[A-Za-z0-9_-]{86}={0,2}",sig):
            raise AuthError("Missing or invalid Telegram signature")
        raw=base64.b64decode(sig+"="*((-len(sig))%4),altchars=b"-_",validate=True)
        if len(raw)!=64:
            raise AuthError("Invalid signature size")
        check=str(bot_id)+":WebAppData\n"+"\n".join(k+"="+v for k,v in sorted(fields.items()))
        key.verify(raw,check.encode("utf-8"))
        age=now-int(fields["auth_date"])
        if age < -30 or age > 7200:
            raise AuthError("Telegram session expired")
        user=json.loads(fields["user"])
        if not isinstance(user,dict) or type(user.get("id")) is not int or not 0<user["id"]<2**53:
            raise AuthError("Invalid identity")
        if user.get("is_bot") is True:
            raise AuthError("Invalid identity")
        return user
    except (InvalidSignature,ValueError,TypeError,KeyError,UnicodeError,OverflowError):
        raise AuthError("Invalid Telegram signature") from None

def verified(init,shop):
    user=_verify(init,CONFIG["bot_ids"][shop],PUBLIC_KEY,time.time())
    def string(key):
        value=user.get(key,"")
        return value if isinstance(value,str) else ""
    name=" ".join(string(k) for k in ("first_name","last_name")).strip()[:160]
    return user["id"],name,string("username")[:64]

def selftest():
    from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PrivateKey
    from urllib.parse import urlencode
    key=Ed25519PrivateKey.generate()
    stamp=1800000000
    fields={"auth_date":str(stamp),"user":json.dumps({"id":12345,"first_name":"Example"},separators=(",",":"))}
    message="123456:WebAppData\n"+"\n".join(k+"="+v for k,v in sorted(fields.items()))
    fields["signature"]=base64.urlsafe_b64encode(key.sign(message.encode())).decode().rstrip("=")
    fields["hash"]="ignored"
    data=urlencode(fields)
    assert _verify(data,123456,key.public_key(),stamp)["id"]==12345
    for init,bot,now in [(data,654321,stamp),(data.replace("12345","54321"),123456,stamp),(data,123456,stamp+7201),(data,123456,stamp-31),(data+"&auth_date=1",123456,stamp)]:
        try:
            _verify(init,bot,key.public_key(),now)
        except AuthError:
            continue
        raise AssertionError("Invalid credential accepted")
    print("Offline signature checks OK")
if __name__=="__main__":
    selftest()
PYAUTH
cat > "$work/orders.py" <<'PYORDERS'
"""Live-catalog CRM with offline-verified customer order history."""
import json
import re
import uuid
import logging
from datetime import date
from decimal import Decimal
from http.server import BaseHTTPRequestHandler, HTTPServer
from urllib.parse import unquote
from contextlib import closing
import psycopg2
from psycopg2.extras import Json
from auth import require_admin, AuthError
from catalog import fetch_catalog
from history_auth import verified, POLICY_VERSION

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

PROMOS={"gagarin":frozenset(("BLIZKIE100","SS100","SAPIENCE100","LAB100")),"by_minina":frozenset(("BLIZKIE100",))}
def quote(data,catalog,shop,check_amount=True):
    promo=data.get("promo")
    if "promo" in data and (not isinstance(promo,str) or promo not in PROMOS.get(shop,())):
        raise Bad(400,"Invalid promo code")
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
        total=Decimal(3500 if promo else 4900)
    else:
        if len({i for i,*_ in lines})!=len(lines):
            raise Bad(400,"Duplicate product")
        if promo and not any(not pack and not sale for _,_,_,pack,_,sale in lines):
            raise Bad(400,"Promo not applicable")
        total=sum((q*(Decimal(100) if sale or (volume>=100 and not pack and price==150) else min(price,Decimal(100)) if promo and not pack else price) for _,q,_,pack,price,sale in lines), Decimal(0))
    amount=data.get("amount")
    if check_amount and (type(amount) not in (int,float) or not Decimal(str(amount)).is_finite() or Decimal(str(amount))!=total):
        raise Bad(409,"Catalog price mismatch")
    if total!=total.quantize(Decimal("0.01")) or not 0<total<=10000000:
        raise Bad(400,"Invalid total")
    detail=", ".join(f"{name}: {q} {'pcs' if pack else 'ml'}" for _,q,name,pack,_,_ in lines)
    if data["set"]:
        detail+="; set: "+data["box"]+"/"+data["bottle"]
    if promo:
        detail+="; Промокод: "+promo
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
        return {"bot":True,"mail":False,"policy":"https://perfume-crm.duckdns.org/policy/"+shop,"orders":True,"contacts":True,"history":True,"accountConsent":True,"subscriptionConsent":True,"customerCancel":True,"promoCodes":True,"orderNumbers":True,"orderPhoneRequired":True,"accountProfile":True,"policyVersion":POLICY_VERSION}
    if action in ("dashboard","state"):
        try:
            require_admin(header)
        except AuthError:
            raise Bad(401,"Unauthorized") from None
    allowed={
        "order":{"action","shop","id","items","amount","method","set","box","bottle","init","accept","phone","name","gender","promo"},
        "promo_quote":{"action","shop","items","method","set","box","bottle","promo"},
        "identity":{"action","shop","init"},
        "history":{"action","shop","init"},
        "customer_cancel":{"action","shop","init","id","reason"},
        "account_enable":{"action","shop","init","accept","version","profile"},
        "account_disable":{"action","shop","init"},
        "subscribe":{"action","shop","init","accept","version"},
        "unsubscribe":{"action","shop","init"},
        "dashboard":{"action","shop"},
        "state":{"action","shop","id","state","previous"}
    }
    if not isinstance(action,str) or action not in allowed:
        raise Bad(403,"Action disabled")
    if set(data)-allowed[action]:
        raise Bad(400,"Personal data or unknown fields rejected")
    if action=="promo_quote":
        if "promo" not in data:
            raise Bad(400,"Promo required")
        try:
            products=fetch_catalog()
        except Exception:
            raise Bad(503,"Catalog unavailable") from None
        total,_=quote(data,products,shop,False)
        return {"promo":data["promo"],"amount":float(total)}
    if action=="customer_cancel":
        try:
            uid,_,_=verified(data.get("init"),shop)
        except AuthError:
            raise Bad(401,"Reopen Telegram Mini App") from None
        oid=order_id(data.get("id"))
        reason=data.get("reason")
        if not isinstance(reason,str):
            raise Bad(400,"Cancellation reason required")
        reason=reason.strip()
        if not 1<=len(reason)<=250 or any(ord(c)<32 or ord(c)==127 for c in reason):
            raise Bad(400,"Invalid cancellation reason")
        with closing(psycopg2.connect(dbname="perfume_crm",connect_timeout=3)) as conn:
            with conn,conn.cursor() as cur:
                cur.execute("SELECT account_consent_at,account_policy_version FROM crm.store_people WHERE shop=%s AND telegram_id=%s FOR UPDATE",(shop,uid))
                consent=cur.fetchone()
                if not consent or not consent[0] or consent[1]!=POLICY_VERSION:
                    raise Bad(401,"Account consent required")
                cur.execute("""UPDATE crm.orders SET state='cancelled',cancel_reason=%s,cancelled_at=now()
                    WHERE shop=%s AND person=%s AND id=%s AND state IN ('new','confirmed')
                    RETURNING id::text,state,cancel_reason,cancelled_at""",(reason,shop,uid,oid))
                row=cur.fetchone()
                if not row:
                    raise Bad(409,"Order unavailable or cannot be cancelled")
                return {"id":row[0],"state":row[1],"cancelReason":row[2],"cancelledAt":int(row[3].timestamp()*1000)}
    if action in ("identity","history","account_enable","account_disable","subscribe","unsubscribe"):
        try:
            uid,name,username=verified(data.get("init"),shop)
        except AuthError:
            raise Bad(401,"Reopen Telegram Mini App") from None
        with closing(psycopg2.connect(dbname="perfume_crm",connect_timeout=3)) as conn:
            with conn,conn.cursor() as cur:
                if action in ("account_enable","subscribe"):
                    if data.get("accept") is not True or data.get("version")!=POLICY_VERSION:
                        raise Bad(409,"Consent to current notice required")
                    if action=="account_enable":
                        p=data.get("profile")
                        if not isinstance(p,dict) or set(p)!={"firstName","lastName","patronymic","birthDate","phone"}:
                            raise Bad(400,"Complete customer profile required")
                        def field(k,required=True):
                            v=p.get(k)
                            if not isinstance(v,str) or len(v.strip())>100 or (required and not v.strip()):
                                raise Bad(400,"Invalid name")
                            return v.strip()
                        first,last,middle=field("firstName"),field("lastName"),field("patronymic",False)
                        try:
                            birth=date.fromisoformat(p["birthDate"])
                        except (TypeError,ValueError):
                            raise Bad(400,"Invalid birth date") from None
                        if birth>date.today() or birth.year<1900:
                            raise Bad(400,"Invalid birth date")
                        phone=p.get("phone")
                        if not isinstance(phone,str) or not re.fullmatch(r"7[0-9]{10}",phone):
                            raise Bad(400,"Invalid phone")
                        cur.execute("""INSERT INTO crm.store_people(shop,telegram_id,name,username,contact_consent_at,policy_version,account_consent_at,account_policy_version)
                          VALUES(%s,%s,%s,%s,now(),%s,now(),%s)
                          ON CONFLICT(shop,telegram_id) DO UPDATE SET
                            name=EXCLUDED.name,username=EXCLUDED.username,seen=now(),
                            contact_consent_at=COALESCE(crm.store_people.contact_consent_at,now()),
                            account_consent_at=CASE WHEN crm.store_people.account_policy_version=EXCLUDED.account_policy_version THEN COALESCE(crm.store_people.account_consent_at,now()) ELSE now() END,
                            account_policy_version=EXCLUDED.account_policy_version""",
                          (shop,uid,name,username,POLICY_VERSION,POLICY_VERSION))
                        cur.execute("UPDATE crm.store_people SET first_name=%s,last_name=%s,patronymic=%s,birth_date=%s,profile_phone=%s WHERE shop=%s AND telegram_id=%s",(first,last,middle,birth,phone,shop,uid))
                    else:
                        cur.execute("""INSERT INTO crm.store_people(shop,telegram_id,name,username,policy_version,sub,subscription_consent_at,subscription_policy_version)
                          VALUES(%s,%s,%s,%s,%s,true,now(),%s)
                          ON CONFLICT(shop,telegram_id) DO UPDATE SET name=EXCLUDED.name,username=EXCLUDED.username,seen=now(),sub=true,
                          subscription_consent_at=CASE WHEN crm.store_people.sub AND crm.store_people.subscription_policy_version=EXCLUDED.subscription_policy_version THEN COALESCE(crm.store_people.subscription_consent_at,now()) ELSE now() END,
                          subscription_policy_version=EXCLUDED.subscription_policy_version""",(shop,uid,name,username,POLICY_VERSION,POLICY_VERSION))
                if action=="account_disable":
                    cur.execute("SELECT telegram_id FROM crm.store_people WHERE shop=%s AND telegram_id=%s FOR UPDATE",(shop,uid))
                    cur.execute("UPDATE crm.orders SET person=NULL WHERE shop=%s AND person=%s",(shop,uid))
                    cur.execute("""UPDATE crm.store_people SET phone='',gender='',contact_consent_at=NULL,
                        account_consent_at=NULL,account_policy_version=NULL,first_name=NULL,last_name=NULL,patronymic=NULL,birth_date=NULL,profile_phone=NULL WHERE shop=%s AND telegram_id=%s AND sub=true""",(shop,uid))
                    cur.execute("DELETE FROM crm.store_people WHERE shop=%s AND telegram_id=%s AND sub=false",(shop,uid))
                if action=="unsubscribe":
                    cur.execute("UPDATE crm.store_people SET sub=false,subscription_consent_at=NULL,subscription_policy_version=NULL,unsub_token=NULL WHERE shop=%s AND telegram_id=%s",(shop,uid))
                    cur.execute("DELETE FROM crm.store_people WHERE shop=%s AND telegram_id=%s AND sub=false AND contact_consent_at IS NULL AND account_consent_at IS NULL AND NOT EXISTS (SELECT 1 FROM crm.orders WHERE shop=%s AND person=%s)",(shop,uid,shop,uid))
                cur.execute("SELECT account_consent_at,account_policy_version,sub,subscription_consent_at,subscription_policy_version FROM crm.store_people WHERE shop=%s AND telegram_id=%s",(shop,uid))
                status=cur.fetchone()
                active=bool(status and status[0] and status[1]==POLICY_VERSION)
                subscribed=bool(status and status[2] and status[3] and status[4]==POLICY_VERSION)
                if action!="history":
                    profile=None
                    if active:
                        cur.execute("SELECT first_name,last_name,patronymic,birth_date,profile_phone FROM crm.store_people WHERE shop=%s AND telegram_id=%s",(shop,uid))
                        row=cur.fetchone()
                        if row and row[0] and row[1] and row[3] and row[4]:
                            profile=dict(firstName=row[0],lastName=row[1],patronymic=row[2] or "",birthDate=row[3].isoformat(),phone=row[4])
                    return {"ok":True,"active":active,"sub":subscribed,"profile":profile}
                cur.execute("SELECT id::text,at,amount,detail,state,payload,cancel_reason,cancelled_at,order_no FROM crm.orders WHERE shop=%s AND person=%s ORDER BY at DESC LIMIT 101",(shop,uid))
                rows=cur.fetchall()
                orders=[]
                for oid,at,amount,detail,state,payload,cancel_reason,cancelled_at,number in rows[:100]:
                    item={k:payload[k] for k in ("items","method","set","box","bottle","promo") if k in payload}
                    item.update(id=oid,orderNo=str(number).zfill(6) if number is not None else None,at=int(at.timestamp()*1000),amount=float(amount),detail=detail,state=state,cancelReason=cancel_reason,cancelledAt=int(cancelled_at.timestamp()*1000) if cancelled_at else None)
                    orders.append(item)
                return {"orders":orders,"truncated":len(rows)>100,"active":active,"sub":subscribed}
    if action=="order":
        oid=order_id(data.get("id"))
        uid=None
        phone=data.get("phone")
        if not isinstance(phone,str) or not re.fullmatch(r"7\d{10}",phone):
            raise Bad(400,"Valid contact phone required")
        if "init" in data:
            try:
                uid,name,username=verified(data.get("init"),shop)
            except AuthError:
                raise Bad(401,"Reopen Telegram Mini App") from None
            # Phone already validated for all buyers.
            gender=data.get("gender","")
            if not isinstance(phone,str) or (phone and not re.fullmatch(r"7\d{10}",phone)) or not isinstance(gender,str) or gender not in ("","М","Ж"):
                raise Bad(400,"Invalid contact details")
        elif set(data)&{"accept","init","name","gender"}:
            raise Bad(400,"Consent required")
        try:
            products=fetch_catalog()
        except Exception:
            raise Bad(503,"Catalog unavailable") from None
        amount,detail=quote(data,products,shop)
        payload={k:data[k] for k in ("items","method","set","box","bottle","promo") if k in data}
        with closing(psycopg2.connect(dbname="perfume_crm",connect_timeout=3)) as conn:
            with conn,conn.cursor() as cur:
                if uid is not None:
                    cur.execute("SELECT account_consent_at,account_policy_version FROM crm.store_people WHERE shop=%s AND telegram_id=%s FOR UPDATE",(shop,uid))
                    consent=cur.fetchone()
                    if not consent or not consent[0] or consent[1]!=POLICY_VERSION:
                        raise Bad(401,"Account consent required")
                # Serialize the short allocation step globally; retries do not consume numbers.
                cur.execute("SELECT next_no FROM crm.order_number_counter WHERE singleton=true FOR UPDATE")
                number=cur.fetchone()[0]
                cur.execute("SELECT shop,amount,payload,person,state,order_no,contact_phone FROM crm.orders WHERE id=%s",(oid,))
                row=cur.fetchone()
                if row is None:
                    cur.execute("INSERT INTO crm.orders(id,shop,amount,detail,payload,person,order_no,contact_phone) VALUES(%s,%s,%s,%s,%s,%s,%s,%s)",(oid,shop,amount,detail,Json(payload),uid,number,phone))
                    cur.execute("UPDATE crm.order_number_counter SET next_no=next_no+1 WHERE singleton=true")
                    row=(shop,amount,payload,uid,"new",number,phone)
                if not row or row[:4]!=(shop,amount,payload,uid) or (row[6] is not None and row[6]!=phone):
                    raise Bad(409,"Conflicting order ID")
                if uid is not None:
                    cur.execute("""UPDATE crm.store_people SET name=%s,username=%s,seen=now(),
                        phone=CASE WHEN %s<>'' THEN %s ELSE phone END,
                        gender=CASE WHEN %s<>'' THEN %s ELSE gender END
                        WHERE shop=%s AND telegram_id=%s""",
                        (name,username,phone,phone,gender,gender,shop,uid))
        return {"id":oid,"state":row[4],"orderNo":str(row[5]).zfill(6) if row[5] is not None else None}
    with closing(psycopg2.connect(dbname="perfume_crm",connect_timeout=3)) as conn:
        with conn,conn.cursor() as cur:
            if action=="state":
                oid=order_id(data.get("id"))
                state,previous=data.get("state"),data.get("previous")
                if not isinstance(state,str) or not isinstance(previous,str) or state not in STATES or previous not in STATES:
                    raise Bad(400,"Invalid state")
                cur.execute("UPDATE crm.orders SET state=%s,cancel_reason=CASE WHEN %s='cancelled' THEN cancel_reason ELSE NULL END,cancelled_at=CASE WHEN %s='cancelled' THEN COALESCE(cancelled_at,now()) ELSE NULL END WHERE shop=%s AND id=%s AND state=%s",(state,state,state,shop,oid,previous))
                if cur.rowcount!=1:
                    raise Bad(409,"Order not found or changed")
                return {"id":oid,"state":state}
            cur.execute("SELECT id::text,at,amount,detail,state,person,cancel_reason,cancelled_at,order_no,contact_phone FROM crm.orders WHERE shop=%s ORDER BY at DESC LIMIT 1000",(shop,))
            orders=[{"id":i,"orderNo":str(number).zfill(6) if number is not None else None,"at":int(at.timestamp()*1000),"amount":float(a),"detail":d,"state":s,"person":str(p) if p else None,"phone":phone or "","cancelReason":reason,"cancelledAt":int(ct.timestamp()*1000) if ct else None} for i,at,a,d,s,p,reason,ct,number,phone in cur.fetchall()]
            cur.execute("SELECT telegram_id,name,username,phone,gender,seen,(sub AND subscription_consent_at IS NOT NULL AND COALESCE(subscription_policy_version,'')=%s) FROM crm.store_people WHERE shop=%s ORDER BY seen DESC LIMIT 10000",(POLICY_VERSION,shop))
            people=[{"id":str(i),"name":n,"username":u,"phone":p,"gender":g,"sub":sub,"seen":int(t.timestamp()*1000)} for i,n,u,p,g,t,sub in cur.fetchall()]
            return {"people":people,"orders":orders,"jobs":[],"mail":False}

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
            return self.reply(200,{"status":"ok","orders":True,"contacts":True,"history":True})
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
python3 -m py_compile "$work/history_auth.py" "$work/orders.py"
python3 - "$conf" "$work/nginx.conf" <<'PYNGINX'
import sys
from pathlib import Path
src=Path(sys.argv[1]).read_text()
marker="    location / { return 404; }"
if "# perfume-history-policy" not in src:
    if src.count(marker)!=1:sys.exit("Unexpected Nginx routing; no changes made")
    src=src.replace(marker,"    # perfume-history-policy\n    location = /policy/gagarin { alias /etc/perfume-crm-history/public/gagarin.html; default_type text/html; charset utf-8; }\n    location = /policy/by_minina { alias /etc/perfume-crm-history/public/by_minina.html; default_type text/html; charset utf-8; }\n"+marker)
Path(sys.argv[2]).write_text(src)
PYNGINX
phase=install
changed=1
install -d -m 0755 "$cfg" "$cfg/public"
install -o root -g crm_orders -m 0640 "$work/config.json" "$cfg/config.json"
install -m 0644 "$work/gagarin.html" "$cfg/public/gagarin.html"
install -m 0644 "$work/by_minina.html" "$cfg/public/by_minina.html"
install -m 0644 "$work/history_auth.py" "$app/history_auth.py"
install -m 0644 "$work/orders.py" "$app/orders.py"
install -m 0644 "$work/nginx.conf" "$conf"
runuser -u crm_orders -- python3 "$app/history_auth.py"
runuser -u crm_orders -- env PYTHONPATH="$app" python3 - <<'PYPROMOTEST'
from orders import quote,Bad
from decimal import Decimal
from urllib.parse import quote as encode
import json
catalog={"a":{"name":"A","price_per_ml":150},"b":{"name":"B","price_per_ml":150,"description":"<!--PERFUME_FILTER_META_V1:"+encode(json.dumps({"sale":True}))+"-->"},"p":{"name":"P","category":"Подарочная упаковка","price_per_ml":250}}
def check(items,shop,code,amount,**extra):
    d=dict(items=[{"id":i,"qty":q} for i,q in items],method="pickup",set=False,**({"promo":code} if code else {}))
    d.update(extra)
    d["amount"]=amount
    assert quote(d,catalog,shop)[0]==Decimal(amount)
for code in ("BLIZKIE100","SS100","SAPIENCE100","LAB100"):
    check([("a",10),("b",20),("p",1)],"gagarin",code,3250)
    check([("a",10),("b",10),("a",10)],"gagarin",code,3500,set=True,box="Красный",bottle="Белый")
check([("a",10)],"by_minina","BLIZKIE100",1000)
check([("a",10),("b",20)],"gagarin",None,3500)
check([("a",10),("a",10),("b",10)],"by_minina",None,4900,set=True,box="Красный",bottle="Белый")
for args in [([("b",10)],"gagarin","BLIZKIE100",1000),([("a",10)],"by_minina","SS100",1000),([("a",10)],"gagarin","INVALID",1000),([("a",10)],"gagarin","BLIZKIE100",1500)]:
    try:
        check(*args)
    except Bad:
        pass
    else:
        raise AssertionError("Invalid promo accepted")
print("Promo pricing tests OK")
PYPROMOTEST
phase=nginx-config
nginx -t
phase=restart-api
echo "Restarting orders API..."
if ! systemctl restart perfume-crm-orders.service; then
    echo "ERROR: orders service restart failed"
    systemctl status perfume-crm-orders.service --no-pager -n 8 || true
    exit 1
fi
phase=reload-nginx
echo "Reloading Nginx..."
if ! systemctl reload nginx; then
    echo "ERROR: Nginx reload failed"
    systemctl status nginx --no-pager -n 8 || true
    exit 1
fi
phase=verify-local
# Run exhaustive negative-auth checks on loopback; the public Nginx
# rate limit deliberately rejects bursts and must remain enabled.
url="https://$domain/api"
local_url="http://127.0.0.1:8768/api"
request(){
  curl --noproxy '*' -fsS --max-time 8 -H 'Origin: https://vadimskobenko-collab.github.io' -H 'Content-Type: application/json' --data "$1" "$local_url"
}
check_config(){
  python3 -c 'import json,sys; v=json.load(sys.stdin); assert v["history"] is True and v["contacts"] is True and v["mail"] is False and v["accountConsent"] is True and v["customerCancel"] is True and v["promoCodes"] is True and v["orderNumbers"] is True and v["orderPhoneRequired"] is True'
}
ready=0
for attempt in $(seq 1 10); do
    if request '{"action":"config","shop":"gagarin"}' 2>/dev/null | check_config 2>/dev/null; then ready=1;break;fi
    sleep 2
done
if [[ "$ready" != 1 ]]; then
    echo "ERROR: local API failed to start."
    systemctl status perfume-crm-orders.service --no-pager -n 8 || true
    exit 1
fi
echo "Local API configuration OK"
phase=verify-auth
for shop in gagarin by_minina; do
    request "{\"action\":\"config\",\"shop\":\"$shop\"}" | check_config
    curl --noproxy '*' -fsS --max-time 8 --resolve "$domain:443:127.0.0.1" "https://$domain/policy/$shop" >/dev/null || { echo "ERROR: policy route $shop"; exit 1; }
    for action in history account_enable account_disable subscribe unsubscribe customer_cancel; do
        code=$(curl --noproxy '*' -sS --max-time 8 -o /dev/null -w '%{http_code}' -H 'Origin: https://vadimskobenko-collab.github.io' -H 'Content-Type: application/json' --data "{\"action\":\"$action\",\"shop\":\"$shop\",\"init\":\"fake\"}" "$local_url")
        if [[ "$code" != 401 ]]; then echo "ERROR: local auth test $shop/$action returned $code, expected 401"; exit 1; fi
    done
    code=$(curl --noproxy '*' -sS --max-time 8 -o /dev/null -w '%{http_code}' -H 'Origin: https://vadimskobenko-collab.github.io' -H 'Content-Type: application/json' --data "{\"action\":\"order\",\"shop\":\"$shop\",\"id\":\"00000000-0000-4000-8000-000000000001\"}" "$local_url")
    if [[ "$code" != 400 ]]; then echo "ERROR: missing phone test returned $code, expected 400"; exit 1; fi
    echo "Local authorization and phone validation tests OK: $shop"
done
phase=verify-public
# Verify actual TLS routing once, retrying only while the existing limiter
# replenishes its quota (or Nginx reload completes).
ready=0
for attempt in $(seq 1 8); do
    code=$(curl --noproxy '*' -sS --max-time 8 --resolve "$domain:443:127.0.0.1" -o "$work/public-check.json" -w '%{http_code}' -H 'Origin: https://vadimskobenko-collab.github.io' -H 'Content-Type: application/json' --data '{"action":"config","shop":"gagarin"}' "$url") || code=000
    if [[ "$code" == 200 ]] && check_config < "$work/public-check.json"; then ready=1;break;fi
    echo "Public API check attempt $attempt: HTTP $code"
    sleep 4
done
if [[ "$ready" != 1 ]]; then echo "ERROR: public HTTPS API verification failed"; exit 1; fi
echo "Public HTTPS API OK"
phase=complete
changed=0
echo "CRM PROFILE CONNECTED OK — no orders deleted"
echo "Backup: $backup"

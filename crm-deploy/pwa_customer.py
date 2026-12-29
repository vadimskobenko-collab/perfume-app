"""Independent PWA accounts and atomic orders, using the existing CRM database.

No Telegram identifier is synthesized, and phone matching never claims Telegram orders.
The production wrapper must keep this module disabled until the separate SQL migration,
privacy notice and launch validation are complete. No credentials enter source control.
"""
from contextlib import contextmanager, closing
from datetime import date
from decimal import Decimal
import hashlib
import json
import re
import secrets
import time
import uuid

from psycopg2.extras import Json
from smsru_call import normalize_phone

SHOP_MAP={"gagarin":"gagarin","minina":"by_minina"}
POLICY="pwa-phone-v1-20261225"
TTL=30*86400
TOKEN=re.compile(r"[A-Za-z0-9_-]{43}")
CALL_LOCK=81372120261225
ORDER_KEYS={"id","items","amount","method","set","box","bottle","promo","sampleGiftV3","city","address","comment","phone"}

class PwaError(Exception):
    def __init__(self,status,message):
        super().__init__(message)
        self.status=status
        self.message=message

def fail(status,message):
    raise PwaError(status,message)

def hash_token(t):
    return hashlib.sha256(t.encode("ascii")).hexdigest()

def opaque():
    return secrets.token_urlsafe(32)

def token_hash(t):
    if not isinstance(t,str) or not TOKEN.fullmatch(t):
        fail(401,"Войдите по номеру телефона")
    return hash_token(t)

def text(value,maxlen,required=True):
    if not isinstance(value,str):
        fail(400,"Проверьте заполненные поля")
    v=value.strip()
    if len(v)>maxlen or (required and not v) or any(ord(c)<32 or ord(c)==127 for c in v):
        fail(400,"Проверьте заполненные поля")
    return v

def phone_number(value):
    try:
        return normalize_phone(value)
    except (ValueError,TypeError):
        fail(400,"Введите российский номер телефона")

def order_uuid(value):
    try:
        if not isinstance(value,str):
            raise ValueError()
        return str(uuid.UUID(value))
    except (ValueError,TypeError):
        fail(400,"Неверный номер заявки")

def profile_fields(p):
    if not isinstance(p,dict) or set(p)!={"firstName","lastName","patronymic","birthDate"}:
        fail(400,"Заполните личные данные")
    try:
        birth=date.fromisoformat(p["birthDate"])
        if birth.year<1900 or birth>date.today():
            raise ValueError()
    except (ValueError,TypeError):
        fail(400,"Проверьте дату рождения")
    return {"firstName":text(p["firstName"],100),"lastName":text(p["lastName"],100),
            "patronymic":text(p["patronymic"],100,False),"birthDate":birth.isoformat()}

class PwaCustomer:
    def __init__(self,connect,provider,catalog,quote,clock=time.time):
        self.connect,self.provider,self.catalog,self.quote,self.clock=connect,provider,catalog,quote,clock

    @contextmanager
    def tx(self):
        with closing(self.connect()) as conn:
            with conn,conn.cursor() as cur:
                yield cur

    def legacy_contract(self,c):
        # Validate the existing database without changing or reading personal data.
        c.execute("""SELECT column_name,udt_name,is_nullable,column_default,is_identity,is_generated
            FROM information_schema.columns WHERE table_schema='crm' AND table_name='orders'""")
        cols={row[0]:row[1:] for row in c.fetchall()}
        required={"id":"uuid","shop":"text","payload":"jsonb","detail":"text",
                  "contact_phone":"text","state":"text","cancel_reason":"text","at":"timestamptz",
                  "cancelled_at":"timestamptz"}
        if any(name not in cols or cols[name][0]!=kind for name,kind in required.items()):
            return False
        if any(name not in cols or cols[name][0] not in ("int2","int4","int8","numeric") for name in ("amount","order_no")):
            return False
        if "person" not in cols or cols["person"][1]!="YES":
            return False
        supplied={"id","shop","amount","detail","payload","person","order_no","contact_phone"}
        if any(name not in supplied and v[1]=="NO" and v[2] is None and v[3]!="YES" and v[4]!="ALWAYS"
               for name,v in cols.items()):
            return False
        if cols["at"][2] is None or cols["state"][2] is None:
            return False
        c.execute("SELECT next_no FROM crm.order_number_counter WHERE singleton=true")
        rows=c.fetchall()
        if len(rows)!=1 or not isinstance(rows[0][0],int) or rows[0][0]<1:
            return False
        c.execute("""SELECT has_table_privilege(current_user,'crm.orders','SELECT'),
            has_table_privilege(current_user,'crm.orders','INSERT'),
            has_table_privilege(current_user,'crm.orders','UPDATE'),
            has_table_privilege(current_user,'crm.order_number_counter','SELECT'),
            has_table_privilege(current_user,'crm.order_number_counter','UPDATE')""")
        return all(c.fetchone())

    def ready(self):
        try:
            with self.tx() as c:
                if not self.legacy_contract(c):
                    return False
                c.execute("SELECT id,shop,phone,consent_version,profile FROM crm.pwa_phone_accounts_v1 LIMIT 0")
                c.execute("SELECT id,provider_id,next_poll FROM crm.pwa_call_challenges_v1 LIMIT 0")
                c.execute("SELECT id,account_id,expires FROM crm.pwa_sessions_v1 LIMIT 0")
                c.execute("SELECT order_id,account_id,request_hash FROM crm.pwa_order_owners_v1 LIMIT 0")
                for name in ("pwa_phone_accounts_v1","pwa_call_challenges_v1","pwa_sessions_v1","pwa_order_owners_v1"):
                    for action in ("SELECT","INSERT","UPDATE","DELETE"):
                        c.execute("SELECT has_table_privilege(current_user,%s,%s)",("crm."+name,action))
                        if not c.fetchone()[0]:
                            return False
            return True
        except Exception:
            return False

    def provision(self,migration):
        # Fixed, additive DDL only. Never elevate the CRM database role.
        if self.ready():
            return "ready"
        try:
            with self.tx() as c:
                c.execute("SET LOCAL lock_timeout='2s'")
                c.execute("SET LOCAL statement_timeout='5s'")
                c.execute("SELECT pg_advisory_xact_lock(%s)",(CALL_LOCK+1,))
                if not self.legacy_contract(c):
                    return "legacy_contract_mismatch"
                c.execute("SELECT has_schema_privilege(current_user,'crm','CREATE')")
                if not c.fetchone()[0]:
                    return "schema_owner_required"
                # Caller supplies reviewed migration without transaction boundaries.
                c.execute(migration)
            return "ready" if self.ready() else "storage_check_failed"
        except Exception:
            return "migration_failed"

    def authenticate(self,c,shop,header):
        if not isinstance(header,str) or not header.startswith("Bearer "):
            fail(401,"Войдите по номеру телефона")
        key=token_hash(header[7:])
        c.execute("""SELECT a.id::text,a.phone,a.profile FROM crm.pwa_sessions_v1 s
            JOIN crm.pwa_phone_accounts_v1 a ON a.shop=s.shop AND a.id=s.account_id
            WHERE s.id=%s AND s.shop=%s AND s.expires>%s AND a.consent_version=%s
            FOR SHARE OF s""",(key,shop,int(self.clock()),POLICY))
        row=c.fetchone()
        if row is None:
            fail(401,"Срок входа истёк. Подтвердите телефон")
        return row,key

    def start(self,external,data):
        if set(data)!={"action","shop","phone","accept","version"} or data.get("accept") is not True or data.get("version")!=POLICY:
            fail(400,"Подтвердите условия обработки данных")
        shop=SHOP_MAP[external]
        phone=phone_number(data["phone"])
        now=int(self.clock())
        challenge=opaque()
        key=hash_token(challenge)
        with self.tx() as c:
            c.execute("SELECT pg_advisory_xact_lock(%s)",(CALL_LOCK,))
            c.execute("DELETE FROM crm.pwa_call_challenges_v1 WHERE expires<%s",(now-7*86400,))
            c.execute("DELETE FROM crm.pwa_sessions_v1 WHERE expires<=%s",(now,))
            c.execute("SELECT count(*) FROM crm.pwa_call_challenges_v1 WHERE phone=%s AND expires>%s AND state IN ('starting','pending')",(phone,now))
            if c.fetchone()[0]:
                fail(429,"Проверка уже запрошена. Повторите после её окончания")
            c.execute("SELECT count(*) FROM crm.pwa_call_challenges_v1 WHERE phone=%s AND created>%s",(phone,now-3600))
            if c.fetchone()[0]>=6:
                fail(429,"Слишком много попыток. Попробуйте позже")
            c.execute("SELECT count(*) FROM crm.pwa_call_challenges_v1 WHERE created>%s",(now-3600,))
            if c.fetchone()[0]>=100:
                fail(429,"Сервис временно занят")
            c.execute("""INSERT INTO crm.pwa_call_challenges_v1
                (id,shop,phone,consent_version,created,expires,state)
                VALUES(%s,%s,%s,%s,%s,%s,'starting')""",(key,shop,phone,POLICY,now,now+300))
        try:
            result=self.provider.start(phone)
            pid=result["check_id"]
            dial=result["dial"]
            backup=result.get("backup_dial")
            if not isinstance(pid,str) or not re.fullmatch(r"[0-9]+-[0-9]+",pid) or len(pid)>80:
                raise ValueError()
            if not isinstance(dial,str) or not re.fullmatch(r"\+[1-9][0-9]{6,14}",dial):
                raise ValueError()
            if backup is not None and (not isinstance(backup,str) or not re.fullmatch(r"\+[1-9][0-9]{6,14}",backup)):
                raise ValueError()
            now2=int(self.clock())
            if now2>=now+300:
                raise ValueError()
            with self.tx() as c:
                c.execute("""UPDATE crm.pwa_call_challenges_v1 SET provider_id=%s,state='pending',next_poll=%s
                    WHERE id=%s AND state='starting'""",(pid,now2+5,key))
                if c.rowcount!=1:
                    raise ValueError()
        except Exception:
            with self.tx() as c:
                c.execute("UPDATE crm.pwa_call_challenges_v1 SET state='failed' WHERE id=%s AND state='starting'",(key,))
            fail(503,"Не удалось начать проверку звонком")
        return {"shop":external,"status":"pending","challenge":challenge,"dial":dial,
                "backup_dial":backup,"expires_in":now+300-now2}

    def poll(self,external,data):
        if set(data)!={"action","shop","challenge"}:
            fail(400,"Некорректная проверка")
        key=token_hash(data["challenge"])
        shop=SHOP_MAP[external]
        now=int(self.clock())
        with self.tx() as c:
            c.execute("""SELECT provider_id,state,expires,next_poll FROM crm.pwa_call_challenges_v1
                WHERE id=%s AND shop=%s FOR UPDATE""",(key,shop))
            row=c.fetchone()
            if not row:
                fail(401,"Проверка недоступна")
            if row[1]!="pending" or row[2]<=now:
                return {"shop":external,"status":"expired"}
            if row[3]>now:
                return {"shop":external,"status":"pending"}
            c.execute("UPDATE crm.pwa_call_challenges_v1 SET next_poll=%s WHERE id=%s",(now+15,key))
            pid=row[0]
        try:
            status=self.provider.status(pid)
        except Exception:
            fail(503,"Не удалось получить статус звонка")
        with self.tx() as c:
            now=int(self.clock())
            c.execute("""SELECT state,expires,phone,consent_version FROM crm.pwa_call_challenges_v1
                WHERE id=%s AND shop=%s FOR UPDATE""",(key,shop))
            row=c.fetchone()
            if not row or row[0]!="pending" or row[1]<=now:
                return {"shop":external,"status":"expired"}
            if status=="pending":
                c.execute("UPDATE crm.pwa_call_challenges_v1 SET next_poll=%s WHERE id=%s",(now+5,key))
                return {"shop":external,"status":"pending"}
            if status=="expired":
                c.execute("UPDATE crm.pwa_call_challenges_v1 SET state='expired' WHERE id=%s",(key,))
                return {"shop":external,"status":"expired"}
            if status!="verified" or row[3]!=POLICY:
                fail(503,"Некорректный статус проверки")
            c.execute("""INSERT INTO crm.pwa_phone_accounts_v1(id,shop,phone,consent_version)
                VALUES(%s,%s,%s,%s) ON CONFLICT(shop,phone) DO UPDATE SET
                consent_version=EXCLUDED.consent_version,
                consent_at=CASE WHEN crm.pwa_phone_accounts_v1.consent_version=EXCLUDED.consent_version
                    THEN crm.pwa_phone_accounts_v1.consent_at ELSE now() END
                RETURNING id::text""",(str(uuid.uuid4()),shop,row[2],POLICY))
            account=c.fetchone()[0]
            session=opaque()
            c.execute("INSERT INTO crm.pwa_sessions_v1(id,shop,account_id,expires) VALUES(%s,%s,%s,%s)",
                      (hash_token(session),shop,account,now+TTL))
            c.execute("UPDATE crm.pwa_call_challenges_v1 SET state='consumed' WHERE id=%s",(key,))
        return {"shop":external,"status":"verified","session_token":session}

    def identity(self,external,header):
        with self.tx() as c:
            (aid,phone,profile),_=self.authenticate(c,SHOP_MAP[external],header)
        return {"shop":external,"verifiedPhone":"+"+phone,"profile":profile,"accountId":aid}

    def save_profile(self,external,header,data):
        if set(data)-{"action","shop","profile","expectedProfile"} or not {"action","shop","profile"}<=set(data):
            fail(400,"Некорректные данные")
        profile=profile_fields(data["profile"])
        shop=SHOP_MAP[external]
        with self.tx() as c:
            (aid,phone,_),_=self.authenticate(c,shop,header)
            if "expectedProfile" in data:
                expected=data["expectedProfile"]
                if expected is not None:expected=profile_fields(expected)
                c.execute("UPDATE crm.pwa_phone_accounts_v1 SET profile=%s WHERE shop=%s AND id=%s AND profile IS NOT DISTINCT FROM %s::jsonb",(Json(profile),shop,aid,Json(expected) if expected is not None else None))
                if c.rowcount!=1:fail(409,"Профиль изменён на другом устройстве. Откройте личные данные заново.")
            else:
                c.execute("UPDATE crm.pwa_phone_accounts_v1 SET profile=%s WHERE shop=%s AND id=%s",(Json(profile),shop,aid))
        return {"shop":external,"verifiedPhone":"+"+phone,"profile":profile,"accountId":aid}

    def logout(self,external,header,delete=False):
        shop=SHOP_MAP[external]
        with self.tx() as c:
            (aid,_,_),key=self.authenticate(c,shop,header)
            if delete:
                c.execute("DELETE FROM crm.pwa_phone_accounts_v1 WHERE shop=%s AND id=%s",(shop,aid))
            else:
                c.execute("DELETE FROM crm.pwa_sessions_v1 WHERE shop=%s AND id=%s",(shop,key))
        return {"shop":external,"ok":True}

    def order(self,external,header,data):
        if set(data)-({"shop","action"}|ORDER_KEYS):
            fail(400,"Недопустимые поля заказа")
        shop=SHOP_MAP[external]
        oid=order_uuid(data.get("id"))
        method=data.get("method")
        if method not in ("pickup","ozon"):
            fail(400,"Выберите доступный способ получения")
        city=text(data.get("city",""),100,method=="ozon") if method=="ozon" else ""
        address=text(data.get("address",""),250,method=="ozon") if method=="ozon" else ""
        comment=text(data.get("comment",""),500,False)
        submitted_phone=phone_number(data.get("phone"))
        # Only the existing catalog quote determines the final total, not the client.
        payload={k:data[k] for k in ("items","method","set","box","bottle","promo","sampleGiftV3") if k in data}
        payload["delivery"]={"city":city,"address":address,"comment":comment}
        payload["source"]="pwa"
        try:
            amount=Decimal(str(data["amount"]))
            if type(data["amount"]) not in (int,float) or not amount.is_finite() or amount!=amount.to_integral_value() or not 0<=amount<=10000000 or (amount==0 and data.get('promo')!='BLOGER'):
                raise ValueError()
            fingerprint=hashlib.sha256(json.dumps([payload,int(amount),submitted_phone],sort_keys=True,ensure_ascii=False,allow_nan=False,separators=(",",":")).encode()).hexdigest()
        except (ValueError,TypeError,KeyError,ArithmeticError):
            fail(400,"Некорректная сумма или состав заказа")
        def existing(c,aid):
            c.execute("""SELECT o.shop,o.state,o.order_no,x.account_id::text,x.request_hash
                FROM crm.orders o LEFT JOIN crm.pwa_order_owners_v1 x ON x.order_id=o.id
                WHERE o.id=%s""",(oid,))
            row=c.fetchone()
            if row is None:
                return None
            if row[0]!=shop or row[3]!=aid or row[4]!=fingerprint:
                fail(409,"Номер заявки уже использован")
            return {"shop":external,"id":oid,"state":row[1],"orderNo":str(row[2]).zfill(6)}
        with self.tx() as c:
            (aid,phone,profile),_=self.authenticate(c,shop,header)
            if phone!=submitted_phone or not profile:
                fail(400,"Подтвердите телефон и заполните профиль")
            previous=existing(c,aid)
            if previous is not None:
                return previous
        try:
            catalog=self.catalog(shop)
        except Exception:
            fail(503,"Каталог временно недоступен")
        quote_data={k:data[k] for k in ("items","amount","method","set","box","bottle","promo","sampleGiftV3") if k in data}
        total,detail=self.quote(quote_data,catalog,shop)
        if Decimal(str(total))!=amount:
            fail(409,"Цена заказа изменилась")
        with self.tx() as c:
            (current,phone,profile),_=self.authenticate(c,shop,header)
            if current!=aid or phone!=submitted_phone or not profile:
                fail(401,"Войдите заново")
            # Same counter lock and sequence as every Telegram order.
            c.execute("SELECT next_no FROM crm.order_number_counter WHERE singleton=true FOR UPDATE")
            row=c.fetchone()
            if not row:
                fail(503,"Нумерация заказов недоступна")
            number=row[0]
            previous=existing(c,aid)
            if previous is not None:
                return previous
            buyer=" ".join(profile[k] for k in ("lastName","firstName","patronymic") if profile.get(k))
            info=["Покупатель: "+buyer,"Самовывоз" if method=="pickup" else "ПВЗ Ozon: "+city+", "+address]
            if comment:
                info.append("Комментарий: "+comment)
            detail=detail+"; "+"; ".join(info)
            c.execute("""INSERT INTO crm.orders(id,shop,amount,detail,payload,person,order_no,contact_phone)
                VALUES(%s,%s,%s,%s,%s,NULL,%s,%s)""",(oid,shop,int(amount),detail,Json(payload),number,phone))
            c.execute("INSERT INTO crm.pwa_order_owners_v1(order_id,shop,account_id,request_hash) VALUES(%s,%s,%s,%s)",(oid,shop,aid,fingerprint))
            c.execute("UPDATE crm.order_number_counter SET next_no=next_no+1 WHERE singleton=true")
        return {"shop":external,"id":oid,"state":"new","orderNo":str(number).zfill(6)}

    def history(self,external,header):
        shop=SHOP_MAP[external]
        with self.tx() as c:
            (aid,_,_),_=self.authenticate(c,shop,header)
            c.execute("""SELECT o.id::text,o.at,o.amount,o.detail,o.state,o.payload,o.order_no,o.cancel_reason,o.cancelled_at
                FROM crm.orders o JOIN crm.pwa_order_owners_v1 x ON x.order_id=o.id AND x.shop=o.shop
                WHERE x.shop=%s AND x.account_id=%s AND o.at>=to_timestamp(1798103774.291)
                ORDER BY o.at DESC LIMIT 101""",(shop,aid))
            rows=c.fetchall()
        out=[]
        for oid,at,amount,detail,state,payload,number,reason,ct in rows[:100]:
            item={k:payload[k] for k in ("items","method","set","box","bottle","promo","sampleGiftV3","delivery") if k in payload}
            item.update(id=oid,at=int(at.timestamp()*1000),amount=float(amount),detail=detail,state=state,orderNo=str(number).zfill(6),cancelReason=reason,cancelledAt=int(ct.timestamp()*1000) if ct else None)
            out.append(item)
        return {"shop":external,"orders":out,"truncated":len(rows)>100}

    def cancel(self,external,header,data):
        if set(data)!={"action","shop","id","reason"}:
            fail(400,"Некорректная заявка")
        shop=SHOP_MAP[external]
        reason=text(data["reason"],250)
        oid=order_uuid(data["id"])
        with self.tx() as c:
            (aid,_,_),_=self.authenticate(c,shop,header)
            c.execute("""UPDATE crm.orders o SET state='cancelled',cancel_reason=%s,cancelled_at=now()
                FROM crm.pwa_order_owners_v1 x WHERE o.id=x.order_id AND o.shop=x.shop
                AND x.shop=%s AND x.account_id=%s AND o.id=%s AND o.state IN ('new','confirmed','assembling')
                RETURNING o.id::text,o.state""",(reason,shop,aid,oid))
            row=c.fetchone()
            if not row:
                fail(409,"Заказ недоступен для отмены")
        return {"shop":external,"id":row[0],"state":row[1]}

    def dispatch(self,data,header):
        external=data.get("shop")
        if external not in SHOP_MAP:
            fail(400,"Неизвестный магазин")
        action=data.get("action")
        if action=="pwa_call_start_v1":
            return self.start(external,data)
        if action=="pwa_call_status_v1":
            return self.poll(external,data)
        if action=="pwa_profile_v1":
            return self.save_profile(external,header,data)
        if action=="pwa_order_v1":
            return self.order(external,header,data)
        if action=="pwa_cancel_v1":
            return self.cancel(external,header,data)
        if set(data)!={"action","shop"} and not (action=="pwa_delete_v1" and set(data)=={"action","shop","confirm"} and data["confirm"] is True):
            fail(400,"Некорректный запрос")
        if action=="pwa_identity_v1":
            return self.identity(external,header)
        if action=="pwa_history_v1":
            return self.history(external,header)
        if action=="pwa_logout_v1":
            return self.logout(external,header)
        if action=="pwa_delete_v1" and data.get("confirm") is True:
            return self.logout(external,header,True)
        fail(403,"Действие недоступно")

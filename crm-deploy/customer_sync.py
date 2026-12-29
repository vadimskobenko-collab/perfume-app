"""Opt-in cross-channel customer account linking and scoped state.
The Telegram identity route MUST authenticate signed initData before returning active.
Phone ownership is verified by the existing PWA bearer session, not a supplied number.
"""
import hashlib
import json
import re
import secrets
import time
import uuid
from datetime import date
from urllib.parse import parse_qsl
from psycopg2.extras import Json

SHOPS={"gagarin":"gagarin","minina":"by_minina"}
RESOURCES=("favorites","cart","points")
ID=re.compile(r"[A-Za-z0-9_-]{1,80}")
TOKEN=re.compile(r"[A-Za-z0-9_-]{43}")
RESET=1798103774.291

class SyncError(Exception):
    def __init__(self,status,message):
        super().__init__(message)
        self.status=status
        self.message=message

def deny(status,message):
    raise SyncError(status,message)

def phone(v):
    if not isinstance(v,str):return None
    d=re.sub(r"[^0-9]","",v)
    if len(d)==11 and d[0] in "78":return "7"+d[1:]
    return None

def digest(v):
    return hashlib.sha256(v.encode("ascii")).hexdigest()

def verified_telegram(legacy,external,init,header):
    if not isinstance(init,str) or not 1<=len(init)<=16000:
        deny(401,"Откройте магазин через Telegram")
    # Reject ambiguous form fields before passing the exact signed payload to legacy.
    try:
        pairs=parse_qsl(init,strict_parsing=True,max_num_fields=40)
        values=dict(pairs)
        if len(pairs)!=len(values):raise ValueError()
        user=json.loads(values["user"])
        uid=user["id"]
        auth=int(values["auth_date"])
        if type(uid) is not int or not 0<uid<2**53 or not -60<=time.time()-auth<=86400:raise ValueError()
        if not re.fullmatch(r"[a-fA-F0-9]{64}",values["hash"]):raise ValueError()
    except (ValueError,TypeError,KeyError,AttributeError):
        deny(401,"Откройте магазин заново через Telegram")
    status=legacy(dict(action="identity",shop=external,init=init),header)
    if not isinstance(status,dict) or status.get("ok") is not True or status.get("active") is not True or not isinstance(status.get("profile"),dict):
        deny(403,"Сначала подключите личный кабинет Telegram")
    # The legacy route owns HMAC validation with the store-specific bot secret.
    # Never use this parsed identifier before the legacy call succeeds.
    return uid,status

def clean_profile(p):
    if not isinstance(p,dict):deny(400,"Проверьте профиль")
    result={}
    for key in ("firstName","lastName","patronymic"):
        v=p.get(key,"")
        if not isinstance(v,str) or len(v.strip())>100 or (key!="patronymic" and not v.strip()) or any(ord(c)<32 for c in v):
            deny(400,"Проверьте личные данные")
        result[key]=v.strip()
    try:
        b=date.fromisoformat(p["birthDate"])
        if b.year<1900 or b>date.today():raise ValueError()
    except (TypeError,ValueError,KeyError):
        deny(400,"Проверьте дату рождения")
    result["birthDate"]=b.isoformat()
    return result

def clean_state(resource,value):
    def ident(x):return isinstance(x,str) and bool(ID.fullmatch(x))
    if resource=="favorites":
        if not isinstance(value,list) or len(value)>500 or not all(ident(x) for x in value):deny(400,"Некорректное избранное")
        return list(dict.fromkeys(value))
    if resource=="points":
        if not isinstance(value,list) or len(value)>5:deny(400,"Не более пяти ПВЗ")
        seen=set();out=[]
        for p in value:
            if not isinstance(p,dict) or set(p)-{"id","city","address","phone"} or not ident(p.get("id")) or p["id"] in seen:deny(400,"Некорректный ПВЗ")
            seen.add(p["id"]);item={"id":p["id"]}
            for k,lim in (("city",100),("address",250),("phone",22)):
                v=p.get(k,"")
                if not isinstance(v,str) or len(v)>lim or any(ord(c)<32 for c in v) or (k!="phone" and not v.strip()):deny(400,"Проверьте адрес ПВЗ")
                item[k]=v.strip()
            if item["phone"] and not phone(item["phone"]):deny(400,"Проверьте телефон ПВЗ")
            out.append(item)
        return out
    if resource=="cart":
        if not isinstance(value,dict) or set(value)-{"cart","samples","slots","choices","gift","promo"} or not {"cart","samples","slots","choices"}<=set(value):deny(400,"Некорректная корзина")
        out={}
        for k,lim in (("cart",1000),("samples",100)):
            d=value[k]
            if not isinstance(d,dict) or len(d)>200 or any(not ident(i) or type(q) is not int or not 0<q<=lim for i,q in d.items()):deny(400,"Некорректное количество")
            out[k]=d
        slots=value["slots"]
        if not isinstance(slots,list) or len(slots)!=3 or any(s is not None and not ident(s) for s in slots):deny(400,"Некорректный набор")
        out["slots"]=slots
        choices=value["choices"]
        if not isinstance(choices,dict) or set(choices)-{"box","bottle"}:deny(400,"Некорректный набор")
        for k,v in choices.items():
            allowed={"box":("Красный","Чёрный","Болотный"),"bottle":("Белый","Чёрный","Серебро")}
            if v not in allowed[k]:deny(400,"Некорректный цвет")
        out["choices"]=choices
        gift=value.get("gift")
        if gift is not None and not ident(gift):deny(400,"Некорректный пробник")
        out["gift"]=gift
        promo=value.get("promo")
        if promo is not None:
            if not isinstance(promo,dict) or set(promo)!={"code","set"} or not isinstance(promo["code"],str) or not re.fullmatch(r"[A-Z0-9]{1,32}",promo["code"]) or type(promo["set"]) is not bool:
                deny(400,"Некорректный промокод")
            promo=dict(code=promo["code"],set=promo["set"])
        out["promo"]=promo
        return out
    deny(400,"Неизвестный раздел")

def storage_ready(instance):
    try:
        with instance.tx() as c:
            c.execute("SELECT shop,account_id,telegram_id,challenge_hash,challenge_until,linked_at FROM crm.customer_sync_links_v1 LIMIT 0")
            c.execute("SELECT shop,account_id,resource,revision,value FROM crm.customer_sync_state_v1 LIMIT 0")
            c.execute("SELECT has_table_privilege(current_user,'crm.customer_sync_links_v1','SELECT,INSERT,UPDATE,DELETE'),has_table_privilege(current_user,'crm.customer_sync_state_v1','SELECT,INSERT,UPDATE,DELETE')")
            return all(c.fetchone())
    except Exception:return False

def lock(c,shop,aid):
    c.execute("SELECT pg_advisory_xact_lock(hashtextextended(%s,0))",("customer-sync:"+shop+":"+aid,))

def by_tg(c,shop,uid):
    c.execute("""SELECT a.id::text,a.phone,a.profile FROM crm.customer_sync_links_v1 l
        JOIN crm.pwa_phone_accounts_v1 a ON a.shop=l.shop AND a.id=l.account_id
        WHERE l.shop=%s AND l.telegram_id=%s""",(shop,uid))
    return c.fetchone()

def by_pwa(c,shop,aid):
    c.execute("SELECT telegram_id FROM crm.customer_sync_links_v1 WHERE shop=%s AND account_id=%s",(shop,aid))
    row=c.fetchone()
    return row[0] if row else None

def read_state(c,shop,aid):
    c.execute("SELECT resource,revision,value FROM crm.customer_sync_state_v1 WHERE shop=%s AND account_id=%s",(shop,aid))
    return {k:{"revision":int(r),"value":v} for k,r,v in c.fetchall()}

def write_state(c,shop,aid,resource,revision,value):
    value=clean_state(resource,value)
    if type(revision) is not int or not 0<=revision<2**53:deny(400,"Некорректная версия")
    lock(c,shop,aid)
    c.execute("SELECT revision,value FROM crm.customer_sync_state_v1 WHERE shop=%s AND account_id=%s AND resource=%s FOR UPDATE",(shop,aid,resource))
    row=c.fetchone();actual=int(row[0]) if row else 0
    if actual!=revision:return {"conflict":True,"revision":actual,"value":row[1] if row else None}
    c.execute("""INSERT INTO crm.customer_sync_state_v1(shop,account_id,resource,revision,value)
        VALUES(%s,%s,%s,%s,%s) ON CONFLICT(shop,account_id,resource) DO UPDATE
        SET revision=EXCLUDED.revision,value=EXCLUDED.value,updated_at=now()""",(shop,aid,resource,actual+1,Json(value)))
    return {"conflict":False,"revision":actual+1,"value":value}

def history(c,shop,aid,uid):
    c.execute("""SELECT o.id::text,o.at,o.amount,o.detail,o.state,o.payload,o.order_no,o.cancel_reason,o.cancelled_at
        FROM crm.orders o LEFT JOIN crm.pwa_order_owners_v1 x ON x.shop=o.shop AND x.order_id=o.id
        WHERE o.shop=%s AND o.at>=to_timestamp(%s)
          AND (x.account_id=%s::uuid OR (%s::text IS NOT NULL AND o.person::text=%s::text))
        ORDER BY o.at DESC,o.id DESC LIMIT 101""",(shop,RESET,aid,str(uid) if uid else None,str(uid) if uid else None))
    rows=c.fetchall();out=[]
    for oid,at,amount,detail,state,payload,number,reason,ct in rows[:100]:
        payload=payload if isinstance(payload,dict) else {}
        item={k:payload[k] for k in ("items","method","set","box","bottle","promo","sampleGiftV3","delivery") if k in payload}
        item.update(id=oid,at=int(at.timestamp()*1000),amount=float(amount),detail=detail,state=state,orderNo=str(number).zfill(6),cancelReason=reason,cancelledAt=int(ct.timestamp()*1000) if ct else None)
        out.append(item)
    return dict(orders=out,truncated=len(rows)>100)

def cancel(c,shop,aid,uid,data):
    try:oid=str(uuid.UUID(data.get("id","")))
    except (ValueError,TypeError,AttributeError):deny(400,"Некорректный заказ")
    reason=data.get("reason")
    if not isinstance(reason,str) or not 1<=len(reason.strip())<=250 or any(ord(x)<32 for x in reason):deny(400,"Укажите причину отмены")
    c.execute("""UPDATE crm.orders o SET state='cancelled',cancel_reason=%s,cancelled_at=now()
        WHERE o.shop=%s AND o.id=%s AND o.at>=to_timestamp(%s)
          AND o.state IN ('new','confirmed','assembling')
          AND ((%s::text IS NOT NULL AND o.person::text=%s::text) OR EXISTS (
             SELECT 1 FROM crm.pwa_order_owners_v1 x WHERE x.shop=o.shop AND x.order_id=o.id AND x.account_id=%s::uuid))
        RETURNING o.id::text,o.state,o.cancel_reason,o.cancelled_at""",(reason.strip(),shop,oid,RESET,str(uid) if uid else None,str(uid) if uid else None,aid))
    row=c.fetchone()
    if not row:deny(409,"Заказ недоступен для отмены")
    return dict(id=row[0],state=row[1],cancelReason=row[2],cancelledAt=int(row[3].timestamp()*1000))

def execute(data,header,legacy,instance,enabled):
    action=data.get("action") if isinstance(data,dict) else None
    external=data.get("shop") if isinstance(data,dict) else None
    if action=="config":
        result=legacy(data,header)
        if external in SHOPS and isinstance(result,dict):
            try:ready=bool(enabled and storage_ready(instance()))
            except Exception:ready=False
            return dict(result,customerSyncV1=ready,customerSyncCartPromoV2=ready,customerSyncProfileCasV2=ready,sampleVolumeRuleV2=True)
        return result
    new=isinstance(action,str) and action.startswith("customer_sync_")
    linked_route=action in ("identity","history","customer_cancel","account_enable","account_disable","pwa_history_v1","pwa_cancel_v1")
    if not (new or linked_route) or external not in SHOPS:return legacy(data,header)
    # Feature is additive and fails closed before touching any existing account.
    try:app=instance() if enabled else None;available=bool(app and storage_ready(app))
    except Exception:available=False
    if not available:
        if new:deny(503,"Синхронизация пока недоступна")
        return legacy(data,header)
    shop=SHOPS[external]
    is_tg="init" in data
    # Link operations never accept both authentication modes or client-supplied user IDs.
    if new:
        fields={
          "customer_sync_status_v1":set(),
          "customer_sync_issue_v1":set(),
          "customer_sync_accept_v1":{"code"},
          "customer_sync_unlink_v1":set(),
          "customer_sync_read_v1":set(),
          "customer_sync_write_v1":{"resource","revision","value"}
        }
        if action not in fields or set(data)!={"action","shop"}|fields[action]|({"init"} if is_tg else set()):deny(400,"Некорректные параметры синхронизации")
        if is_tg and isinstance(header,str) and header.startswith("Bearer "):deny(400,"Используйте один способ входа")
        if action=="customer_sync_issue_v1" and is_tg:deny(403,"Получите код в приложении")
        if action=="customer_sync_accept_v1" and not is_tg:deny(403,"Откройте личный кабинет Telegram")
    if linked_route and action.startswith("pwa_") and is_tg:return legacy(data,header)
    if linked_route and not action.startswith("pwa_") and not is_tg:return legacy(data,header)
    if is_tg:
        # Legacy account enable/disable may also create a new account. Do not require
        # an already active account for normal, unlinked Telegram operations.
        if action in ("account_enable","account_disable","identity","history","customer_cancel"):
            try:uid,status=verified_telegram(legacy,external,data.get("init"),header)
            except SyncError:return legacy(data,header)
        else:uid,status=verified_telegram(legacy,external,data.get("init"),header)
    else:uid,status=None,None
    with app.tx() as c:
        if is_tg:row=by_tg(c,shop,uid)
        else:
            try:row,_=app.authenticate(c,shop,header)
            except app.error_type as exc:deny(exc.status,exc.message)
            uid=by_pwa(c,shop,row[0])
        if row and action!="customer_sync_accept_v1":
            lock(c,shop,row[0])
            if is_tg:
                before=row[0];row=by_tg(c,shop,uid)
                if row and row[0]!=before:deny(409,"Связь кабинета изменилась. Повторите запрос")
            else:uid=by_pwa(c,shop,row[0])
        if action=="customer_sync_issue_v1":
            aid,verified,profile=row
            if not profile:deny(403,"Заполните профиль")
            lock(c,shop,aid)
            if by_pwa(c,shop,aid):return dict(shop=external,linked=True)
            code=secrets.token_urlsafe(32)
            c.execute("""INSERT INTO crm.customer_sync_links_v1(shop,account_id,challenge_hash,challenge_until)
              VALUES(%s,%s,%s,now()+interval '10 minutes')
              ON CONFLICT(shop,account_id) DO UPDATE SET challenge_hash=EXCLUDED.challenge_hash,challenge_until=EXCLUDED.challenge_until
              WHERE crm.customer_sync_links_v1.telegram_id IS NULL""",(shop,aid,digest(code)))
            return dict(shop=external,linked=False,code=code,expiresIn=600)
        if action=="customer_sync_accept_v1":
            code=data["code"]
            if not isinstance(code,str) or not TOKEN.fullmatch(code):deny(400,"Проверьте код привязки")
            c.execute("""SELECT l.account_id::text,a.phone,a.profile FROM crm.customer_sync_links_v1 l
              JOIN crm.pwa_phone_accounts_v1 a ON a.shop=l.shop AND a.id=l.account_id
              WHERE l.shop=%s AND l.challenge_hash=%s AND l.challenge_until>now() AND l.telegram_id IS NULL""",(shop,digest(code)))
            target=c.fetchone()
            if not target:deny(409,"Код истёк или уже использован")
            aid,verified,profile=target
            if not profile or phone(status["profile"].get("phone"))!=verified:deny(409,"Номера телефона в двух кабинетах должны совпадать")
            lock(c,shop,aid)
            c.execute("SELECT pg_advisory_xact_lock(hashtextextended(%s,0))",("customer-sync-tg:"+shop+":"+str(uid),))
            previous=by_tg(c,shop,uid)
            if previous and previous[0]!=aid:deny(409,"Telegram уже связан с другим кабинетом")
            c.execute("""UPDATE crm.customer_sync_links_v1 SET telegram_id=%s,linked_at=now(),challenge_hash=NULL,challenge_until=NULL
              WHERE shop=%s AND account_id=%s AND challenge_hash=%s AND challenge_until>now() AND telegram_id IS NULL
              RETURNING account_id""",(uid,shop,aid,digest(code)))
            if not c.fetchone():deny(409,"Код истёк или уже использован")
            return dict(shop=external,linked=True)
        if action=="customer_sync_status_v1":return dict(shop=external,linked=bool(row and uid))
        if not row:
            if new:deny(409,"Свяжите кабинеты")
            return legacy(data,header)
        aid,verified,profile=row
        if new:
            if action=="customer_sync_unlink_v1":
                lock(c,shop,aid)
                c.execute("DELETE FROM crm.customer_sync_links_v1 WHERE shop=%s AND account_id=%s",(shop,aid))
                return dict(shop=external,linked=False)
            if action=="customer_sync_read_v1":return dict(shop=external,linked=bool(uid),state=read_state(c,shop,aid),identity=dict(accountId=aid,verifiedPhone="+"+verified,profile=profile))
            if action=="customer_sync_write_v1":return dict(shop=external,**write_state(c,shop,aid,data["resource"],data["revision"],data["value"]))
        if not uid:return legacy(data,header)
        if is_tg and action=="account_disable":
            # Revoke sharing first; a failed legacy update must never preserve access after revocation.
            c.execute("DELETE FROM crm.customer_sync_links_v1 WHERE shop=%s AND account_id=%s",(shop,aid))
        elif is_tg and action=="account_enable":
            submitted=data.get("profile")
            if not isinstance(submitted,dict) or phone(submitted.get("phone"))!=verified:deny(409,"Для смены номера сначала отключите связь с приложением")
            updated=clean_profile(submitted)
            c.execute("SELECT profile FROM crm.pwa_phone_accounts_v1 WHERE shop=%s AND id=%s FOR UPDATE",(shop,aid))
            current=c.fetchone()[0]
            if "expectedProfile" in data and clean_profile(data["expectedProfile"])!=current:
                deny(409,"Профиль изменён на другом устройстве. Откройте личные данные заново.")
            result=legacy({k:v for k,v in data.items() if k!="expectedProfile"},header)
            if not isinstance(result,dict) or result.get("active") is not True: return result
            c.execute("UPDATE crm.pwa_phone_accounts_v1 SET profile=%s WHERE shop=%s AND id=%s",(Json(updated),shop,aid))
            return result
        elif action=="identity" and is_tg:
            return dict(status,profile=dict(profile,phone=verified) if profile else status["profile"])
        elif action in ("history","pwa_history_v1"):
            result=history(c,shop,aid,uid)
            if is_tg:result=dict(status,**result,profile=dict(profile,phone=verified) if profile else status["profile"])
            return dict(result,shop=external)
        elif action in ("customer_cancel","pwa_cancel_v1"):
            return dict(shop=external,**cancel(c,shop,aid,uid,data))
    return legacy(data,header)

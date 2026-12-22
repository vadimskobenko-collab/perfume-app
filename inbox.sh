#!/bin/bash
set -Eeuo pipefail
umask 077
[[ $EUID -eq 0 ]] || { echo 'Run as root'; exit 1; }
app=/opt/perfume-crm-orders
backup=$(mktemp -d /var/backups/perfume-crm/inbox-XXXXXXXX)
cp -a "$app/orders.py" "$backup/orders.py"
runuser -u postgres -- pg_dump -Fc perfume_crm > "$backup/database.dump"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
python3 - "$app/orders.py" "$work/orders.py" <<'PY'
from pathlib import Path
import sys
s=Path(sys.argv[1]).read_text()
def replace(a,b):
 global s
 if s.count(a)!=1: raise SystemExit('Unexpected CRM version: '+a[:65])
 s=s.replace(a,b)
if '"inbox":True' not in s:
 replace('"orderPhoneRequired":True,','"orderPhoneRequired":True,"inbox":True,')
 replace('"identity":{"action","shop","init"},','"identity":{"action","shop","init"},\n        "inbox":{"action","shop","init"},\n        "inbox_read":{"action","shop","init","ids"},')
 replace('    if action=="promo_quote":','''    if action in ("inbox","inbox_read"):
        try:
            uid,_,_=verified(data.get("init"),shop)
        except AuthError:
            raise Bad(401,"Reopen Telegram Mini App") from None
        with closing(psycopg2.connect(dbname="perfume_crm",connect_timeout=3)) as conn:
            with conn,conn.cursor() as cur:
                cur.execute("SELECT account_consent_at,account_policy_version FROM crm.store_people WHERE shop=%s AND telegram_id=%s FOR UPDATE",(shop,uid))
                consent=cur.fetchone()
                if not consent or not consent[0] or consent[1]!=POLICY_VERSION:
                    raise Bad(401,"Account consent required")
                if action=="inbox_read":
                    ids=data.get("ids")
                    if not isinstance(ids,list) or len(ids)>100 or any(type(i) is not int or not 0<i<2**53 for i in ids):
                        raise Bad(400,"Invalid notification IDs")
                    cur.execute("""UPDATE crm.customer_inbox n SET read_at=COALESCE(read_at,now())
                        FROM crm.orders o WHERE n.shop=%s AND n.person=%s AND n.id=ANY(%s::bigint[])
                        AND o.shop=n.shop AND o.id=n.order_id AND o.person=n.person""",(shop,uid,ids))
                cur.execute("""SELECT n.id,n.order_id::text,n.order_no,n.state,n.method,n.reason,n.created_at,n.read_at
                    FROM crm.customer_inbox n JOIN crm.orders o ON o.id=n.order_id AND o.shop=n.shop AND o.person=n.person
                    WHERE n.shop=%s AND n.person=%s ORDER BY n.id DESC LIMIT 100""",(shop,uid))
                items=[dict(id=i,orderId=oid,orderNo=str(no).zfill(6) if no else oid[:8].upper(),state=state,method=method,reason=reason,at=int(at.timestamp()*1000),read=read is not None) for i,oid,no,state,method,reason,at,read in cur.fetchall()]
                return {"items":items,"unread":sum(not i["read"] for i in items)}
    if action=="promo_quote":''')
 old='STATES={"new","confirmed","sent","done","cancelled"}'
 new='STATES={"new","confirmed","assembling","ready","sent","done","cancelled"}'
 if old in s: replace(old,new)
 elif new not in s: raise SystemExit('Unknown states')
 anchor='            return {"people":people,"orders":orders,"jobs":[],"mail":False}'
 replace(anchor,'''            cur.execute("SELECT DISTINCT ON (order_id) order_id::text,read_at IS NOT NULL FROM crm.customer_inbox WHERE shop=%s ORDER BY order_id,id DESC",(shop,))
            inbox_results=dict(cur.fetchall())
            for order in orders:
                order["notification"]="read" if inbox_results.get(order["id"]) is True else "inbox" if order["id"] in inbox_results else ""
            return {"people":people,"orders":orders,"jobs":[],"mail":False}''')
compile(s,sys.argv[2],'exec')
Path(sys.argv[2]).write_text(s)
PY
runuser -u postgres -- psql -X -v ON_ERROR_STOP=1 -d perfume_crm <<'SQL'
BEGIN;
CREATE TABLE IF NOT EXISTS crm.customer_inbox(
 id bigserial PRIMARY KEY, shop text NOT NULL, order_id uuid NOT NULL,
 person bigint NOT NULL, order_no bigint, state text NOT NULL,
 method text, reason text, created_at timestamptz NOT NULL DEFAULT now(), read_at timestamptz
);
REVOKE ALL ON crm.customer_inbox FROM PUBLIC;
GRANT SELECT,INSERT,UPDATE,DELETE ON crm.customer_inbox TO crm_orders;
GRANT USAGE,SELECT ON SEQUENCE crm.customer_inbox_id_seq TO crm_orders;
CREATE INDEX IF NOT EXISTS customer_inbox_lookup ON crm.customer_inbox(shop,person,id DESC);
CREATE OR REPLACE FUNCTION crm.capture_inbox() RETURNS trigger LANGUAGE plpgsql AS $fn$
BEGIN
 IF TG_OP='DELETE' THEN
   DELETE FROM crm.customer_inbox WHERE shop=OLD.shop AND order_id=OLD.id;
   RETURN OLD;
 END IF;
 IF TG_OP='UPDATE' THEN
   IF NEW.person IS DISTINCT FROM OLD.person THEN
      DELETE FROM crm.customer_inbox WHERE shop=OLD.shop AND order_id=OLD.id;
   END IF;
   IF NEW.state IS NOT DISTINCT FROM OLD.state THEN RETURN NEW; END IF;
 END IF;
 IF NEW.person IS NOT NULL THEN
   INSERT INTO crm.customer_inbox(shop,order_id,person,order_no,state,method,reason)
   VALUES(NEW.shop,NEW.id,NEW.person,NEW.order_no,NEW.state,NEW.payload->>'method',NEW.cancel_reason);
 END IF;
 RETURN NEW;
END;
$fn$;
DROP TRIGGER IF EXISTS customer_inbox_capture ON crm.orders;
CREATE TRIGGER customer_inbox_capture AFTER INSERT OR UPDATE OF state,person OR DELETE ON crm.orders
 FOR EACH ROW EXECUTE FUNCTION crm.capture_inbox();
DO $fn$
DECLARE c record;
BEGIN
 FOR c IN SELECT conname,pg_get_constraintdef(oid) AS def FROM pg_constraint WHERE conrelid='crm.orders'::regclass AND contype='c' AND pg_get_constraintdef(oid) LIKE '%state%' LOOP
   IF c.def NOT LIKE '%confirmed%' OR c.def NOT LIKE '%cancelled%' THEN RAISE EXCEPTION 'Unexpected state constraint'; END IF;
   EXECUTE format('ALTER TABLE crm.orders DROP CONSTRAINT %I',c.conname);
 END LOOP;
 ALTER TABLE crm.orders ADD CONSTRAINT orders_inbox_state_check CHECK(state IN ('new','confirmed','assembling','ready','sent','done','cancelled'));
END;
$fn$;
COMMIT;
SQL
install -m 0644 "$work/orders.py" "$app/orders.py"
if ! systemctl restart perfume-crm-orders.service; then
 cp -a "$backup/orders.py" "$app/orders.py"
 systemctl restart perfume-crm-orders.service
 exit 1
fi
ok=0
for attempt in $(seq 1 10); do
 if curl --noproxy '*' -fsS --max-time 4 -H 'Origin: https://vadimskobenko-collab.github.io' -H 'Content-Type: application/json' --data '{"action":"config","shop":"gagarin"}' http://127.0.0.1:8768/api > "$work/config-check.json" && python3 -c 'import json,sys; assert json.load(sys.stdin)["inbox"] is True' < "$work/config-check.json"; then ok=1;break;fi
 sleep 1
done
if [[ "$ok" != 1 ]]; then cp -a "$backup/orders.py" "$app/orders.py";systemctl restart perfume-crm-orders.service;exit 1;fi
for shop in gagarin by_minina; do
 for action in inbox inbox_read; do
 code=$(curl --noproxy '*' -sS --max-time 5 -o /dev/null -w '%{http_code}' -H 'Origin: https://vadimskobenko-collab.github.io' -H 'Content-Type: application/json' --data "{\"action\":\"$action\",\"shop\":\"$shop\",\"init\":\"fake\"}" http://127.0.0.1:8768/api)
 [[ "$code" == 401 ]] || { echo "Auth check failed: $shop/$action ($code)"; exit 1; }
 done
done
echo 'CRM INBOX CONNECTED OK — no bot tokens, no orders deleted'
echo "Backup: $backup"

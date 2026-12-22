#!/bin/bash
set -Eeuo pipefail
umask 077
[[ $EUID -eq 0 ]] || { echo 'Run as root'; exit 1; }
app=/opt/perfume-crm-orders
cfg=/etc/perfume-crm-history
backup=$(mktemp -d /var/backups/perfume-crm/notifications-XXXXXXXX)
cp -a "$app/orders.py" "$backup/orders.py"
runuser -u postgres -- pg_dump -Fc perfume_crm > "$backup/database.dump"
# Tokens are entered locally, never committed or printed. Validate bot IDs before installation.
python3 - "$cfg" <<'PY'
import getpass,json,urllib.request,sys,os,re
from pathlib import Path
cfg=Path(sys.argv[1])
ids=json.loads((cfg/'config.json').read_text())['bot_ids']
target=cfg/'notification-tokens.json'
tokens=json.loads(target.read_text()) if target.exists() else {}
for shop in ('gagarin','by_minina'):
    token=tokens.get(shop) or getpass.getpass('BotFather token for '+shop+': ')
    if not re.fullmatch(r'[0-9]+:[A-Za-z0-9_-]+',token) or token.split(':')[0]!=str(ids[shop]):
        sys.exit('Token does not match configured bot: '+shop)
    try:
        with urllib.request.urlopen('https://api.telegram.org/bot'+token+'/getMe',timeout=10) as res:
            result=json.load(res)
        assert result['ok'] and str(result['result']['id'])==str(ids[shop])
    except Exception:
        sys.exit('Telegram token verification failed: '+shop)
    tokens[shop]=token
tmp=target.with_suffix('.tmp')
tmp.write_text(json.dumps(tokens))
os.chmod(tmp,0o600)
os.replace(tmp,target)
PY
chown root:crm_orders "$cfg/notification-tokens.json"
chmod 0640 "$cfg/notification-tokens.json"
runuser -u postgres -- psql -X -v ON_ERROR_STOP=1 -d perfume_crm <<'SQL'
BEGIN;
CREATE TABLE IF NOT EXISTS crm.order_notifications (
 id bigserial PRIMARY KEY, shop text NOT NULL, order_id uuid NOT NULL,
 state text NOT NULL, recipient bigint, order_no bigint, method text, reason text,
 result text NOT NULL DEFAULT 'waiting', created_at timestamptz NOT NULL DEFAULT now(),
 finished_at timestamptz
);
REVOKE ALL ON crm.order_notifications FROM PUBLIC;
GRANT SELECT,INSERT,UPDATE ON crm.order_notifications TO crm_orders;
GRANT USAGE,SELECT ON SEQUENCE crm.order_notifications_id_seq TO crm_orders;
CREATE INDEX IF NOT EXISTS order_notifications_lookup ON crm.order_notifications(shop,order_id,id DESC);
CREATE OR REPLACE FUNCTION crm.queue_order_notification() RETURNS trigger LANGUAGE plpgsql AS $fn$
BEGIN
 IF TG_OP='UPDATE' THEN
   IF NEW.state IS NOT DISTINCT FROM OLD.state THEN RETURN NEW; END IF;
 END IF;
 INSERT INTO crm.order_notifications(shop,order_id,state,recipient,order_no,method,reason,result)
 VALUES(NEW.shop,NEW.id,NEW.state,NEW.person,NEW.order_no,NEW.payload->>'method',NEW.cancel_reason,
 CASE WHEN NEW.person IS NULL THEN 'skipped' ELSE 'waiting' END);
 RETURN NEW;
END;
$fn$;
DROP TRIGGER IF EXISTS order_notification_queue ON crm.orders;
CREATE TRIGGER order_notification_queue AFTER INSERT OR UPDATE OF state ON crm.orders
 FOR EACH ROW EXECUTE FUNCTION crm.queue_order_notification();
DO $fn$
DECLARE c record;
BEGIN
 FOR c IN SELECT conname FROM pg_constraint WHERE conrelid='crm.orders'::regclass AND contype='c' AND pg_get_constraintdef(oid) LIKE '%state%' LOOP
   IF pg_get_constraintdef((SELECT oid FROM pg_constraint WHERE conrelid='crm.orders'::regclass AND conname=c.conname)) NOT LIKE '%confirmed%' THEN RAISE EXCEPTION 'Unexpected state constraint'; END IF;
   EXECUTE format('ALTER TABLE crm.orders DROP CONSTRAINT %I',c.conname);
 END LOOP;
 ALTER TABLE crm.orders ADD CONSTRAINT orders_notification_state_check CHECK(state IN ('new','confirmed','assembling','ready','sent','done','cancelled'));
END;
$fn$;
COMMIT;
SQL
python3 - "$app/orders.py" <<'PY'
from pathlib import Path
import sys
p=Path(sys.argv[1]);s=p.read_text()
old='STATES={"new","confirmed","sent","done","cancelled"}'
new='STATES={"new","confirmed","assembling","ready","sent","done","cancelled"}'
if old in s:s=s.replace(old,new,1)
elif new not in s:sys.exit('Unexpected CRM version')
anchor='            return {"people":people,"orders":orders,"jobs":[],"mail":False}'
patch='''            cur.execute("SELECT DISTINCT ON (order_id) order_id::text,result FROM crm.order_notifications WHERE shop=%s ORDER BY order_id,id DESC",(shop,))
            notification_results=dict(cur.fetchall())
            for order in orders: order["notification"]=notification_results.get(order["id"],"")
            return {"people":people,"orders":orders,"jobs":[],"mail":False}'''
if patch not in s:
    if s.count(anchor)!=1:sys.exit('Unexpected dashboard code')
    s=s.replace(anchor,patch)
compile(s,str(p),'exec')
p.write_text(s)
PY
cat > "$app/order_notifications.py" <<'PY'
import json,urllib.request,urllib.error
from pathlib import Path
from contextlib import closing
import psycopg2
TOKENS=json.loads(Path('/etc/perfume-crm-history/notification-tokens.json').read_text())
LABELS={'gagarin':'GAGARIN PARFUM','by_minina':'Perfume by Minina'}
URLS={'gagarin':'https://vadimskobenko-collab.github.io/perfume-app/','by_minina':'https://vadimskobenko-collab.github.io/Perfume-by-Minina/'}
TEXT={
 'new':('🛍 Заявка зарегистрирована','Для завершения оформления отправьте подготовленное сообщение магазину в Telegram.'),
 'confirmed':('✅ Заказ подтверждён','Ваш заказ принят в работу.'),
 'assembling':('🧴 Заказ собирается','Готовим ваши ароматы.'),
 'ready':('📦 Заказ готов','Ваши ароматы готовы к выдаче.'),
 'sent':('🚚 Заказ отправлен','Ваш заказ передан в доставку.'),
 'done':('🤍 Заказ выполнен','Спасибо, что выбираете наш магазин!'),
 'cancelled':('Заказ отменён','Если остались вопросы, свяжитесь с магазином.')
}
def send(row):
    i,shop,oid,state,uid,number,method,reason=row
    title,body=TEXT[state]
    if state=='ready' and method=='ozon':body='Ваши ароматы собраны и готовы к отправке.'
    if state=='cancelled' and reason:body+='\nПричина: '+str(reason)[:250]
    number=str(number).zfill(6) if number else str(oid)[:8].upper()
    text=f'{title} — № {number}\n\n{body}\n\n{LABELS[shop]}'
    payload={'chat_id':uid,'text':text,'reply_markup':{'inline_keyboard':[[{'text':'Открыть магазин','web_app':{'url':URLS[shop]}}]]}}
    req=urllib.request.Request('https://api.telegram.org/bot'+TOKENS[shop]+'/sendMessage',data=json.dumps(payload).encode(),headers={'Content-Type':'application/json'})
    try:
        with urllib.request.urlopen(req,timeout=8) as response:
            return 'sent' if json.load(response).get('ok') else 'error'
    except urllib.error.HTTPError as e:
        return 'blocked' if e.code==403 else 'error'
    except Exception:
        return 'unknown'
def main():
    with closing(psycopg2.connect(dbname='perfume_crm',connect_timeout=3)) as conn:
        with conn,conn.cursor() as cur:
            cur.execute("UPDATE crm.order_notifications SET result='unknown',finished_at=now() WHERE result='sending' AND created_at<now()-interval '10 minutes'")
        for _ in range(30):
            with conn,conn.cursor() as cur:
                cur.execute("""SELECT n.id,n.shop,n.order_id,n.state,n.recipient,n.order_no,n.method,n.reason
                    FROM crm.order_notifications n WHERE n.result='waiting' ORDER BY n.id LIMIT 1 FOR UPDATE SKIP LOCKED""")
                row=cur.fetchone()
                if not row:return
                cur.execute("SELECT person FROM crm.orders WHERE shop=%s AND id=%s",(row[1],row[2]))
                order=cur.fetchone()
                if not order or order[0]!=row[4] or row[4] is None:
                    cur.execute("UPDATE crm.order_notifications SET result='skipped',finished_at=now() WHERE id=%s",(row[0],))
                    continue
                cur.execute("UPDATE crm.order_notifications SET result='sending' WHERE id=%s",(row[0],))
            result=send(row)
            with conn,conn.cursor() as cur:
                cur.execute("UPDATE crm.order_notifications SET result=%s,finished_at=now() WHERE id=%s",(result,row[0]))
if __name__=='__main__':main()
PY
chmod 0644 "$app/order_notifications.py"
python3 -m py_compile "$app/orders.py" "$app/order_notifications.py"
cat > /etc/systemd/system/perfume-crm-notifications.service <<'UNIT'
[Unit]
Description=Send CRM order notifications
After=postgresql.service network-online.target
[Service]
Type=oneshot
User=crm_orders
Group=crm_orders
ExecStart=/usr/bin/python3 /opt/perfume-crm-orders/order_notifications.py
NoNewPrivileges=true
PrivateTmp=true
TimeoutStartSec=300
UNIT
cat > /etc/systemd/system/perfume-crm-notifications.timer <<'UNIT'
[Unit]
Description=Process order notifications
[Timer]
OnBootSec=15s
OnUnitInactiveSec=10s
[Install]
WantedBy=timers.target
UNIT
systemctl daemon-reload
if ! systemctl restart perfume-crm-orders.service; then
 cp -a "$backup/orders.py" "$app/orders.py"
 systemctl restart perfume-crm-orders.service
 exit 1
fi
systemctl enable --now perfume-crm-notifications.timer
systemctl start perfume-crm-notifications.service
echo "CRM NOTIFICATIONS CONNECTED OK"
echo "Backup: $backup"

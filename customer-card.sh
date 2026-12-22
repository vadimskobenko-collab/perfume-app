#!/bin/bash
set -Eeuo pipefail
umask 077
[[ $EUID -eq 0 ]] || { echo 'Run as root'; exit 1; }
app=/opt/perfume-crm-orders
systemctl is-active --quiet perfume-crm-orders.service
backup=$(mktemp -d /var/backups/perfume-crm/customer-card-XXXXXXXX)
cp -a "$app/orders.py" "$backup/orders.py"
runuser -u postgres -- pg_dump -Fc perfume_crm > "$backup/database.dump"
work=$(mktemp -d)
changed=0
cleanup(){
 rc=$?
 if [[ "$rc" != 0 && "$changed" == 1 ]]; then
   cp -a "$backup/orders.py" "$app/orders.py"
   systemctl restart perfume-crm-orders.service || true
   echo "Previous API restored; additive schema retained. Backup: $backup" >&2
 fi
 rm -rf "$work"
}
trap cleanup EXIT
python3 - "$app/orders.py" "$work/orders.py" <<'PY'
from pathlib import Path
import sys
s=Path(sys.argv[1]).read_text()
def replace(a,b):
 global s
 if s.count(a)!=1: raise SystemExit('Unexpected CRM version: '+a[:90])
 s=s.replace(a,b)
if '"customerCard":True' not in s:
 if '"inbox":True' not in s: raise SystemExit('Install inbox update first')
 replace('"inbox":True','"inbox":True,"customerCard":True')
 replace('if action in ("dashboard","state"):','if action in ("dashboard","state","customer_card","customer_note"):')
 replace('"dashboard":{"action","shop"},','"dashboard":{"action","shop"},\n        "customer_card":{"action","shop","person","offset"},\n        "customer_note":{"action","shop","person","note","revision"},')
 replace('    if action=="promo_quote":','''    if action in ("customer_card","customer_note"):
        person=data.get("person")
        if not isinstance(person,str) or not re.fullmatch(r"[1-9][0-9]{0,15}",person) or int(person)>=2**53:
            raise Bad(400,"Invalid customer")
        uid=int(person)
        offset=data.get("offset",0)
        if type(offset) is not int or not 0<=offset<=1000000:
            raise Bad(400,"Invalid history offset")
        with closing(psycopg2.connect(dbname="perfume_crm",connect_timeout=3)) as conn:
            with conn,conn.cursor() as cur:
                cur.execute("""SELECT name,username,phone,first_name,last_name,patronymic,birth_date,profile_phone,gender,seen,
                    (account_consent_at IS NOT NULL AND COALESCE(account_policy_version,'')=%s),
                    (sub AND subscription_consent_at IS NOT NULL AND COALESCE(subscription_policy_version,'')=%s),admin_note,note_revision
                    FROM crm.store_people WHERE shop=%s AND telegram_id=%s FOR UPDATE""",(POLICY_VERSION,POLICY_VERSION,shop,uid))
                p=cur.fetchone()
                if not p: raise Bad(404,"Customer not found")
                name,username,phone,first,last,middle,birth,profile_phone,gender,seen,active,sub,note,revision=p
                if action=="customer_note":
                    value,expected=data.get("note"),data.get("revision")
                    if not active: raise Bad(409,"Active customer account required")
                    if not isinstance(value,str) or len(value)>2000 or any(ord(c)<32 and c not in "\\n\\t" for c in value) or type(expected) is not int or expected<0:
                        raise Bad(400,"Invalid note")
                    if expected!=revision: raise Bad(409,"Note changed; reopen customer card")
                    cur.execute("UPDATE crm.store_people SET admin_note=%s,note_revision=note_revision+1 WHERE shop=%s AND telegram_id=%s RETURNING note_revision",(value.strip(),shop,uid))
                    return {"note":value.strip(),"revision":cur.fetchone()[0]}
                cur.execute("""SELECT count(*),count(*) FILTER(WHERE state='done'),
                    COALESCE(sum(amount) FILTER(WHERE state='done'),0),max(at),
                    count(*) FILTER(WHERE state='cancelled'),count(*) FILTER(WHERE state NOT IN ('done','cancelled')),
                    count(*) FILTER(WHERE state='done' AND payload->>'method'='pickup'),
                    count(*) FILTER(WHERE state='done' AND payload->>'method'='ozon')
                    FROM crm.orders WHERE shop=%s AND person=%s""",(shop,uid))
                count,completed,total,last_order,cancelled,open_count,pickup,ozon=cur.fetchone()
                cur.execute("""SELECT id::text,order_no,at,amount,detail,state,payload->>'method',cancel_reason,contact_phone
                    FROM crm.orders WHERE shop=%s AND person=%s ORDER BY at DESC,id DESC LIMIT 100 OFFSET %s""",(shop,uid,offset))
                orders=[dict(id=i,orderNo=str(no).zfill(6) if no else i[:8].upper(),at=int(at.timestamp()*1000),amount=float(a),detail=d,state=state,method=method,cancelReason=reason,phone=ph or "") for i,no,at,a,d,state,method,reason,ph in cur.fetchall()]
                # Historical order descriptions contain the product name and unit.
                # Count repeat purchases, excluding gift packaging and non-completed orders.
                cur.execute("""SELECT detail FROM crm.orders WHERE shop=%s AND person=%s AND state='done'
                    ORDER BY at DESC,id DESC LIMIT 500""",(shop,uid))
                scents={}
                volumes={}
                for (detail,) in cur.fetchall():
                    matches=re.findall(r"(?:^|, )([^,;]+?): ([0-9]+) ml(?=, |;|$)",detail or "")
                    seen_names=set()
                    for name_,quantity in matches:
                        name_=name_.strip()
                        if not name_: continue
                        q=int(quantity)
                        if name_ not in seen_names:
                            scents[name_]=scents.get(name_,0)+1
                            seen_names.add(name_)
                        volumes[q]=volumes.get(q,0)+1
                top=sorted(scents.items(),key=lambda x:(-x[1],x[0]))[:5]
                sizes=sorted(volumes.items(),key=lambda x:(-x[1],x[0]))[:3]
                return {"person":{"id":person,"name":name,"username":username,"phone":profile_phone or phone,"firstName":first,"lastName":last,"patronymic":middle,"birthDate":birth.isoformat() if birth else None,"gender":gender,"seen":int(seen.timestamp()*1000),"active":active,"sub":sub,"note":note if active else "","revision":revision},
                    "stats":{"count":count,"completed":completed,"total":float(total),"average":float(total/completed) if completed else 0,"lastOrder":int(last_order.timestamp()*1000) if last_order else None,"cancelled":cancelled,"open":open_count},
                    "preferences":{"pickup":pickup,"ozon":ozon,"scents":[{"name":n,"count":c} for n,c in top],"volumes":[{"ml":q,"count":c} for q,c in sizes],"sampled":min(completed,500)},
                    "orders":orders,"offset":offset,"more":offset+len(orders)<count}
    if action=="promo_quote":''')
 replace('profile_phone=NULL WHERE shop=%s AND telegram_id=%s AND sub=true','profile_phone=NULL,admin_note=\'\',note_revision=note_revision+1 WHERE shop=%s AND telegram_id=%s AND sub=true')
 replace('COALESCE(subscription_policy_version,\'\')=%s) FROM crm.store_people WHERE shop=%s ORDER BY seen DESC LIMIT 10000','COALESCE(subscription_policy_version,\'\')=%s),first_name,last_name,patronymic,profile_phone FROM crm.store_people WHERE shop=%s ORDER BY seen DESC LIMIT 10000')
 replace('people=[{"id":str(i),"name":n,"username":u,"phone":p,"gender":g,"sub":sub,"seen":int(t.timestamp()*1000)} for i,n,u,p,g,t,sub in cur.fetchall()]','people=[{"id":str(i),"name":n,"username":u,"phone":ph or p,"gender":g,"sub":sub,"seen":int(t.timestamp()*1000),"fullName":" ".join(v for v in (last,first,middle) if v)} for i,n,u,p,g,t,sub,first,last,middle,ph in cur.fetchall()]')
 replace('"jobs":[],"mail":False}', '"jobs":[],"mail":False,"customerCard":True}')
compile(s,sys.argv[2],'exec')
Path(sys.argv[2]).write_text(s)
PY
runuser -u postgres -- psql -X -v ON_ERROR_STOP=1 -d perfume_crm <<'SQL'
BEGIN;
ALTER TABLE crm.store_people ADD COLUMN IF NOT EXISTS admin_note text NOT NULL DEFAULT '' CHECK(length(admin_note)<=2000);
ALTER TABLE crm.store_people ADD COLUMN IF NOT EXISTS note_revision bigint NOT NULL DEFAULT 0 CHECK(note_revision>=0);
COMMIT;
SQL
changed=1
install -m 0644 "$work/orders.py" "$app/orders.py"
systemctl restart perfume-crm-orders.service
local_url=http://127.0.0.1:8768/api
origin='Origin: https://vadimskobenko-collab.github.io'
ok=0
for attempt in $(seq 1 10); do
 if curl --noproxy '*' -fsS --max-time 4 -H "$origin" -H 'Content-Type: application/json' --data '{"action":"config","shop":"gagarin"}' "$local_url" > "$work/check.json" && python3 -c 'import json,sys; d=json.load(sys.stdin); assert d["customerCard"] and d["inbox"] and d["accountProfile"]' < "$work/check.json"; then ok=1;break;fi
 sleep 1
done
[[ "$ok" == 1 ]]
for shop in gagarin by_minina; do
 for action in customer_card customer_note; do
 code=$(curl --noproxy '*' -sS --max-time 5 -o /dev/null -w '%{http_code}' -H "$origin" -H 'Content-Type: application/json' --data "{\"action\":\"$action\",\"shop\":\"$shop\",\"person\":\"1\"}" "$local_url")
 [[ "$code" == 401 ]] || { echo "Auth check failed: $shop/$action ($code)"; exit 1; }
 done
done
changed=0
echo 'CRM CUSTOMER CARD CONNECTED OK — orders and notifications preserved'
echo "Backup: $backup"
